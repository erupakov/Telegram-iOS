import Foundation

public struct UserDetailResponse: Decodable {
    public let message: String?
    public let data: UserDetail
    public let errors: DivoResponseErrors?
}

public struct UserDetail: Decodable {
    public let id: Int
    public let fullName: String?
    public let gender: UserGender?
    public let birthday: String?
    public let city: UserCity?
    public let email: String?
    public let phone: String?
    public let telegramId: Int?
    /// access_hash пользователя в teamgram: без него users.getUsers не отдаёт тех, кого нет у нас в
    /// кэше (не было переписки / не в контактах) — «Написать» в профиле не открывал чат.
    public var telegramAccessHash: Int64? { telegramAccessHashValue?.value }
    private let telegramAccessHashValue: DivoLenientInt64?
    public let photo: UserFile?
    public let avatar: UserFile?
    public let role: String?
    public let subrole: String?
    public let roleLabel: String?
    public let measuringSystem: String?
    public let pushNotifications: Bool?
    public let isPremium: Bool?
    public let model: UserModelInfo?
    public let customer: UserCustomerInfo?
    public let agency: UserAgencyInfo?
    public let agencyEmployee: UserAgencyEmployeeInfo?
    public let statistic: UserStatistic?
    public let isFavorite: Bool?
    public let isFollowed: Bool?
    public let isLikedByUser: Bool?
    public let userRatingStatus: String?
    public let userSocialNetworks: [UserSocialNetwork]?
    /// Заглушка вместо профиля, если между текущим пользователем и этим есть блокировка (в любую
    /// сторону): `{ "id": 42, "isUnavailable": true }` без остальных полей. Проверять до разбора профиля.
    public let isUnavailable: Bool?

    enum CodingKeys: String, CodingKey {
        case id, fullName, gender, birthday, city, email, phone
        case telegramId
        case telegramAccessHashValue = "telegramAccessHash"
        case photo, avatar, role, subrole, roleLabel
        case measuringSystem, pushNotifications
        case isPremium = "is_premium"
        case model, customer, agency, agencyEmployee
        case statistic, isFavorite, isFollowed, isLikedByUser
        case userRatingStatus, userSocialNetworks
        case isUnavailable
    }
}

/// Int64, который бэк может прислать числом или строкой (access_hash не влезает в Double без потерь,
/// поэтому часть бэкендов отдаёт его строкой). Нераспознанное значение → nil, а не ошибка разбора
/// всего ответа.
public struct DivoLenientInt64: Decodable {
    public let value: Int64?

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int64.self) {
            self.value = number
        } else if let string = try? container.decode(String.self), let number = Int64(string.trimmingCharacters(in: .whitespaces)) {
            self.value = number
        } else {
            self.value = nil
        }
    }
}

public struct UserGender: Decodable {
    public let id: String
    public let title: String
}

public struct UserCity: Codable {
    public let id: Int
    public let countryCode: String?
    public let countryName: String?
    public let areaName: String?
    public let name: String?
}

public struct UserFile: Decodable {
    public let fileName: String?
    public let fullUrl: String?
    public let fileExtension: String?
    public let fileUuid: String?
    public let photoId: Int?

    enum CodingKeys: String, CodingKey {
        case fileName, fullUrl
        case fileExtension = "extension"
        case fileUuid
        case photoId = "photo_id"
    }

    public init(fileName: String?, fullUrl: String?, fileExtension: String?, fileUuid: String?, photoId: Int? = nil) {
        self.fileName = fileName
        self.fullUrl = fullUrl
        self.fileExtension = fileExtension
        self.fileUuid = fileUuid
        self.photoId = photoId
    }
}

public struct LinksData {
    public let tiktokUrl: String?
    public let youtubeUrl: String?
    public let telegramUrl: String?
    public let instagramUrl: String?
    public let websiteUrl: String?

    public init(tiktokUrl: String?, youtubeUrl: String?, telegramUrl: String?, instagramUrl: String?, websiteUrl: String?) {
        self.tiktokUrl = tiktokUrl
        self.youtubeUrl = youtubeUrl
        self.telegramUrl = telegramUrl
        self.instagramUrl = instagramUrl
        self.websiteUrl = websiteUrl
    }
}

public struct UpdateSocialLinksRequest: Encodable {
    public let model: ModelData

    public struct ModelData: Encodable {
        public let tiktokUrl: String?
        public let youtubeUrl: String?
        public let telegramUrl: String?
        public let instagramUrl: String?
        public let websiteUrl: String?

        public init(tiktokUrl: String?, youtubeUrl: String?, telegramUrl: String?, instagramUrl: String?, websiteUrl: String?) {
            self.tiktokUrl = tiktokUrl
            self.youtubeUrl = youtubeUrl
            self.telegramUrl = telegramUrl
            self.instagramUrl = instagramUrl
            self.websiteUrl = websiteUrl
        }
    }

    public init(model: ModelData) {
        self.model = model
    }
}

public struct UpdateSocialLinksResponse: Decodable {
    public let message: String?
    public let data: UserDetail?
    public let errors: DivoResponseErrors?

    public init(message: String?, data: UserDetail?, errors: DivoResponseErrors?) {
        self.message = message
        self.data = data
        self.errors = errors
    }
}

public struct UserModelInfo: Decodable {
    public let agency: UserAgencyInfo?
    public let education: String?
    public let workExperience: String?
    public let languages: String?
    public let profileUrl: String?
    public let description: String?
    public let tiktokUrl: String?
    public let youtubeUrl: String?
    public let telegramUrl: String?
    public let instagramUrl: String?
    public let websiteUrl: String?
    public let additionalInformation: String?
    public let hasInternationalPassport: Bool?
    public let hasTattoo: Bool?
    public let hasPiercing: Bool?
    public let hasActingEducation: Bool?
    public let appearance: UserAppearance?
}

public struct UserAgencyRef: Decodable {
    public let id: Int?
    public let name: String?
}

public struct UserAppearance: Decodable {
    public let measuringSystem: String?
    public let height: Double?
    public let weight: Double?
    public let breastSize: String?
    public let waist: Double?
    public let hips: Double?
    public let shoesSize: Double?
    public let hairColor: UserColorOption?
    public let hairLength: UserColorOption?
    public let eyeColor: UserColorOption?
    public let skinColor: UserColorOption?
}

public struct UserColorOption: Decodable {
    public let id: Int?
    public let title: String?
}

public struct UserCustomerInfo: Decodable {
    public let companyName: String?
}

public struct UserAgencyInfo: Decodable {
    public let id: Int?
    public let title: String?
    public let site: String?
    public let email: String?
    public let description: String?
    public let employeeTitle: String?
    public let address: AgencyAddress?
    public let photo: UserFile?
    public let background: UserFile?
}

public struct AgencyAddress: Decodable {
    public let street: String?
    public let house: String?
    public let apartment: String?
    public let formatted: String?
    public let latitude: Double?
    public let longitude: Double?
    public let city: UserCity?
}
public struct UserAgencyEmployeeInfo: Decodable {
    public let agencyId: Int?
    public let position: String?
}

public struct UserStatistic: Decodable {
    public let followersCount: Int?
    public let followingCount: Int?
    public let viewsCount: Int?
    public let likesCount: Int?
    public let sentToAgenciesCount: Int?
    public let modelsCount: Int?
}

public struct UserSocialNetwork: Decodable {
    public let id: Int?
    public let nickname: String?
    public let link: String?
    public let socialNetwork: SocialNetworkItem?
}

public struct SocialNetworkItem: Decodable {
    public let id: Int?
    public let name: String?
    public let provider: String?
}

public struct SocialNetworkListResponse: Decodable {
    public let message: String?
    public let data: [SocialNetworkItem]?
    public let errors: DivoResponseErrors?
}

public struct UserSocialNetworkUpsertRequest: Encodable {
    public let socialNetworkId: Int
    public let nickname: String?
    public let link: String?

    public init(socialNetworkId: Int, nickname: String?, link: String?) {
        self.socialNetworkId = socialNetworkId
        self.nickname = nickname
        self.link = link
    }
}

public struct UserSocialNetworkMutationResponse: Decodable {
    public let message: String?
    public let errors: DivoResponseErrors?
}

public extension Double {
    var clean: String {
        return self.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", self) : String(self)
    }
}

public struct UpdateMeasuringSystemRequest: Encodable {
    public let measuringSystem: String?

    public init(measuringSystem: String? = nil) {
        self.measuringSystem = measuringSystem
    }
}

public struct UpdateBiographyPageRequest: Encodable {
    public let fullName: String?
    public let gender: String?
    public let geoCityId: Int?
    public let birthday: String?
    public let model: ModelData?
    public let avatar: AvatarUuid?
    public let photo: AvatarUuid?
    /// Подроль new_face (`ai_creator`…). nil не кодируется — бэк оставляет текущую подроль.
    public let subrole: String?
    /// true в конце онбординга. Без него бэк держит `is_registration_finished = false`: карточка профиля
    /// в ленте неактивна, профиль не лайкается (404). nil не кодируется — бэк не меняет флаг.
    public let isRegistrationFinished: Bool?

    public struct AvatarUuid: Encodable {
        public let uuid: String
        public init(uuid: String) { self.uuid = uuid }
    }

    public struct ModelData: Encodable {
        public let description: String?
        public let appearance: Appearance?
        public init(description: String?, appearance: Appearance?) {
            self.description = description
            self.appearance = appearance
        }
    }

    public init(fullName: String? = nil, gender: String? = nil, geoCityId: Int? = nil, birthday: String? = nil, model: ModelData? = nil, avatar: AvatarUuid? = nil, photo: AvatarUuid? = nil, subrole: String? = nil, isRegistrationFinished: Bool? = nil) {
        self.fullName = fullName
        self.gender = gender
        self.geoCityId = geoCityId
        self.birthday = birthday
        self.model = model
        self.avatar = avatar
        self.photo = photo
        self.subrole = subrole
        self.isRegistrationFinished = isRegistrationFinished
    }
}

public struct UpdateBiographyPageResponse: Decodable {
    public let message: String?
    public let data: UserDetail?
    public let errors: DivoResponseErrors?

    public init(message: String?, data: UserDetail?, errors: DivoResponseErrors?) {
        self.message = message
        self.data = data
        self.errors = errors
    }
}

public struct GenderResponse: Codable {
    public let data: [GenderOption]
}

public struct GenderOption: Codable {
    public let id: String
    public let title: String
}

public struct CurrencyDictionaryResponse: Codable {
    public let data: [CurrencyOption]
}

public struct CurrencyOption: Codable {
    public let id: String
    public let title: String
}

public struct AgencyListRequest: Encodable {
    public let offset: Int
    public let limit: Int
    public let title: String?

    public init(offset: Int, limit: Int, title: String?) {
        self.offset = offset
        self.limit = limit
        self.title = title
    }
}

public struct AgencyListResponse: Decodable {
    public let message: String?
    public let data: AgencyListData
    public let errors: DivoResponseErrors?
}

public struct AgencyListData: Decodable {
    public let items: [AgencyItem]
    public let pagination: Pagination
}

public struct AgencyItem: Decodable {
    public let id: Int
    public let title: String
    public let nickname: String?
    public let agencyAvatarLink: String?
    /// Event types only: localized category label from the new classifier (nil for agencies/legacy types)
    public let category: String?
}

public struct AppearanceDictionaryResponse: Codable {
    public let data: AppearanceDictionaryData
}

public struct AppearanceDictionaryData: Codable {
    public let hairLength: [AppearanceOption]
    public let hairColor:[AppearanceOption]
    public let eyeColor: [AppearanceOption]
    public let skinColor:[AppearanceOption]
}

public struct AppearanceOption: Codable {
    public let id: Int
    public let title: String
}


// MARK: - API Models for Engagement

public struct UserEngagementResponse: Decodable {
    public let data: UserEngagementData?
}

public struct UserEngagementData: Decodable {
    public let liked: EngagementCategoryData?
    public let viewed: EngagementCategoryData?
    public let followed: EngagementCategoryData?
}

public struct EngagementCategoryData: Decodable {
    public let items: [EngagementItem]?
    public let pagination: EngagementPagination?
}

public struct EngagementPagination: Decodable {
    public let meta: PaginationDetails?
    public let total: Int?
    public let offset: Int?
    public let limit: Int?
}

public struct PaginationDetails: Decodable {
    public let limit: Int?
    public let currentOffset: Int?
    public let totalCount: Int?
}

public struct EngagementItem: Decodable {
    public let id: Int?
    public let fullName: String?
    public let role: String?
    public let roleLabel: String?
    public let avatar: UserFile?
}

public struct FileUploadRequest: Codable {
    public let file: Data
}

public struct FileUploadResponse: Decodable {
    public let message: String?
    public let data: FileUploadData?
    public let errors: DivoResponseErrors?
}

public struct FileUploadData: Decodable {
    public let uuid: String?
    public let status: String?
    public let fileName: String?
    public let fullUrl: String?
    public let extensionFile: String?
    public let type: String?
    
    private enum CodingKeys: String, CodingKey {
        case uuid, status, fileName, fullUrl, type
        case extensionFile = "extension"
    }
}

public struct AddGalleryRequest: Codable {
    public let uuid: String
    
    public init(uuid: String) {
        self.uuid = uuid
    }
}

public struct AddGalleryResponse: Decodable {
    public let message: String?
    public let data: UserPhoto?
    public let errors: DivoResponseErrors?
}

// MARK: - Agency

public struct AgencyDetailResponse: Decodable {
    public let data: AgencyDetailData
}

public struct AgencyDetailData: Decodable {
    public let photo: UserFile?
    public let site: String?
    // Ссылки агентства — отдельные поля `agencies` (миграция 2026_06_02_120000), не /user-social-network.
    public let instagramUrl: String?
    public let tiktokUrl: String?
    public let youtubeUrl: String?
    public let telegramUrl: String?
    public let websiteUrl: String?

    /// Сайт: основной `websiteUrl`, `site` — устаревшее поле (договорённость с бэком).
    public var effectiveWebsite: String? {
        if let websiteUrl, !websiteUrl.isEmpty { return websiteUrl }
        if let site, !site.isEmpty { return site }
        return nil
    }

    /// Непустые ссылки агентства в порядке показа: соцсети, затем сайт.
    public var links: [String] {
        return [instagramUrl, tiktokUrl, youtubeUrl, telegramUrl, effectiveWebsite]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

/// Частичное обновление ссылок агентства через `/agency/update`: уходят только изменённые поля
/// (значение — полный URL со схемой, `nil` — очистить). Отсутствующие поля бэк не трогает.
public struct AgencyLinksUpdateRequest: Encodable {
    public enum Field: String, CaseIterable {
        case instagramUrl, tiktokUrl, youtubeUrl, telegramUrl, websiteUrl, site
    }

    public let agencyId: Int?
    public let values: [Field: String?]

    public init(agencyId: Int?, values: [Field: String?]) {
        self.agencyId = agencyId
        self.values = values
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { self.stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encodeIfPresent(agencyId, forKey: Key("agencyId"))
        for field in Field.allCases {
            guard let value = values[field] else { continue }
            if let value {
                try container.encode(value, forKey: Key(field.rawValue))
            } else {
                try container.encodeNil(forKey: Key(field.rawValue))
            }
        }
    }
}

// MARK: - Agency Models List

public struct AgencyModelsResponse: Decodable {
    public let message: String?
    public let data: AgencyModelsData?
}

public struct AgencyModelsData: Decodable {
    public let items: [AgencyModelItem]
    public let pagination: AgencyModelsPagination?
}

public struct AgencyModelItem: Decodable {
    public let id: Int
    public let name: String?
    public let birthday: String?
    public let photo: UserFile?
    public let city: UserCity?
    public let userId: Int?
    public let role: String?
    public let isPremium: Bool?
}

public struct AgencyModelsPagination: Decodable {
    public let meta: AgencyModelsPaginationMeta?
}

public struct AgencyModelsPaginationMeta: Decodable {
    public let limit: Int?
    public let currentOffset: Int?
    public let totalCount: Int?
}

public struct AgencyModelsListRequest: Encodable {
    public let offset: Int
    public let limit: Int
    public init(offset: Int, limit: Int) {
        self.offset = offset
        self.limit = limit
    }
}

public struct UpdateDescriptionAgencyRequest: Encodable {
    public let agencyId: Int?
    public let title: String?
    public let site: String?
    public let description: String?
    public let background: AvatarUuid?
    public let photo: AvatarUuid?
    public let address: UpdateAgencyAddress?

    public struct AvatarUuid: Encodable {
        public let uuid: String
        public init(uuid: String) { self.uuid = uuid }
    }

    public init(agencyId: Int?, title: String? = nil, site: String? = nil, description: String? = nil, background: AvatarUuid? = nil, photo: AvatarUuid? = nil, address: UpdateAgencyAddress? = nil) {
        self.agencyId = agencyId
        self.title = title
        self.site = site
        self.description = description
        self.background = background
        self.photo = photo
        self.address = address
    }

    private enum CodingKeys: String, CodingKey {
        case agencyId, title, site, description, background, photo, address
    }

    // Бэк /agency/update 500-ит, если ключа `site` НЕТ в теле (на сервере absent ≠ null). По методике
    // Eugene site шлётся всегда → пишем его ВСЕГДА, значением или явным null. Остальные поля —
    // encodeIfPresent: их отсутствие бэк трактует как null, а лишний null при replace затёр бы данные.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(agencyId, forKey: .agencyId)
        try container.encodeIfPresent(title, forKey: .title)
        if let site = site {
            try container.encode(site, forKey: .site)
        } else {
            try container.encodeNil(forKey: .site)
        }
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(background, forKey: .background)
        try container.encodeIfPresent(photo, forKey: .photo)
        try container.encodeIfPresent(address, forKey: .address)
    }
}

public struct UpdateAgencyAddress: Encodable {
    public let cityId: Int?
    
    public init(cityId: Int? = nil) {
        self.cityId = cityId
    }
}

public struct UpdateDescriptionAgencyResponse: Decodable {
    public let message: String?
    public let data: String?
    public let errors: DivoResponseErrors?

    public init(message: String?, data: String?, errors: DivoResponseErrors?) {
        self.message = message
        self.data = data
        self.errors = errors
    }
}
