import Foundation
import DivoCore
import FirebaseCore
import FirebaseCrashlytics
import FirebaseRemoteConfig

public enum DivoFirebaseBootstrap {
    public static func configure() {
        guard FirebaseApp.app() == nil else {
            divoLog("DivoFirebaseBootstrap.configure() — already configured, skip", level: .info)
            return
        }

        let options = FirebaseOptions(
            googleAppID: DivoFirebaseConfig.googleAppID,
            gcmSenderID: DivoFirebaseConfig.gcmSenderID
        )
        options.apiKey = DivoFirebaseConfig.apiKey
        options.clientID = DivoFirebaseConfig.clientID
        options.bundleID = DivoFirebaseConfig.bundleID
        options.projectID = DivoFirebaseConfig.projectID
        options.storageBucket = DivoFirebaseConfig.storageBucket
        options.databaseURL = DivoFirebaseConfig.databaseURL

        FirebaseApp.configure(options: options)

        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(true)

        DivoErrorReporterRegistry.current = DivoFirebaseCrashlyticsReporter()
        // Feature-флаги живут в админке бэкенда (DivoRemoteFeatureFlags регистрируется в
        // DivoBootstrap) — Firebase Remote Config для флагов больше не используется,
        // иначе он перетёр бы провайдера из админки.
        DivoAnalyticsRegistry.current = DivoFirebaseAnalytics()
        // §7.2: повторно выставляем сохранённые user properties (user_role/role_category/signup_date, user_id).
        DivoAnalyticsUserProperties.restore()
        // Авто-screen_view выключен в Info.plist — экраны трекаем сами, с человеческими именами.
        DivoScreenTracking.install()
        // Мост чат-событий из Telegram-слоя (он постит NotificationCenter, см. DivoChatAnalyticsBridge).
        DivoChatAnalyticsBridge.install()

        configureRemoteConfig()

        divoLog("Firebase configured, projectID=\(DivoFirebaseConfig.projectID)", level: .info)
    }

    private static func configureRemoteConfig() {
        let remoteConfig = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 0
        remoteConfig.configSettings = settings
        Task {
            do {
                _ = try await remoteConfig.fetchAndActivate()
                divoLog("RemoteConfig fetched", level: .info)
            } catch {
                divoLog("RemoteConfig fetch failed: \(error)", level: .error)
            }
        }
    }
}
