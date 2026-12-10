import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import AccountContext
import TelegramCore
import TelegramPresentationData
import TelegramBaseController
import SettingsUI
import AppBundle
import DivoCore
import DivoUIKit
import EventsUI
import ProfileScreenUI
import OnboardingUI

public final class DivoSettingsController: TelegramBaseController {

    private var controllerNode: DivoSettingsNode {
        return self.displayNode as! DivoSettingsNode
    }

    private let _ready = Promise<Bool>(true)
    override public var ready: Promise<Bool> {
        return self._ready
    }

    private let context: AccountContext
    private var presentationData: PresentationData

    private var userDetailData: UserDetail?
    private var isProfileLoaded = false

    private var notificationObservers: [NSObjectProtocol] = []

    public init(context: AccountContext) {
        self.context = context
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }

        super.init(context: context, navigationBarPresentationData: nil)

        self.tabBarItem.title = DivoStrings.tabSettings
        let settingsIcon = generateTintedImage(image: UIImage(bundleImageName: "Chat List/Tabs/IconSettings"), color: DivoColorPalette.tabIconDark)
        let settingsIconSelected = generateTintedImage(image: UIImage(bundleImageName: "Chat List/Tabs/IconSettings"), color: DivoColorPalette.tabActiveIcon)
        self.tabBarItem.image = settingsIcon
        self.tabBarItem.selectedImage = settingsIconSelected

        let center = NotificationCenter.default
        notificationObservers.append(center.addObserver(forName: DivoConfig.tokenDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reloadProfile()
        })
        notificationObservers.append(center.addObserver(forName: DivoConfig.profileDidUpdateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reloadProfile()
        })
        notificationObservers.append(center.addObserver(forName: DivoStrings.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.tabBarItem.title = DivoStrings.tabSettings
        })
        notificationObservers.append(center.addObserver(forName: DivoDebugFlags.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            // Debug-флаг прячет/показывает «Launch onboarding»-row под логаутом.
            self?.controllerNode.applyOnboardingEntryVisibility()
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        notificationObservers.forEach(NotificationCenter.default.removeObserver)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        // DIVO свёрстан под светлую палитру — форсим .light
        overrideUserInterfaceStyle = .light
        divoTrack(.settingsOpened)
    }

    override public func loadDisplayNode() {
        self.displayNode = DivoSettingsNode(context: self.context)

        self.controllerNode.onProfileTapped = { [weak self] in
            self?.openMyProfile()
        }
        self.controllerNode.onSetUsernameTapped = { [weak self] in
            self?.openSetName()
        }
        self.controllerNode.onFillParametersTapped = { [weak self] in
            self?.openMyParameters()
        }
        self.controllerNode.onSavedProfilesTapped = { [weak self] in
            self?.openSavedProfiles()
        }
        self.controllerNode.onNotificationsTapped = { [weak self] in
            self?.openNotifications()
        }
        self.controllerNode.onPrivacyTapped = { [weak self] in
            self?.openPrivacy()
        }
        self.controllerNode.onDataStorageTapped = { [weak self] in
            self?.openDataStorage()
        }
        self.controllerNode.onLanguageTapped = { [weak self] in
            self?.openLanguagePicker()
        }
        self.controllerNode.onQrTapped = { [weak self] in
            self?.openQrCode()
        }

        self.controllerNode.presentController = { [weak self] vc in
            self?.view.window?.rootViewController?.present(vc, animated: true)
        }

        self.controllerNode.saveMeasuringSystem = { [weak self] measuring in
            self?.handleSaveMeasuringSystem(with: measuring)
        }

        self.controllerNode.onOnboardingEntryTapped = { [weak self] in
            self?.launchOnboardingDebug()
        }

        self.controllerNode.onLogOutTapped = { [weak self] in
            self?.presentLogOutConfirmation()
        }

        self.displayNodeDidLoad()
    }

    private func presentLogOutConfirmation() {
        DivoAlertView.present(
            title: DivoStrings.logOutConfirmation,
            cancelTitle: DivoStrings.cancel,
            actionTitle: DivoStrings.logOut,
            actionHandler: { [weak self] in
                self?.performLogOut()
            }
        )
    }

    private func performLogOut() {
        let _ = logoutFromAccount(
            id: context.account.id,
            accountManager: context.sharedContext.accountManager,
            alreadyLoggedOutRemotely: false
        ).start()
    }

    /// Запускает регистрационный онбординг модально, минуя авторизацию. Используется только из
    /// debug-row под логаутом (виден если включён `DivoDebugFlags.showOnboardingEntry`).
    /// `forceFresh: false` — продолжаем сохранённый прогресс, чтобы можно было закрыть онбординг,
    /// вернуться и продолжить заполнение. Сбросить прогресс — Debug Menu → Onboarding → Clear progress.
    private func launchOnboardingDebug() {
        weak var onboardingHolder: UIViewController?
        let controller = OnboardingRegistrationEntry.makeController(forceFresh: false) { _ in
            // Закрываем сам онбординг — работает для обоих кейсов:
            // - presented modal (как сейчас): `dismiss` идёт через presenting controller;
            // - pushed: pop'аем к предыдущему контроллеру в стэке.
            guard let onb = onboardingHolder else { return }
            if onb.presentingViewController != nil {
                onb.dismiss(animated: true)
                return
            }
            if let nav = onb.navigationController,
               let idx = nav.viewControllers.firstIndex(of: onb), idx > 0 {
                nav.popToViewController(nav.viewControllers[idx - 1], animated: true)
                return
            }
            onb.dismiss(animated: true)
        }
        onboardingHolder = controller
        controller.modalPresentationStyle = .fullScreen
        present(controller, animated: true)
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        self.controllerNode.containerLayoutUpdated(layout, navigationBarHeight: self.navigationLayout(layout: layout).navigationFrame.maxY)
    }

    override public func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !isProfileLoaded {
            loadProfileData()
        }
    }

    // MARK: - Actions

    private func openMyProfile() {
        guard let user = userDetailData else { return }
        let profileModel = ProfileModel(
            name: user.fullName ?? "",
            age: nil,
            location: "",
            isVerified: false,
            likesCount: "0",
            viewsCount: "0",
            savesCount: "0",
            biography: user.model?.description ?? "",
            socialMediaHandles: [],
            isMyProfile: true,
            userId: user.id,
            role: user.role,
            avatarImageURL: CDNURLHelper.convertToCDNURL(user.avatar?.fullUrl)
        )
        let profileController = PublicProfileScreenController(context: context, model: profileModel)
        if let nav = self.navigationController as? NavigationController {
            nav.pushViewController(profileController, animated: true)
        }
    }

    private func openMyParameters() {
        let profileController = EditParametersController(context: context, userDetailData: self.userDetailData)
        profileController.delegate = self
        if let nav = self.navigationController as? NavigationController {
            nav.pushViewController(profileController, animated: true)
        }
    }

    private func openSetName() {
        let controller = SetNameController(context: context, userDetail: userDetailData)
        controller.delegate = self
        if let nav = self.navigationController as? NavigationController {
            nav.pushViewController(controller, animated: true)
        }
    }

    private func openLanguagePicker() {
        let pickerController = DivoLanguagePickerController(context: context)
        if let nav = self.navigationController as? NavigationController {
            nav.pushViewController(pickerController, animated: true)
        }
    }

    private func openSavedProfiles() {
        guard let navigationController = self.navigationController as? NavigationController else { return }
        let sheet = DivoSavedProfilesSheetController()
        sheet.onProfileSelected = { [weak self, weak navigationController] user in
            guard let self, let navigationController else { return }
            let profileModel = ProfileModel(
                name: user.fullName ?? "",
                age: nil,
                location: "",
                isVerified: false,
                likesCount: "0",
                viewsCount: "0",
                savesCount: "0",
                biography: "",
                socialMediaHandles: [],
                userId: user.id,
                role: user.role,
                avatarImageURL: CDNURLHelper.convertToCDNURL(user.avatarURLString)
            )
            let profileController = PublicProfileScreenController(context: self.context, model: profileModel)
            navigationController.pushViewController(profileController, animated: true)
        }
        sheet.onEventSelected = { [weak self, weak navigationController] eventId in
            guard let self, let navigationController else { return }
            let controller = EventDetailController(
                context: self.context,
                eventId: eventId,
                isMyEvent: false,
                isAgency: Role(apiRole: self.userDetailData?.role) == .agency
            )
            navigationController.pushViewController(controller, animated: true)
        }
        self.view.window?.rootViewController?.present(sheet, animated: true)
    }

    private func openNotifications() {
        let controller = notificationsAndSoundsController(context: context, exceptionsList: nil)
        if let nav = self.navigationController as? NavigationController {
            nav.pushViewController(controller, animated: true)
        }
    }

    private func openPrivacy() {
        let controller = context.sharedContext.makePrivacyAndSecurityController(context: context)
        if let nav = self.navigationController as? NavigationController {
            nav.pushViewController(controller, animated: true)
        }
    }

    private func openDataStorage() {
        let controller = context.sharedContext.makeDataAndStorageController(context: context, sensitiveContent: false)
        if let nav = self.navigationController as? NavigationController {
            nav.pushViewController(controller, animated: true)
        }
    }

    private func openQrCode() {
        guard let user = userDetailData else { return }
        let shareURL = "\(DivoConfig.shareBaseURL)/profile/\(user.id)"
        if let nav = self.navigationController as? NavigationController {
            nav.pushViewController(DivoQrController(shareURL: shareURL), animated: true)
        }
    }

    private func loadProfileData() {
        self.controllerNode.markLoading()

        Task { @MainActor in
            do {
                let response: UserDetailResponse = try await DivoAPIClient.shared.request(path: "/user/info")
                DivoMeasuringSystem.updateCurrent(response.data.measuringSystem)
                self.isProfileLoaded = true
                self.userDetailData = response.data
                self.controllerNode.updateWithProfile(response.data)
            } catch {
                self.controllerNode.markFailed()
                self.controllerNode.showSnackbar(
                    message: DivoStrings.failedLoadInteractionList,
                    style: .error,
                    retryAction: { [weak self] in
                        self?.controllerNode.hideSnackbar(animated: true)
                        self?.loadProfileData()
                    },
                    persistent: true
                )
            }
        }
    }

    private func reloadProfile() {
        isProfileLoaded = false
        loadProfileData()
    }

    private func handleSaveMeasuringSystem(with rawData: String?) {
        Task { @MainActor in
            do {
                let request = UpdateMeasuringSystemRequest(measuringSystem: rawData)
                let _: UpdateBiographyPageResponse = try await DivoAPIClient.shared.request(
                    path: "/user/update-profile",
                    method: "POST",
                    body: request
                )
                DivoMeasuringSystem.updateCurrent(rawData)
                if let rawData {
                    divoTrack(.measurementSystemChanged(system: rawData))
                }
                self.reloadProfile()
            } catch {
                self.controllerNode.showSnackbar(
                    message: DivoStrings.failedMeasuringSystemUpdated,
                    style: .error
                )
            }
        }
    }
}

extension DivoSettingsController: EditParametersDelegate {
    func didUpdateParametersData() {
        self.reloadProfile()

        self.controllerNode.showSnackbar(
            message: DivoStrings.parametersUpdated,
            style: .success
        )
    }
}

extension DivoSettingsController: SetNameDelegate {
    func didUpdateName() {
        self.reloadProfile()

        self.controllerNode.showSnackbar(
            message: DivoStrings.profileUpdated,
            style: .success
        )
    }
}
