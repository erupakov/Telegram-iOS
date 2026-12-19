import Foundation

/// Пользовательские свойства GA4 из §7.2 Spec_3 (DIVO GA4 Implementation Spec):
/// user_role (ID роли A1–E1), role_category, signup_date, city_id, account_kind, user_id.
///
/// GA4 user properties сбрасываются при холодном старте до/после логина, поэтому role id и дата
/// регистрации хранятся локально и повторно выставляются `restore()` при старте приложения
/// (вызывается из `DivoFirebaseBootstrap.configure()`).
public enum DivoAnalyticsUserProperties {
    private static let roleIdKey = "divo.analytics.role_id"
    private static let signupDateKey = "divo.analytics.signup_date"

    /// ID выбранной в онбординге роли (A1–E1): user_role + role_category.
    public static var roleId: String? {
        get {
            UserDefaults.standard.string(forKey: roleIdKey)
        }
        set {
            if let value = newValue, !value.isEmpty {
                UserDefaults.standard.set(value, forKey: roleIdKey)
                divoSetUserProperty("user_role", value)
                divoSetUserProperty("role_category", roleCategory(for: value))
            } else {
                UserDefaults.standard.removeObject(forKey: roleIdKey)
                divoSetUserProperty("user_role", nil)
                divoSetUserProperty("role_category", nil)
            }
        }
    }

    /// Категория роли по её ID: A1–A6 → hiring_org, B1–B4 → hiring_individual,
    /// C1–C8 → creative, D1–D5 → talent, E1 → audience.
    public static func roleCategory(for roleId: String) -> String? {
        guard let letter = roleId.first else { return nil }
        switch letter {
        case "A": return "hiring_org"
        case "B": return "hiring_individual"
        case "C": return "creative"
        case "D": return "talent"
        case "E": return "audience"
        default: return nil
        }
    }

    /// signup_date — ISO-дата (YYYY-MM-DD) момента sign_up_complete.
    public static func setSignupDate(_ date: Date) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let value = formatter.string(from: date)
        UserDefaults.standard.set(value, forKey: signupDateKey)
        divoSetUserProperty("signup_date", value)
    }

    /// GA4 User-ID — внутренний id аккаунта (не email). nil — очистить (выход из аккаунта).
    public static func setUserId(_ userId: Int?) {
        divoSetAnalyticsUserId(userId.map { String($0) })
    }

    /// account_kind: ACQ-001 считает только regular; тестовые/внутренние аккаунты — test/internal.
    public static func setAccountKind(_ kind: String = "regular") {
        divoSetUserProperty("account_kind", kind)
    }

    /// Профиль текущего пользователя (из /user/info): city_id (GeoNames id города профиля).
    public static func applyProfile(_ detail: UserDetail?) {
        guard let detail = detail else { return }
        if let cityId = detail.city?.id, cityId > 0 {
            divoSetUserProperty("city_id", String(cityId))
        }
    }

    /// Повторно выставить сохранённые свойства при старте приложения.
    public static func restore() {
        if let roleId = roleId {
            divoSetUserProperty("user_role", roleId)
            divoSetUserProperty("role_category", roleCategory(for: roleId))
        }
        if let signupDate = UserDefaults.standard.string(forKey: signupDateKey) {
            divoSetUserProperty("signup_date", signupDate)
        }
        setAccountKind()
        setUserId(DivoConfig.currentDivoUserId)
    }
}
