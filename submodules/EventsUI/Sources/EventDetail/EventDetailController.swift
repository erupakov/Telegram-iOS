import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import DivoCore
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import AppBundle
import TelegramBaseController
import DivoUIKit
import DivoGallery

public struct EventPreviewData {
    public let request: CreateEventPreview
    public let coverImage: UIImage?
    public let gallery: [UserPhoto]
}

public final class EventDetailController: TelegramBaseController {

    private var controllerNode: EventDetailControllerNode {
        return self.displayNode as! EventDetailControllerNode
    }

    private let getEventDisposable = MetaDisposable()
    private var eventId: Int?
    private var eventData: EventFullDetailData?
    private var currentIsFavourite = false
    private var currentFavoritesCount = 0
    private var isFavouriteRequestInFlight = false
    private var currentIsLiked = false
    private var currentLikesCount = 0
    private var isLikeRequestInFlight = false
    private let context: AccountContext
    private let isMyEvent: Bool?
    private let isAgency: Bool?
    
    // Массив для хранения распарсенных фотографий галереи
    internal var currentGalleryPhotos: [UserPhoto] = []
    private weak var activeGalleryController: ProfileGalleryController?

    // Свойства для Preview режима
    private let isPreviewMode: Bool
    private let previewData: EventPreviewData?
    public var onPublishConfirmed: (() -> Void)?
    public var onEventModified: (() -> Void)?

    public init(
        context: AccountContext,
        eventId: Int? = nil,
        isMyEvent: Bool? = nil,
        isPreviewMode: Bool = false,
        previewData: EventPreviewData? = nil,
        isAgency: Bool? = nil
    ) {
        self.context = context
        self.eventId = eventId
        self.isMyEvent = isMyEvent
        self.isPreviewMode = isPreviewMode
        self.previewData = previewData
        self.isAgency = isAgency

        super.init(context: context, navigationBarPresentationData: nil)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(self.handleGlobalEventCreated),
            name: DivoConfig.divoEventCreated,
            object: nil
        )
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.getEventDisposable.dispose()
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        // DIVO свёрстан под светлую палитру — форсим .light
        overrideUserInterfaceStyle = .light
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // Возврат на карточку: тихо обновляем данные, чтобы смотрящие видели актуальный
        // статус («Прием остановлен» после закрытия заявок организатором и т.п.).
        if !self.isPreviewMode, self.eventData != nil {
            self.getEvent(silent: true)
        }
    }

    override public func loadDisplayNode() {
        self.displayNode = EventDetailControllerNode(
            context: self.context,
            isMyEvent: self.isMyEvent ?? false,
            isPreviewMode: self.isPreviewMode,
            isAgency: self.isAgency ?? false
        )
        
        // Перехватываем действия из кастомного навбара
        self.controllerNode.onBackTapped = { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
        
        self.controllerNode.onShareTapped = {[weak self] in
            self?.sharePressed()
        }
        
        self.controllerNode.onBookmarkTapped = {[weak self] in
            self?.bookmarkPressed()
        }

        self.controllerNode.onLikeTapped = { [weak self] in
            self?.likePressed()
        }
        
        self.controllerNode.onApplyTapped = {[weak self] in
            self?.applyPressed()
        }
        
        self.controllerNode.onGalleryItemTapped = { [weak self] fileUuid in
            self?.openFullScreenGallery(for: fileUuid)
        }

        // Название организатора в карточке события — переход в его профиль (у агентства — профиль агентства).
        self.controllerNode.onOrganizerNameTapped = { [weak self] in
            self?.openOrganizerProfile()
        }
        
        self.controllerNode.onEditPreviewTapped = { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
        self.controllerNode.onPublishPreviewTapped = { [weak self] in
            self?.onPublishConfirmed?()
        }

        self.controllerNode.onEditEventTapped = { [weak self] in
            self?.navigateToEditEvent()
        }
        
        self.controllerNode.onDeleteTapped = { [weak self] in
            self?.performDeleteEvent()
        }

        self.controllerNode.onRetryTapped = { [weak self] in
            guard let self = self else { return }
            self.controllerNode.resetToLoading()
            self.getEvent()
        }

        self.controllerNode.onWithdrawTapped = { [weak self] in
            self?.presentWithdrawConfirmationSheet()
        }

        self.controllerNode.onViewApplicationsTapped = { [weak self] in
            self?.viewApplicationsPressed()
        }

        self.controllerNode.onShowParameters = { [weak self] in
            guard let self else { return }
            self.push(EventParametersController(
                context: self.context,
                appearance: self.controllerNode.parametersAppearance,
                ndaRequired: self.controllerNode.parametersNdaRequired
            ))
        }

        self.displayNodeDidLoad()

        if isPreviewMode {
            loadPreview()
        } else {
            if let eventId = self.eventId {
                divoTrack(.eventDetailsViewed(eventId: Int64(eventId)))
            }
            getEvent()
        }
    }

    private func presentWithdrawConfirmationSheet() {
        let theme = ActionSheetControllerTheme(
            dimColor: UIColor(white: 0, alpha: 0.5),
            backgroundType: .light,
            itemBackgroundColor: DivoColorPalette.cardBackground,
            itemHighlightedBackgroundColor: DivoColorPalette.screenBackground,
            standardActionTextColor: DivoColorPalette.primaryText,
            destructiveActionTextColor: DivoColorPalette.accent,
            disabledActionTextColor: DivoColorPalette.disabledText,
            primaryTextColor: DivoColorPalette.primaryText,
            secondaryTextColor: DivoColorPalette.secondaryText,
            controlAccentColor: DivoColorPalette.accent,
            controlColor: DivoColorPalette.secondaryText,
            switchFrameColor: DivoColorPalette.separatorSystem,
            switchContentColor: DivoColorPalette.accent,
            switchHandleColor: DivoColorPalette.cardBackground,
            baseFontSize: 17.0
        )
        let actionSheet = ActionSheetController(theme: theme)
        
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                DivoActionSheetHeaderItem(
                    title: DivoStrings.withdrawSheetTitle,
                    subtitle: DivoStrings.withdrawSheetSubtitle
                ),
                ActionSheetButtonItem(title: DivoStrings.keepApplication, color: .destructive) { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                }
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: DivoStrings.withdrawConfirm, color: .accent, font: .bold) { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.withdrawApplication()
                }
            ])
        ])
        
        self.present(actionSheet, in: .window(.root))
    }
    
    private func withdrawApplication() {
        guard let eventId = self.eventId else { return }
        
        self.controllerNode.toggleWithdrawLoading(active: true)
        let body = ApplyEventRequest(eventId: eventId)
        
        Task {
            do {
                let _: ApplyEventResponse = try await DivoAPIClient.shared.request(
                    path: "/event/unapply",
                    method: "POST",
                    body: body
                )
                
                await MainActor.run {
                    self.controllerNode.toggleWithdrawLoading(active: false)
                    self.getEvent()
                    self.onEventModified?()
                    divoTrack(.eventWithdraw(eventId: Int64(eventId), userId: Int64(DivoConfig.currentDivoUserId ?? 0)))
                }
            } catch {
                await MainActor.run {
                    self.controllerNode.toggleWithdrawLoading(active: false)
                    let userMsg = (error as? DivoAPIError)?.userFacingMessage ?? DivoStrings.withdrawApplicationFail
                    self.controllerNode.showSnackbar(message: userMsg, style: .error)
                }
            }
        }
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        self.controllerNode.containerLayoutUpdated(layout, navigationBarHeight: self.navigationLayout(layout: layout).navigationFrame.maxY, transition: transition)
    }

    public func toggleSaving(active: Bool) {
        self.controllerNode.toggleSaving(active: active)
    }
    
    public func showSnackbar(message: String) {
        self.controllerNode.showSnackbar(message: message, style: .error)
    }

    private func loadPreview() {
        guard let data = previewData else { return }
        self.controllerNode.updateWithPreviewData(data)
        // В превью организатор — полный ник из шапки моего DIVO-профиля,
        // а не заглушка «Вы» (у агентства — название агентства).
        Task { @MainActor [weak self] in
            guard let self, let name = await self.fetchOwnProfileDisplayName() else { return }
            self.controllerNode.updateOrganizer(name: name, isVerified: false, logoURLString: nil)
        }
    }

    /// Бэк может прислать организатора (`organizer`, иначе `creator`) без имени/аватара (у агентств название лежит в `agency.title`, а не в
    /// `fullName`) — тогда в блоке «Организатор» было «НЕИЗВЕСТНОЕ АГЕНТСТВО» и пустая иконка.
    /// Своё событие: организатор — полный ник из шапки моего DIVO-профиля (/user/info):
    /// у агентства — название агентства, у модели/таланта — full_name (как в PublicProfileScreenNode).
    /// Чужое событие — догружаем профиль организатора (/user/{id}), только если бэк не дал имя/лого.
    private func fillOrganizerIfNeeded(_ item: EventFullDetailData) async {
        let isOwn = self.isMyEvent == true
            || (item.creator?.id != nil && item.creator?.id == DivoConfig.currentDivoUserId)

        if isOwn {
            do {
                let userResponse: UserDetailResponse = try await DivoAPIClient.shared.request(
                    path: "/user/info",
                    method: "GET"
                )
                let me = userResponse.data
                let profileName = Self.profileDisplayName(me)
                let name = profileName ?? item.displayOrganizer?.fullName?.trimmingCharacters(in: .whitespacesAndNewlines)
                let logo = item.displayOrganizer?.avatar?.fullUrl
                    ?? item.displayOrganizer?.photo?.fullUrl
                    ?? me.avatar?.fullUrl
                    ?? me.agency?.photo?.fullUrl
                await MainActor.run {
                    self.controllerNode.updateOrganizer(name: name, isVerified: item.displayOrganizer?.isVerified, logoURLString: logo)
                }
            } catch {
                divoLog("[DivoAPI] event organizer (own) fetch error: \(error)", level: .error)
            }
            return
        }

        let creatorName = item.displayOrganizer?.fullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let creatorLogo = item.displayOrganizer?.avatar?.fullUrl ?? item.displayOrganizer?.photo?.fullUrl
        guard creatorName.isEmpty || creatorLogo == nil else { return }
        guard let organizerId = item.displayOrganizer?.id else { return }

        do {
            // Чужое событие: профиль организатора (аккаунт агентства для события сотрудника)
            let me = try await AuthRestService.shared.userDetail(id: organizerId)
            let agencyTitle = me.agency?.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let fetchedName = agencyTitle.isEmpty ? me.fullName : agencyTitle
            let fetchedLogo = agencyTitle.isEmpty ? me.avatar?.fullUrl : (me.agency?.photo?.fullUrl ?? me.avatar?.fullUrl)
            // Не затираем то, что бэк уже прислал в событии.
            let name = creatorName.isEmpty ? fetchedName : creatorName
            let logo = creatorLogo ?? fetchedLogo
            await MainActor.run {
                self.controllerNode.updateOrganizer(name: name, isVerified: item.displayOrganizer?.isVerified, logoURLString: logo)
            }
        } catch {
            divoLog("[DivoAPI] event organizer fallback error: \(error)", level: .error)
        }
    }

    /// Имя из шапки DIVO-профиля: у агентства — название агентства, у модели/таланта — full_name
    /// (та же логика, что в PublicProfileScreenNode.updateWithUserDetail).
    static func profileDisplayName(_ detail: UserDetail?) -> String? {
        guard let detail else { return nil }
        let raw = Role(apiRole: detail.role) == .agency
            ? (detail.agency?.title ?? detail.fullName)
            : detail.fullName
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed?.isEmpty == false) ? trimmed : nil
    }

    /// Полный ник из моего DIVO-профиля (/user/info). nil — если загрузить не удалось.
    private func fetchOwnProfileDisplayName() async -> String? {
        guard DivoConfig.currentDivoUserId != nil else { return nil }
        do {
            let userResponse: UserDetailResponse = try await DivoAPIClient.shared.request(
                path: "/user/info",
                method: "GET"
            )
            return Self.profileDisplayName(userResponse.data)
        } catch {
            divoLog("[DivoAPI] own profile name fetch error: \(error)", level: .error)
            return nil
        }
    }

    private func getEvent(silent: Bool = false) {
        guard let eventId = eventId else { return }
        Task {
            do {
                let response: EventFullDetailResponse = try await DivoAPIClient.shared.request(
                    path: "/event/\(eventId)"
                )
                guard let item = response.data else { return }
                
                // Парсим файлы галереи
                if let files = item.files {
                    let sortedFiles = files.sorted {
                        guard let order1 = $0.order else { return false }
                        guard let order2 = $1.order else { return true }
                        return order1 < order2
                    }
                    // Обложка — первый файл по order (order nullable и не обязательно начинается с 0), остальное — галерея.
                    let coverUuid = sortedFiles.first(where: { $0.fileUuid != nil })?.fileUuid
                    self.currentGalleryPhotos = sortedFiles.filter { $0.fileUuid != coverUuid }.compactMap { file in
                        guard let uuid = file.fileUuid,
                              let fileExtension = file.fileExtension,
                              let fullUrl = file.fullUrl,
                              let fileName = file.fileName
                        else { return nil }
                        
                        let userFile = UserFile(
                            fileName: fileName,
                            fullUrl: fullUrl,
                            fileExtension: fileExtension,
                            fileUuid: uuid
                        )
                        return UserPhoto(
                            id: abs(file.fileUuid.hashValue),
                            photo: userFile,
                            likesCount: 0,
                            isLikedByUser: false,
                            preview: nil
                        )
                    }
                }
                
                await MainActor.run {
                    self.eventData = item
                    self.eventId = item.id
                    self.currentIsFavourite = item.isFavourite ?? false
                    self.currentFavoritesCount = item.favoritesCount ?? 0
                    self.currentIsLiked = item.isLiked ?? false
                    self.currentLikesCount = item.likesCount ?? 0
                    self.controllerNode.updateEventData(item)
                    self.controllerNode.updateGallery(self.currentGalleryPhotos) // Отдаем фото в Node
                }
                await self.fillOrganizerIfNeeded(item)
            } catch {
                divoLog("[DivoAPI] event/\(eventId) error: \(error)", level: .error)
                // Тихое обновление не должно заменять показанную карточку ошибкой.
                if !silent {
                    await MainActor.run {
                        self.controllerNode.markFailed(networkError: self.isNetworkError(error))
                    }
                }
            }
        }
    }

    private func isNetworkError(_ error: Error) -> Bool {
        if let apiError = error as? DivoAPIError, case .noInternetConnection = apiError {
            return true
        }
        return false
    }

    /// Профиль организатора события по тапу на название: у сотрудника агентства это аккаунт агентства,
    /// у остальных — создатель. В превью события организатора нет — переход не выполняется.
    /// ProfileScreenUI зависит от EventsUI, поэтому контроллер профиля создаёт фабрика из EventsUIRouting.
    private func openOrganizerProfile() {
        guard let userId = self.eventData?.displayOrganizer?.id,
              let makeProfile = EventsUIRouting.makeUserProfileController else { return }
        self.push(makeProfile(self.context, userId))
    }

    // Переход на экран редактирования
    private func navigateToEditEvent() {
        guard let eventId = self.eventId else { return }

        divoTrack(.eventEditStarted(eventId: Int64(eventId)))

        let editEventController = CreateEventController(context: self.context, mode: .edit(eventId: eventId))
        
        // Обновляем текущий экран после успешного редактирования и возврата
        editEventController.onEventCreated = { [weak self] in
            self?.getEvent()
            self?.onEventModified?()
        }
        
        self.push(editEventController)
    }
    
    private func performDeleteEvent() {
        guard let eventId = self.eventId else { return }

        // Удаление необратимо — спрашиваем подтверждение (как Android DeleteEventConfirmationDialog).
        let alert = UIAlertController(
            title: DivoStrings.deleteEventAlertTitle,
            message: DivoStrings.deleteEventAlertMessage,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: DivoStrings.cancel, style: .cancel))
        alert.addAction(UIAlertAction(title: DivoStrings.delete, style: .destructive) { [weak self] _ in
            self?.deleteEvent(eventId: eventId)
        })
        self.present(alert, animated: true)
    }

    private func deleteEvent(eventId: Int) {
        Task { @MainActor in
            do {
                let _: DeleteEventResponse = try await DivoAPIClient.shared.request(
                    path: "/event/\(eventId)",
                    method: "DELETE"
                )

                divoTrack(.eventDeleted(eventId: Int64(eventId)))

                NotificationCenter.default.post(
                    name: DivoConfig.divoEventDeleted,
                    object: nil,
                    userInfo: ["eventId": eventId]
                )
                
                self.onEventModified?()
                self.navigationController?.popViewController(animated: true)
                
            } catch {
                let userMsg = (error as? DivoAPIError)?.userFacingMessage ?? DivoStrings.failedToDelete
                self.controllerNode.showSnackbar(
                    message: userMsg,
                    style: .error
                )
            }
        }
    }
    
    private func sharePressed() {
        guard !isPreviewMode, let eventId = eventId else { return }
        
        let shareURL = URL(string: "\(DivoConfig.shareBaseURL)/event/\(eventId)")!
        let shareItem = DivoShareItemSource(
            url: shareURL,
            title: eventData?.title ?? "",
            subtitle: eventData?.type?.title ?? "",
            image: controllerNode.coverImage
        )
        let activityVC = UIActivityViewController(activityItems: [shareItem], applicationActivities: nil)
        self.present(activityVC, animated: true)
    }

    private func bookmarkPressed() {
        guard !isPreviewMode, isMyEvent != true, let eventId = eventId, !isFavouriteRequestInFlight else { return }

        let previousIsFavourite = currentIsFavourite
        let previousCount = currentFavoritesCount
        let newIsFavourite = !previousIsFavourite
        let newCount = max(0, previousCount + (newIsFavourite ? 1 : -1))

        // Оптимистично переключаем закладку — сервер подтвердит или откатим при ошибке.
        currentIsFavourite = newIsFavourite
        currentFavoritesCount = newCount
        controllerNode.updateFavouriteState(isFavourite: newIsFavourite, favoritesCount: newCount)

        isFavouriteRequestInFlight = true
        let path = newIsFavourite ? "/event/\(eventId)/set-favourite" : "/event/\(eventId)/drop-favourite"
        divoTrack(.eventFavoriteToggled(eventId: Int64(eventId), isFavorite: newIsFavourite))

        Task { @MainActor in
            do {
                _ = try await DivoAPIClient.shared.requestRawData(path: path, method: "POST")
                isFavouriteRequestInFlight = false
                onEventModified?()
            } catch {
                isFavouriteRequestInFlight = false
                currentIsFavourite = previousIsFavourite
                currentFavoritesCount = previousCount
                controllerNode.updateFavouriteState(isFavourite: previousIsFavourite, favoritesCount: previousCount)
                let userMsg = (error as? DivoAPIError)?.userFacingMessage ?? DivoStrings.savedProfilesLoadFailed
                controllerNode.showSnackbar(message: userMsg, style: .error)
                divoLog("[DivoAPI] favourite toggle error: \(error)", level: .error)
            }
        }
    }

    /// Лайк события: оптимистично переключаем счётчик, затем set-like/drop-like; при ошибке — откат.
    private func likePressed() {
        guard !isPreviewMode, isMyEvent != true, let eventId = eventId, !isLikeRequestInFlight else { return }

        let previousIsLiked = currentIsLiked
        let previousCount = currentLikesCount
        let newIsLiked = !previousIsLiked
        let newCount = max(0, previousCount + (newIsLiked ? 1 : -1))

        currentIsLiked = newIsLiked
        currentLikesCount = newCount
        controllerNode.updateLikeState(isLiked: newIsLiked, likesCount: newCount)

        isLikeRequestInFlight = true
        let path = newIsLiked ? "/event/\(eventId)/set-like" : "/event/\(eventId)/drop-like"

        Task { @MainActor in
            do {
                _ = try await DivoAPIClient.shared.requestRawData(path: path, method: "POST")
                isLikeRequestInFlight = false
                onEventModified?()
            } catch {
                isLikeRequestInFlight = false
                currentIsLiked = previousIsLiked
                currentLikesCount = previousCount
                controllerNode.updateLikeState(isLiked: previousIsLiked, likesCount: previousCount)
                let userMsg = (error as? DivoAPIError)?.userFacingMessage ?? DivoStrings.savedProfilesLoadFailed
                controllerNode.showSnackbar(message: userMsg, style: .error)
                divoLog("[DivoAPI] like toggle error: \(error)", level: .error)
            }
        }
    }

    private func applyPressed() {
        divoLog("Apply button pressed")
        guard let eventId = self.eventId, let eventData = self.eventData else { return }
        divoTrack(.eventApplyStarted(eventId: Int64(eventId), userId: Int64(DivoConfig.currentDivoUserId ?? 0)))

        // Инициализируем новый контроллер подтверждения параметров
        let confirmationController = EventApplyConfirmationController(
            context: self.context,
            eventId: eventId,
            eventData: eventData
        )
        
        // При успешной отправке заявки обновляем текущий экран деталей
        confirmationController.onApplySuccess = { [weak self] in
            self?.getEvent()
            self?.onEventModified?()
        }
        
        // Пушим экран в стек навигации
        self.push(confirmationController)
    }
    
    // Открытие галереи на полный экран
    private func openFullScreenGallery(for uuid: String) {
        guard let initialIndex = self.currentGalleryPhotos.firstIndex(where: { $0.photo.fileUuid == uuid }) else { return }
        
        let galleryController = ProfileGalleryController(
            context: self.context,
            photos: self.currentGalleryPhotos,
            initialIndex: initialIndex,
            isVideoGallery: false,
            isOwnProfile: false,
            isLocalOnly: false
        )

        self.activeGalleryController = galleryController
        self.push(galleryController)
    }

    // Метод для перехода на новый экран списка заявок
    private func viewApplicationsPressed() {
        guard let eventId = self.eventId else { return }
        
        let listController = ApplicationsListController(
            context: self.context,
            eventId: eventId
        )
        
        self.push(listController)
    }

    @objc private func handleGlobalEventCreated() {
        self.getEvent()
        self.onEventModified?()
    }
}
