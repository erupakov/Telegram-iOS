import Foundation
import UIKit

private var divoDeviceId: String {
    UIDevice.current.identifierForVendor?.uuidString ?? "ios-unknown"
}

public enum DivoAuthProviderID: String, Codable {
    case google = "google.com"
    case apple = "apple.com"
}

public enum DivoUserRole: String, Codable {
    case model
    case newFace = "new_face"
    case fan
    case agencyEmployee = "agency_employee"
    case customer
}

public struct AuthLoginSocialRequest: Encodable {
    public let uid: String
    public let providerId: String
    public let deviceType: String
    public let deviceId: String?

    public init(uid: String, providerId: String, deviceType: String = "ios", deviceId: String? = nil) {
        self.uid = uid
        self.providerId = providerId
        self.deviceType = deviceType
        self.deviceId = deviceId
    }
}

public struct AuthLoginRequest: Encodable {
    public let email: String
    public let password: String
    public let deviceType: String
    public let deviceId: String?

    public init(email: String, password: String, deviceType: String = "ios", deviceId: String? = nil) {
        self.email = email
        self.password = password
        self.deviceType = deviceType
        self.deviceId = deviceId
    }
}

public struct AuthTokenUserData: Decodable {
    public let id: Int
    public let telegramLinked: Bool?
}

public struct AuthTokenWithUserData: Decodable {
    public let type: String?
    public let accessToken: String
    public let user: AuthTokenUserData
    public let telegramLinked: Bool?
}

/// DIVO REST оборачивает ответы в { message, data, errors }. Распаковываем только data.
public struct DivoEnvelope<T: Decodable>: Decodable {
    public let data: T
}

public struct AuthRegistrationSocialRequest: Encodable {
    public let email: String?
    public let password: String?
    public let role: String
    public let subrole: String?
    public let providerId: String
    public let uid: String
    public let timezone: String?
    public let deviceId: String?
    public let deviceType: String
    public let additionalInfo: [String: DivoJSONValue]?

    public init(
        uid: String,
        providerId: String,
        role: String,
        deviceType: String = "ios",
        email: String? = nil,
        password: String? = nil,
        subrole: String? = nil,
        timezone: String? = nil,
        deviceId: String? = nil,
        additionalInfo: [String: DivoJSONValue]? = nil
    ) {
        self.uid = uid
        self.providerId = providerId
        self.role = role
        self.deviceType = deviceType
        self.email = email
        self.password = password
        self.subrole = subrole
        self.timezone = timezone
        self.deviceId = deviceId
        self.additionalInfo = additionalInfo
    }
}

public struct AuthRegistrationRequest: Encodable {
    public let email: String?
    public let password: String?
    public let role: String
    public let subrole: String?
    public let timezone: String?
    public let deviceId: String?
    public let deviceType: String
    public let additionalInfo: [String: DivoJSONValue]?

    public init(
        role: String,
        deviceType: String = "ios",
        email: String? = nil,
        password: String? = nil,
        subrole: String? = nil,
        timezone: String? = nil,
        deviceId: String? = nil,
        additionalInfo: [String: DivoJSONValue]? = nil
    ) {
        self.role = role
        self.deviceType = deviceType
        self.email = email
        self.password = password
        self.subrole = subrole
        self.timezone = timezone
        self.deviceId = deviceId
        self.additionalInfo = additionalInfo
    }
}

public struct AuthTelegramLinkRequest: Encodable {
    public let divoUserId: Int?
    public let telegramUserId: Int64
    public let phone: String?
    /// Подпись teamgram (`divo_link_proof`). nil → поле не уходит (синтезированный encodeIfPresent) —
    /// так клиент работает со старым бэкендом, пока proof не выкатили.
    public let proof: String?
    public let deviceId: String?
    public let deviceType: String?

    public init(
        telegramUserId: Int64,
        divoUserId: Int? = nil,
        phone: String? = nil,
        proof: String? = nil,
        deviceId: String? = nil,
        deviceType: String? = "ios"
    ) {
        self.telegramUserId = telegramUserId
        self.divoUserId = divoUserId
        self.phone = phone
        self.proof = proof
        self.deviceId = deviceId
        self.deviceType = deviceType
    }
}

public struct AuthDummyPhoneData: Decodable {
    public let phone: String
}

public struct DivoUserInfoData: Decodable {
    public let id: Int
    public let fullName: String?
    public let phone: String?
    public let role: String?
    public let subrole: String?
}

public struct DivoUserInfoSuccess: Decodable {
    public let status: String
    public let data: DivoUserInfoData
}

public final class AuthRestService {
    public static let shared = AuthRestService()

    private let client = DivoAPIClient.shared

    private init() {}

    public func loginSocial(uid: String, providerId: String) async throws -> AuthTokenWithUserData {
        let req = AuthLoginSocialRequest(uid: uid, providerId: providerId, deviceId: divoDeviceId)
        let env: DivoEnvelope<AuthTokenWithUserData> = try await client.request(path: "/auth/login-social", method: "POST", body: req)
        return env.data
    }

    /// Email/password логин. Для phone-флоу: email=<цифры phone>@divo.global + детерминированный пароль.
    public func login(email: String, password: String) async throws -> AuthTokenWithUserData {
        let req = AuthLoginRequest(email: email, password: password, deviceId: divoDeviceId)
        let env: DivoEnvelope<AuthTokenWithUserData> = try await client.request(path: "/auth/login", method: "POST", body: req)
        return env.data
    }

    public func registerSocial(
        uid: String,
        providerId: String,
        role: String,
        subrole: String? = nil,
        email: String? = nil,
        additionalInfo: [String: DivoJSONValue]? = nil
    ) async throws -> AuthTokenWithUserData {
        // email — реальная почта из Google/Apple. Без неё бэк ставит синтетику `<uid>@social-reg.divo.io`.
        let req = AuthRegistrationSocialRequest(
            uid: uid,
            providerId: providerId,
            role: role,
            email: email,
            subrole: subrole,
            deviceId: divoDeviceId,
            additionalInfo: additionalInfo
        )
        let env: DivoEnvelope<AuthTokenWithUserData> = try await client.request(path: "/auth/registration-social", method: "POST", body: req)
        return env.data
    }

    public func register(
        role: String,
        subrole: String? = nil,
        email: String? = nil,
        password: String? = nil,
        additionalInfo: [String: DivoJSONValue]? = nil
    ) async throws -> AuthTokenWithUserData {
        let req = AuthRegistrationRequest(role: role, email: email, password: password, subrole: subrole, deviceId: divoDeviceId, additionalInfo: additionalInfo)
        let env: DivoEnvelope<AuthTokenWithUserData> = try await client.request(path: "/auth/registration", method: "POST", body: req)
        return env.data
    }

    /// `POST /auth/telegram-link`. Бэкенд требует подпись teamgram (`proof`) + номер, под который она
    /// сделана (`divo_link_phone`): берём свежие прямо перед запросом — proof живёт 10 минут, в очереди
    /// ретраев не хранится. teamgram proof не выдал (старый сервер / 2FA / нет номера) → шлём как раньше,
    /// с переданным `phone` и без `proof`; новый бэкенд ответит 403.
    /// `Authorization` — только при своей DIVO-сессии (после registration / login / login-social): без
    /// неё `accessToken` = зашитый токен агентства, чужой для этого запроса.
    public func telegramLink(
        telegramUserId: Int64,
        phone: String? = nil,
        divoUserId: Int? = nil
    ) async throws -> AuthTokenWithUserData {
        let linkProof = await DivoTeamgramSync.shared.freshLinkProof()
        let req = AuthTelegramLinkRequest(
            telegramUserId: telegramUserId,
            divoUserId: divoUserId,
            phone: linkProof?.phone ?? phone,
            proof: linkProof?.proof,
            deviceId: divoDeviceId
        )
        let env: DivoEnvelope<AuthTokenWithUserData> = try await client.request(
            path: "/auth/telegram-link",
            method: "POST",
            body: req,
            includeAuthorization: DivoConfig.hasDivoSession
        )
        return env.data
    }

    public func userInfo() async throws -> DivoUserInfoData {
        let env: DivoEnvelope<DivoUserInfoData> = try await client.request(path: "/user/info")
        return env.data
    }

    /// user/info с коротким ретраем: транзиентный сбой не должен ронять флоу, которым нужны роль/phone.
    public func userInfoWithRetry(attempts: Int = 3) async throws -> DivoUserInfoData {
        var lastError: Error?
        for attempt in 1...attempts {
            do {
                return try await userInfo()
            } catch {
                lastError = error
                if attempt < attempts { try? await Task.sleep(nanoseconds: 400_000_000) }
            }
        }
        throw lastError!
    }

    /// Генерирует уникальный тестовый номер (+9995XXXXXXXX, ITU-код 999, без авторизации).
    /// Для соц/новых юзеров, у которых нет реального номера: нужен phone для teamgram-входа.
    public func dummyPhone() async throws -> String {
        let env: DivoEnvelope<AuthDummyPhoneData> = try await client.request(path: "/auth/dummy_phone")
        return env.data.phone
    }

    /// DIVO-профиль после регистрации. Используем ТУ ЖЕ структуру, что рабочий экран
    /// редактирования (EditProfileController) — `UpdateBiographyPageRequest` (fullName/gender/
    /// birthday/model). Openapi-схема UserUpdateProfileRequest (countryId/cityId/birthDate) —
    /// другая/устаревшая, бэк на ней 500'ит.
    public func updateProfile(_ req: UpdateBiographyPageRequest) async throws {
        let _: DivoPlainEnvelope = try await client.request(path: "/user/update-profile", method: "POST", body: req)
    }

    /// Явная установка роли. registration-social создаёт аккаунт с дефолтной ролью (agency),
    /// поэтому выбранную в онбординге роль ставим отдельным вызовом.
    public func changeRole(role: String) async throws {
        let req = UserChangeRoleRequest(role: role)
        let _: DivoPlainEnvelope = try await client.request(path: "/user/change-role", method: "POST", body: req)
    }

    /// Полный профиль текущего юзера (тот же `/user/info`, но богатая модель `UserDetail`).
    /// Онбординг тянет его после регистрации, чтобы взять серверные `agency.id`/`gender` и не словить
    /// 422 на обязательных полях структурного профиля (см. DivoOnboardingSubmitService).
    public func userDetail() async throws -> UserDetail {
        let env: UserDetailResponse = try await client.request(path: "/user/info")
        DivoMeasuringSystem.updateCurrent(env.data.measuringSystem)
        DivoAnalyticsUserProperties.applyProfile(env.data)
        return env.data
    }

    /// Полный профиль произвольного юзера (`/user/{id}`). В отличие от `userDetail()` не трогает
    /// `measuringSystem` — это чужой профиль. Нужен для follow→контакт (DIVI-103): берём
    /// `telegramId`/`phone`/`fullName`.
    public func userDetail(id: Int) async throws -> UserDetail {
        let env: UserDetailResponse = try await client.request(path: "/user/\(id)")
        return env.data
    }

    /// DIVO-юзер, привязанный к teamgram-пользователю (`/user/by-telegram`). Нужен phone-входу: teamgram-
    /// аккаунт по номеру уже есть, а по email/phone DIVO-аккаунт не нашёлся — ищем по связке telegramId,
    /// чтобы подтянуть существующий DIVO-аккаунт, а не заводить второй поверх старого teamgram.
    public func userByTelegram(telegramId: Int64) async throws -> UserDetail {
        let env: UserDetailResponse = try await client.request(path: "/user/by-telegram?telegramId=\(telegramId)")
        return env.data
    }

    /// Агентский профиль (роль `agency_employee`): имя/фото = `title`/agency-photo. Нужен `agencyId`
    /// (берём из `userDetail().agency?.id` после регистрации). Зеркалит EditProfile `/agency/update`.
    public func updateAgency(_ req: UpdateDescriptionAgencyRequest) async throws {
        let _: UpdateDescriptionAgencyResponse = try await client.request(path: "/agency/update", method: "POST", body: req)
    }

    /// Словарь полов (`/dictionary/gender`) — `[{id, title}]`. Бэк ждёт `id` из словаря, а онбординг
    /// собирает свой ключ → маппим по заголовку (см. DivoOnboardingSubmitService). Зеркалит EditProfile.
    public func genderDictionary() async throws -> [GenderOption] {
        let env: GenderResponse = try await client.request(path: "/dictionary/gender")
        return env.data
    }
}

public struct UserChangeRoleRequest: Encodable {
    public let role: String
    public init(role: String) { self.role = role }
}

/// Толерантный envelope для ответов, тело которых нам не нужно (читаем только статус).
private struct DivoPlainEnvelope: Decodable {
    let message: String?
}
