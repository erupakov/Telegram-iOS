import Foundation
import DivoCore
import DivoUIKit

/// Роли и подроли для блока «Кто может участвовать» при создании события.
///
/// «Талант» (`new_face`) — роль-зонтик: при её выборе отмечаются все подроли.
/// Подроли совпадают со значениями `subrole` бэкенда (`UserSubrole`).
enum DivoEventRoles {
    static let modelRoleId = "model"
    static let talentRoleId = "new_face"

    /// Все подроли талантов/креативных профессий, допустимые в кастинге.
    static let subroleIds: [String] = [
        "ai_creator",
        "new_talent",
        "actor",
        "singer",
        "photographer",
        "stylist",
        "mua",
        "hair_stylist",
        "fashion_designer",
        "videographer",
        "creative_director",
        "studio",
    ]

    static var options: [FilterOptionItem] {
        [
            FilterOptionItem(id: "all", title: DivoStrings.feedSearchAllRoles),
            FilterOptionItem(id: modelRoleId, title: DivoStrings.roleModel),
            FilterOptionItem(id: talentRoleId, title: DivoStrings.roleNewFace),
        ] + subroleIds.map { FilterOptionItem(id: $0, title: title(for: $0) ?? $0) }
    }

    static func title(for id: String) -> String? {
        switch id {
        case "model": return DivoStrings.roleModel
        case "new_face": return DivoStrings.roleNewFace
        case "fan": return DivoStrings.roleFan
        case "ai_creator": return DivoStrings.onboardingRoleDancer
        case "new_talent": return DivoStrings.onboardingRoleNewTalent
        case "actor": return DivoStrings.onboardingRoleActor
        case "singer": return DivoStrings.onboardingRoleSingerPerformer
        case "photographer": return DivoStrings.onboardingRolePhotographer
        case "stylist": return DivoStrings.onboardingRoleStylist
        case "mua": return DivoStrings.onboardingRoleMakeupArtist
        case "hair_stylist": return DivoStrings.onboardingRoleHairStylist
        case "fashion_designer": return DivoStrings.onboardingRoleFashionDesigner
        case "videographer": return DivoStrings.onboardingRoleVideographer
        case "creative_director": return DivoStrings.onboardingRoleCreativeDirector
        case "studio": return DivoStrings.onboardingRoleStudioLocation
        default: return nil
        }
    }

    /// Для показа в пикере: выбранную роль «Талант» раскрываем в подроли,
    /// чтобы чекбоксы совпадали с поведением «роль → все подроли».
    static func expandedSelection(_ ids: [String]) -> [String] {
        guard ids.contains(talentRoleId) else { return ids }
        return Array(Set(ids).union(subroleIds))
    }

    /// Перед сохранением: полный набор подролей (с ролью «Талант» или без неё)
    /// сворачиваем в `new_face`, чтобы не хранить 12 дублирующих значений.
    static func normalizedSelection(_ ids: [String]) -> [String] {
        let selected = Set(ids)
        guard selected.contains(talentRoleId) || Set(subroleIds).isSubset(of: selected) else {
            return ids
        }

        var result = ids.filter { !subroleIds.contains($0) }
        if !result.contains(talentRoleId) {
            result.append(talentRoleId)
        }
        return result
    }

    /// Все конкретные опции пикера (без мастер-пункта «all»).
    private static var allSelectionIds: Set<String> {
        Set(options.dropFirst().map { $0.id })
    }

    /// Набор ролей, которым Android сворачивает «Все роли» (model + fan + new_face).
    private static let androidAllRoleIds: Set<String> = ["model", "new_face", "fan"]

    /// Полный набор ролей («Все» в пикере) — с учётом наборов iOS и Android.
    static func isAllSelection(_ ids: [String]) -> Bool {
        let selected = Set(ids)
        if selected.contains("all") { return true }
        if selected.isEmpty { return false }
        return allSelectionIds.isSubset(of: selected) || androidAllRoleIds.isSubset(of: selected)
    }

    /// Подписи ролей для показа в параметрах/чек-листе; полный набор — одним словом «Все».
    static func displayValue(_ ids: [String]) -> String {
        if isAllSelection(ids) {
            return DivoStrings.debugAll
        }
        return ids.map { title(for: $0) ?? $0 }.joined(separator: ", ")
    }

    /// Совпадение требований события с ролью/подролью пользователя.
    /// «Талант» покрывает всех обладателей роли new_face независимо от подроли.
    static func matches(requiredIds: [String], userRole: String?, userSubrole: String?) -> Bool {
        let role = userRole?.lowercased()
        let subrole = userSubrole?.lowercased()
        let talentRoles: Set<String> = [talentRoleId, "new_talent"]

        return requiredIds.contains { rawId in
            let id = rawId.lowercased()
            if id == role || id == subrole {
                return true
            }
            if id == talentRoleId, let role, talentRoles.contains(role) {
                return true
            }
            return false
        }
    }

    /// Правило мультиселекта: выбор «Таланта» отмечает все подроли,
    /// снятие хотя бы одной подроли снимает роль-зонтик.
    static func transformSelection(changedId: String, selection: Set<String>) -> Set<String> {
        var result = selection
        let children = Set(subroleIds)

        if changedId == talentRoleId {
            if result.contains(talentRoleId) {
                result.formUnion(children)
            } else {
                result.subtract(children)
            }
        } else if children.contains(changedId) && !children.isSubset(of: result) {
            result.remove(talentRoleId)
        }

        return result
    }
}