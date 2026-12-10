import Foundation

/// Ключи серверных feature-флагов.
/// Источник истины — админка: /admin/system/feature-flags (API: GET /system/feature-flags).
public enum DivoFeatureKey {
    /// Face Recognition: экран поиска по лицу и все входы в него
    /// («Найти похожие» в профиле, поиск по фото и история в поиске моделей).
    public static let faceRecognition = "face_recognition"
}

/// Feature-флаги из админки бэкенда: GET /system/feature-flags →
/// { "data": [{ "feature": "face_recognition", "flag": 0|1 }] }.
///
/// Значения кэшируются в UserDefaults, чтобы синхронно читаться из UI при старте.
/// Ключа нет (флаги ещё не загрузились / выключено в админке) → возвращается default,
/// т.е. поведение fail-closed: фича скрыта, пока админка явно не включит её.
public final class DivoRemoteFeatureFlags: DivoFeatureFlags {
    public static let shared = DivoRemoteFeatureFlags()

    private struct Entry: Decodable {
        let feature: String
        let flag: Int
    }

    private struct Response: Decodable {
        let data: [Entry]?
    }

    private static let cacheKey = "DivoRemoteFeatureFlags.cache"

    private let lock = NSLock()
    private var values: [String: Int]

    private init() {
        self.values = UserDefaults.standard.dictionary(forKey: Self.cacheKey) as? [String: Int] ?? [:]
    }

    // MARK: - DivoFeatureFlags

    public func bool(forKey key: String, defaultValue: Bool) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let value = self.values[key] else { return defaultValue }
        return value != 0
    }

    public func string(forKey key: String) -> String? {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let value = self.values[key] else { return nil }
        return String(value)
    }

    public func int(forKey key: String, defaultValue: Int) -> Int {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.values[key] ?? defaultValue
    }

    public func refresh() async {
        do {
            let response: Response = try await DivoAPIClient.shared.request(
                path: "/system/feature-flags",
                method: "GET"
            )
            var updated: [String: Int] = [:]
            for entry in response.data ?? [] {
                updated[entry.feature] = entry.flag
            }
            self.store(updated)
            UserDefaults.standard.set(updated, forKey: Self.cacheKey)
            divoLog("DivoRemoteFeatureFlags: \(updated.count) flags loaded", level: .info)
        } catch {
            divoLog("DivoRemoteFeatureFlags refresh failed: \(error)", level: .error)
        }
    }

    /// Синхронная запись под локом: Swift 6 запрещает lock()/unlock()
    /// в async-контексте (noasync), поэтому критическая секция живёт в sync-методе.
    private func store(_ updated: [String: Int]) {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.values = updated
    }
}