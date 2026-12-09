import Foundation

private enum DivoBootstrapError: Error {
    case opNotHandled
}

public enum DivoBootstrap {
    public static func start() {
        divoLog("DivoBootstrap.start()", level: .info)

        // Feature-флаги: источник истины — админка бэкенда (/admin/system/feature-flags).
        // Регистрируем синхронно до построения UI (кэш из UserDefaults), значения обновляем
        // из GET /system/feature-flags. Ключа нет → фича выключена (fail-closed).
        DivoFeatureFlagsRegistry.current = DivoRemoteFeatureFlags.shared
        Task {
            await DivoRemoteFeatureFlags.shared.refresh()
        }

        // Легаси-очистка (однократно): прежний хак поиска города писал AppleLanguages,
        // подменяя язык всего приложения. Хак удалён — один раз снимаем залипшее значение;
        // дальше не трогаем, чтобы не стирать per-app язык из настроек iOS.
        let appleLanguagesCleanupKey = "DivoBootstrap.appleLanguagesLegacyCleared"
        if !UserDefaults.standard.bool(forKey: appleLanguagesCleanupKey) {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            UserDefaults.standard.set(true, forKey: appleLanguagesCleanupKey)
        }
        // Ранний executor: обрабатывает только phone-link (чистый REST). nameUpdate требует
        // доступ к teamgram-аккаунту — TelegramUI ПЕРЕРЕГИСТРИРУЕТ executor с исполнителем имени,
        // когда поднимется авторизованный контекст (см. AppDelegate). До этого момента op
        // .nameUpdate просто лежит в очереди.
        PendingTelegramOpsQueue.shared.registerExecutor(makeExecutor(nameUpdate: nil, photoUpdate: nil, addContact: nil))

        // DIVI-103: follow → контакт Telegram. Наблюдатель ловит divoFollowStateChanged со всех экранов.
        DivoFollowContactSync.shared.start()

        // DIVO: на cold-start подтягиваем актуальную роль с сервера (me = /user/info) — если серверная
        // сменилась, клиент подхватывает её (currentUserRole.setter постит roleDidChangeNotification только
        // на реальное изменение → ModelsFeed и др. перерисуются). Только при реальной сессии (есть
        // divoUserId), best-effort: нет сети / 401 → оставляем персистнутую роль.
        if DivoConfig.currentDivoUserId != nil {
            Task {
                guard let info = try? await AuthRestService.shared.userInfo(),
                      let roleString = info.role,
                      let parsed = DivoConfig.UserRole(rawValue: roleString) else { return }
                DivoConfig.currentUserRole = parsed
                divoLog("DivoBootstrap: роль обновлена с сервера ← '\(roleString)'", level: .info)
            }
        }
    }

    /// Единый executor очереди отложенных операций (слот один на очередь).
    /// - phone-link: обрабатывается всегда (cold-start страховка auth-флоу, чистый REST).
    /// - nameUpdate: имя в teamgram после онбординга — требует аккаунт, исполнитель приходит
    ///   из TelegramUI; если `nameUpdate == nil`, op остаётся в очереди до авторизованного контекста.
    /// - photoUpdate: ава в teamgram — как nameUpdate, требует движок (заливка через MTProto),
    ///   исполнитель приходит из TelegramUI; если `nil`, op ждёт авторизованного контекста.
    /// - addContact: follow→контакт (DIVI-103) — резолв teamgram-пира + addContactInteractively,
    ///   требует движок; исполнитель приходит из TelegramUI; если `nil`, op ждёт контекста.
    public static func makeExecutor(
        nameUpdate: ((_ firstName: String, _ lastName: String) async throws -> Void)?,
        photoUpdate: (() async throws -> Void)?,
        addContact: ((_ divoUserId: Int) async throws -> Void)?
    ) -> PendingTelegramOpsQueue.Executor {
        return { op in
            switch op {
            case let .phoneLink(phone):
                let outcome = await PhoneAuthLinker.linkAfterTeamgram(
                    phone: phone,
                    telegramUserId: nil,
                    role: DivoConfig.currentUserRole.rawValue
                )
                if case let .failed(error) = outcome {
                    // Не удалось (нет сети / бэк лёг) — оставляем op до следующего старта.
                    throw error
                }
                divoLog("DivoBootstrap: отложенный phone-link довёл линк для \(phone)", level: .info)
            case let .nameUpdate(firstName, lastName):
                guard let nameUpdate else {
                    // Нет исполнителя (ещё не авторизованы) — оставляем op в очереди.
                    throw DivoBootstrapError.opNotHandled
                }
                try await nameUpdate(firstName, lastName)
                divoLog("DivoBootstrap: teamgram-имя обновлено для \(firstName)", level: .info)
            case let .telegramLink(phone, divoUserId):
                // telegram-link допроводим, когда поднят authorized-контекст (есть telegramUserId).
                // Иначе оставляем op в очереди до следующего дренажа.
                guard let telegramUserId = DivoTeamgramSync.shared.telegramUserId else {
                    throw DivoBootstrapError.opNotHandled
                }
                do {
                    let linked = try await AuthRestService.shared.telegramLink(
                        telegramUserId: telegramUserId, phone: phone, divoUserId: divoUserId
                    )
                    DivoConfig.accessToken = linked.accessToken
                    divoLog("DivoBootstrap: telegram-link довёл сшивку для divoUserId=\(divoUserId)", level: .info)
                } catch let DivoAPIError.httpError(statusCode, _) where statusCode == 409 || statusCode == 403 {
                    // 409 — уже связан (с другим telegramUserId / занят другим); 403 — proof отвергнут, хотя
                    // взят свежим прямо перед запросом (или teamgram его не выдал). Повтор не поможет: снимаем
                    // op, иначе он ретраится вечно.
                    divoLog("DivoBootstrap: telegram-link \(statusCode) для divoUserId=\(divoUserId) — окончательно, снимаю op", level: .warning)
                }
            case .photoUpdate:
                guard let photoUpdate else {
                    // Нет исполнителя (ещё не авторизованы) — оставляем op в очереди.
                    throw DivoBootstrapError.opNotHandled
                }
                try await photoUpdate()
                divoLog("DivoBootstrap: teamgram-ава синхронизирована", level: .info)
            case let .addContact(divoUserId):
                guard let addContact else {
                    // Нет исполнителя (движок недоступен) — оставляем op в очереди до контекста.
                    throw DivoBootstrapError.opNotHandled
                }
                try await addContact(divoUserId)
                divoLog("DivoBootstrap: контакт заведён для divoUserId=\(divoUserId)", level: .info)
            }
        }
    }
}
