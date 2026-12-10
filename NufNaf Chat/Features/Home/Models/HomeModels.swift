//
//  HomeModels.swift
//  myclearprojectIOS
//
//  Created by GitHub Copilot on 24.03.2026.
//

import Foundation

struct HomeItemEnvelope<Item: Decodable>: Decodable {
    let item: Item
}

/// Системное сообщение из «Админки» — приходит списком неподтверждённых с
/// GET /system-messages/pending, блокирующий оверлей показывает по одному
/// (см. SystemMessageCenter).
struct HomeSystemMessage: Decodable, Identifiable, Equatable {
    let id: Int
    let text: String
    let important: Bool
}

struct HomeSystemMessagesResponse: Decodable {
    let items: [HomeSystemMessage]
}

struct HomeReferenceDataResponse: Codable {
    let establishments: [HomeEstablishment]
    let orderMethods: [HomeOrderMethod]
    let salesChannels: [HomeOrderSalesChannel]
    let statuses: [HomeStatus]
    let currencies: [HomeCurrency]
    // Минимальный допустимый билд iOS (гейт форс-апдейта). 0 = выключен.
    let minSupportedIosBuild: Int

    enum CodingKeys: String, CodingKey {
        case establishments
        case orderMethods = "order_methods"
        case salesChannels = "sales_channels"
        case statuses
        case currencies
        case minSupportedIosBuild = "min_supported_ios_build"
    }

    init(establishments: [HomeEstablishment], orderMethods: [HomeOrderMethod], salesChannels: [HomeOrderSalesChannel] = [], statuses: [HomeStatus], currencies: [HomeCurrency], minSupportedIosBuild: Int = 0) {
        self.establishments = establishments
        self.orderMethods = orderMethods
        self.salesChannels = salesChannels
        self.statuses = statuses
        self.currencies = currencies
        self.minSupportedIosBuild = minSupportedIosBuild
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        establishments = try container.decode([HomeEstablishment].self, forKey: .establishments)
        orderMethods = try container.decode([HomeOrderMethod].self, forKey: .orderMethods)
        // sales_channels может отсутствовать (старый бэкенд/кэш) — не роняем весь справочник.
        salesChannels = try container.decodeIfPresent([HomeOrderSalesChannel].self, forKey: .salesChannels) ?? []
        statuses = try container.decode([HomeStatus].self, forKey: .statuses)
        currencies = try container.decode([HomeCurrency].self, forKey: .currencies)
        minSupportedIosBuild = try container.decodeIfPresent(Int.self, forKey: .minSupportedIosBuild) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(establishments, forKey: .establishments)
        try container.encode(orderMethods, forKey: .orderMethods)
        try container.encode(salesChannels, forKey: .salesChannels)
        try container.encode(statuses, forKey: .statuses)
        try container.encode(currencies, forKey: .currencies)
        try container.encode(minSupportedIosBuild, forKey: .minSupportedIosBuild)
    }
}

struct HomeOrderSalesChannel: Codable, Identifiable, Hashable {
    let id: Int
    let orderSalesChannelName: String

    enum CodingKeys: String, CodingKey {
        case id = "order_sales_channel_id"
        case orderSalesChannelName = "order_sales_channel_name"
    }
}

struct HomeEstablishment: Codable, Identifiable, Hashable {
    let id: Int
    let establishmentName: String

    enum CodingKeys: String, CodingKey {
        case id = "establishment_id"
        case establishmentName = "establishment_name"
    }
}

struct HomeOrderMethod: Codable, Identifiable, Hashable {
    let id: Int
    let orderMethodName: String
    let orderMethodSubMethods: [String]

    enum CodingKeys: String, CodingKey {
        case id = "order_method_id"
        case orderMethodName = "order_method_name"
        case orderMethodSubMethods = "order_method_sub_methods"
    }
}

struct HomeStatus: Codable, Identifiable, Hashable {
    let id: Int
    let statusType: String
    let statusStatus: String
    let statusColor: String?

    enum CodingKeys: String, CodingKey {
        case id = "status_id"
        case statusType = "status_type"
        case statusStatus = "status_status"
        case statusColor = "status_color"
    }
}

struct HomeCurrency: Codable, Identifiable, Hashable {
    let id: Int
    let currencyName: String
    let currencySign: String?

    enum CodingKeys: String, CodingKey {
        case id = "currency_id"
        case currencyName = "currency_name"
        case currencySign = "currency_sign"
    }
}

struct HomeProductResponse: Decodable {
    let items: [HomeProduct]
}

struct HomeContactResponse: Decodable {
    let items: [HomeContact]
}

struct HomeContact: Codable, Identifiable, Hashable {
    let id: Int
    let contactType: String
    let contactName: String
    let contactInfo: String?
    let contactEstablishmentID: Int?
    let contactEstablishmentName: String?
    let contactOrderMethodID: Int?
    let contactOrderMethodName: String?
    let contactOrderSubMethod: String?
    let contactContactMethod: String?
    let contactSalesChannel: String?

    enum CodingKeys: String, CodingKey {
        case id = "contact_id"
        case contactType = "contact_type"
        case contactName = "contact_name"
        case contactInfo = "contact_info"
        case contactEstablishmentID = "contact_establishment_id"
        case contactEstablishmentName = "contact_establishment_name"
        case contactOrderMethodID = "contact_order_method_id"
        case contactOrderMethodName = "contact_order_method_name"
        case contactOrderSubMethod = "contact_order_sub_method"
        case contactContactMethod = "contact_contact_method"
        case contactSalesChannel = "contact_sales_channel"
    }
}

struct HomeProduct: Codable, Identifiable, Hashable {
    let id: Int
    let productArticle: String
    let productName: String
    let productCostUSD: String
    /// Вес 1 шт, кг, из справочника по наименованию; nil — не внесён.
    var productWeight: String? = nil

    enum CodingKeys: String, CodingKey {
        case id = "product_id"
        case productArticle = "product_article"
        case productName = "product_name"
        case productCostUSD = "product_cost_usd"
        case productWeight = "product_weight"
    }
}

/// Пакетное сопоставление наименований с номенклатурой (`POST /products/match`) —
/// им пользуется вставка списка позиций в композере.
/// История заказа (лента аудита): эмодзи по типу события, «Имя + текст», время.
/// Одно событие может дать несколько записей (правка заказа меняет сразу несколько полей),
/// поэтому audit_event_id в ленте не уникален — в списке идентифицируем по позиции.
struct HomeOrderHistoryResponse: Decodable {
    let items: [HomeOrderHistoryEntry]
}

struct HomeOrderHistoryEntry: Decodable, Hashable {
    let auditEventID: Int
    let kind: String
    let text: String
    let actorName: String
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case auditEventID = "audit_event_id"
        case kind
        case text
        case actorName = "actor_name"
        case createdAt = "created_at"
    }
}

struct HomeProductMatchRequest: Encodable {
    let names: [String]
}

struct HomeProductMatchResponse: Decodable {
    let results: [HomeProductMatch]
}

struct HomeProductMatch: Decodable {
    /// Наименование, как его отдали на сопоставление.
    let query: String
    /// Найденный товар каталога. nil — точного совпадения по имени нет.
    let matched: HomeProduct?
}

struct HomeProductCreateRequest: Encodable {
    let productArticle: String
    let productName: String
    let productCostUSD: String

    enum CodingKeys: String, CodingKey {
        case productArticle = "product_article"
        case productName = "product_name"
        case productCostUSD = "product_cost_usd"
    }
}

struct HomeMessageResponse: Decodable {
    let items: [HomeMessage]
}

enum HomeMessageDeliveryState: Hashable {
    case sent
    case pending
    case failed
}

struct HomeMessage: Codable, Identifiable, Hashable {
    let id: Int
    let messageType: String
    let messageText: String?
    let messageOwnerUserID: Int
    let messageOwnerUserLogin: String?
    let messageOwnerFirstName: String?
    let messageOwnerSecondName: String?
    let messageOwnerProfilePhoto: String?
    let messageOrderID: Int?
    let messageInventoryID: Int?
    let messageProductRegistrationID: Int?
    let messageStatus: String?
    let messageStatusColor: String?
    let messageCreatedAt: String?
    let attachments: [HomeMessageAttachment]
    let order: HomeOrder?
    let inventory: HomeInventory?
    let productRegistration: HomeProductRegistration?
    var deliveryState: HomeMessageDeliveryState = .sent

    enum CodingKeys: String, CodingKey {
        case id = "message_id"
        case messageType = "message_type"
        case messageText = "message_text"
        case messageOwnerUserID = "message_owner_user_id"
        case messageOwnerUserLogin = "message_owner_user_login"
        case messageOwnerFirstName = "message_owner_first_name"
        case messageOwnerSecondName = "message_owner_second_name"
        case messageOwnerProfilePhoto = "message_owner_profile_photo"
        case messageOrderID = "message_order_id"
        case messageInventoryID = "message_inventory_id"
        case messageProductRegistrationID = "message_product_registration_id"
        case messageStatus = "message_status"
        case messageStatusColor = "message_status_color"
        case messageCreatedAt = "message_created_at"
        case attachments
        case order
        case inventory
        case productRegistration = "product_registration"
    }

    var documentKind: String? {
        if messageOrderID != nil { return "order" }
        if messageInventoryID != nil { return "inventory" }
        if messageProductRegistrationID != nil { return "product_registration" }
        return nil
    }

    var documentID: Int? {
        messageOrderID ?? messageInventoryID ?? messageProductRegistrationID
    }

    /// Stable, unique reference title for a document message (order/inventory/registration).
    /// Used as the reply snippet so tapping a reply quote resolves to the exact document
    /// instead of matching on non-unique text and falling back to the latest one.
    var documentReferenceTitle: String? {
        guard let kind = documentKind, let id = documentID else { return nil }
        switch kind {
        case "order": return "Заказ №\(id)"
        case "inventory": return "Инвентаризация №\(id)"
        case "product_registration": return "Приемка №\(id)"
        default: return nil
        }
    }

    var displayName: String {
        let fullName = [messageOwnerSecondName, messageOwnerFirstName]
            .compactMap { value in
                guard let value, !value.isEmpty else { return nil }
                return value
            }
            .joined(separator: " ")
        if !fullName.isEmpty { return fullName }
        return messageOwnerUserLogin ?? "Пользователь"
    }

    var parsedCreatedAt: Date? {
        HomeMessageDateParser.parse(messageCreatedAt)
    }

    var canRetryDelivery: Bool {
        deliveryState == .failed && (documentKind != nil || messageType == "message" || !attachments.isEmpty)
    }

    var isLocalOnly: Bool {
        id < 0
    }
}

extension HomeMessage {
    static func makeLocalTextMessage(id: Int, text: String, user: AuthUser, deliveryState: HomeMessageDeliveryState) -> HomeMessage {
        HomeMessage(
            id: id,
            messageType: "message",
            messageText: text,
            messageOwnerUserID: user.userID,
            messageOwnerUserLogin: user.userLogin,
            messageOwnerFirstName: user.userFirstName,
            messageOwnerSecondName: user.userSecondName,
            messageOwnerProfilePhoto: user.userProfilePhoto,
            messageOrderID: nil,
            messageInventoryID: nil,
            messageProductRegistrationID: nil,
            messageStatus: nil,
            messageStatusColor: nil,
            messageCreatedAt: ISO8601DateFormatter.localMessageTimestamp.string(from: Date()),
            attachments: [],
            order: nil,
            inventory: nil,
            productRegistration: nil,
            deliveryState: deliveryState
        )
    }

    static func makeLocalAttachmentMessage(id: Int, attachment: HomeMessageAttachment, user: AuthUser, deliveryState: HomeMessageDeliveryState) -> HomeMessage {
        HomeMessage(
            id: id,
            messageType: "file",
            messageText: nil,
            messageOwnerUserID: user.userID,
            messageOwnerUserLogin: user.userLogin,
            messageOwnerFirstName: user.userFirstName,
            messageOwnerSecondName: user.userSecondName,
            messageOwnerProfilePhoto: user.userProfilePhoto,
            messageOrderID: nil,
            messageInventoryID: nil,
            messageProductRegistrationID: nil,
            messageStatus: nil,
            messageStatusColor: nil,
            messageCreatedAt: ISO8601DateFormatter.localMessageTimestamp.string(from: Date()),
            attachments: [attachment],
            order: nil,
            inventory: nil,
            productRegistration: nil,
            deliveryState: deliveryState
        )
    }
}

extension ISO8601DateFormatter {
    static let localMessageTimestamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}

struct HomeMessageAttachment: Codable, Hashable, Identifiable {
    let attachmentID: Int
    let attachmentKind: String
    let attachmentOriginalFilename: String
    let attachmentMimeType: String
    let attachmentStorageKey: String
    let attachmentSizeBytes: Int?
    let attachmentCreatedAt: String?
    var attachmentLocalFilePath: String? = nil

    enum CodingKeys: String, CodingKey {
        case attachmentID = "attachment_id"
        case attachmentKind = "attachment_kind"
        case attachmentOriginalFilename = "attachment_original_filename"
        case attachmentMimeType = "attachment_mime_type"
        case attachmentStorageKey = "attachment_storage_key"
        case attachmentSizeBytes = "attachment_size_bytes"
        case attachmentCreatedAt = "attachment_created_at"
    }

    var isPhoto: Bool {
        attachmentKind == "photo"
    }

    var id: Int { attachmentID }

    var localFileURL: URL? {
        guard let attachmentLocalFilePath, !attachmentLocalFilePath.isEmpty else { return nil }
        return URL(fileURLWithPath: attachmentLocalFilePath)
    }

    var mediaURL: URL? {
        localFileURL ?? AppConfig.messageAttachmentURL(for: attachmentID)
    }
}

extension HomeMessageAttachment {
    static func makeLocal(id: Int, kind: String, filename: String, mimeType: String, sizeBytes: Int, localFileURL: URL) -> HomeMessageAttachment {
        HomeMessageAttachment(
            attachmentID: id,
            attachmentKind: kind,
            attachmentOriginalFilename: filename,
            attachmentMimeType: mimeType,
            attachmentStorageKey: "local-\(UUID().uuidString)",
            attachmentSizeBytes: sizeBytes,
            attachmentCreatedAt: ISO8601DateFormatter.localMessageTimestamp.string(from: Date()),
            attachmentLocalFilePath: localFileURL.path
        )
    }
}

struct HomeUploadedMessageAttachment: Decodable, Hashable {
    let attachmentKind: String
    let attachmentOriginalFilename: String
    let attachmentMimeType: String
    let attachmentStorageKey: String
    let attachmentSizeBytes: Int

    enum CodingKeys: String, CodingKey {
        case attachmentKind = "attachment_kind"
        case attachmentOriginalFilename = "attachment_original_filename"
        case attachmentMimeType = "attachment_mime_type"
        case attachmentStorageKey = "attachment_storage_key"
        case attachmentSizeBytes = "attachment_size_bytes"
    }
}

struct HomeMessageAttachmentCreateRequest: Encodable, Hashable {
    let attachmentKind: String
    let attachmentOriginalFilename: String
    let attachmentMimeType: String
    let attachmentStorageKey: String
    let attachmentSizeBytes: Int

    enum CodingKeys: String, CodingKey {
        case attachmentKind = "attachment_kind"
        case attachmentOriginalFilename = "attachment_original_filename"
        case attachmentMimeType = "attachment_mime_type"
        case attachmentStorageKey = "attachment_storage_key"
        case attachmentSizeBytes = "attachment_size_bytes"
    }
}

struct HomeProfileUpdateRequest: Encodable {
    var userFirstName: String?
    var userSecondName: String?
    var userProfilePhoto: String?
    var userAge: Int?
    var userAddress: String?
    var userPushPreferences: [String: Bool]?
    var userScreenPreferences: [String: Bool]?

    enum CodingKeys: String, CodingKey {
        case userFirstName = "user_first_name"
        case userSecondName = "user_second_name"
        case userProfilePhoto = "user_profile_photo"
        case userAge = "user_age"
        case userAddress = "user_address"
        case userPushPreferences = "user_push_preferences"
        case userScreenPreferences = "user_screen_preferences"
    }
}

enum HomeChatFilterKind: String, CaseIterable, Codable, Hashable, Identifiable {
    case message
    case order
    case inventory
    case productRegistration

    var id: String { rawValue }

    var title: String {
        switch self {
        case .message:
            return "Сообщения"
        case .order:
            return "Заказы"
        case .inventory:
            return "Инвентаризации"
        case .productRegistration:
            return "Приемки"
        }
    }
}

/// Экраны приложения в порядке листания слева направо: Прайс → Чат → СРМ → Задачи.
/// Стартовый экран при запуске — Чат (см. HomeChatFilterState.default).
enum HomeDisplayMode: String, CaseIterable, Codable, Hashable, Identifiable {
    case price
    case chat
    case crm
    case todo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chat:
            return "Чат"
        case .crm:
            return "CRM"
        case .price:
            return "Прайс"
        case .todo:
            return "Задачи"
        }
    }

    /// Подпись в настройках. Экран прайса для пользователя называется «Поиск».
    var settingsTitle: String {
        switch self {
        case .price:
            return "Поиск"
        case .chat:
            return "Чат"
        case .crm:
            return "СРМ"
        case .todo:
            return "Задачи"
        }
    }
}

struct HomeChatFilterState: Codable, Equatable {
    var displayMode: HomeDisplayMode
    var year: Int
    var months: Set<Int>
    var kinds: Set<HomeChatFilterKind>
    var hideCompleted: Bool
    var hideCancelled: Bool
    var orderMethodIDs: Set<Int>
    var establishmentIDs: Set<Int>
    var statusIDs: Set<Int>

    static func `default`(currentYear: Int = Calendar.current.component(.year, from: Date())) -> HomeChatFilterState {
        HomeChatFilterState(
            displayMode: .chat,
            year: currentYear,
            months: [],
            kinds: [],
            hideCompleted: true,
            hideCancelled: true,
            orderMethodIDs: [],
            establishmentIDs: [],
            statusIDs: []
        )
    }

    func resettingCriteria() -> HomeChatFilterState {
        HomeChatFilterState(
            displayMode: displayMode,
            year: Calendar.current.component(.year, from: Date()),
            months: [],
            kinds: [],
            hideCompleted: true,
            hideCancelled: true,
            orderMethodIDs: [],
            establishmentIDs: [],
            statusIDs: []
        )
    }

    /// true, если задан хоть один критерий отбора, отличающийся от дефолта (год !=
    /// текущего, выбраны месяцы/виды/методы/точки/статусы, либо «скрыть выполненные/
    /// отмененные» переключены из состояния по умолчанию). Переключение режима
    /// чат/CRM критерием НЕ считается — оно сохраняется в resettingCriteria().
    var hasActiveCriteria: Bool {
        self != resettingCriteria()
    }

    enum CodingKeys: String, CodingKey {
        case displayMode
        case year
        case months
        case kinds
        case hideCompleted
        case hideCancelled
        case orderMethodIDs
        case establishmentIDs
        case statusIDs
    }

    init(
        displayMode: HomeDisplayMode,
        year: Int,
        months: Set<Int>,
        kinds: Set<HomeChatFilterKind>,
        hideCompleted: Bool,
        hideCancelled: Bool,
        orderMethodIDs: Set<Int>,
        establishmentIDs: Set<Int>,
        statusIDs: Set<Int>
    ) {
        self.displayMode = displayMode
        self.year = year
        self.months = months
        self.kinds = kinds
        self.hideCompleted = hideCompleted
        self.hideCancelled = hideCancelled
        self.orderMethodIDs = orderMethodIDs
        self.establishmentIDs = establishmentIDs
        self.statusIDs = statusIDs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displayMode = try container.decodeIfPresent(HomeDisplayMode.self, forKey: .displayMode) ?? .chat
        year = try container.decode(Int.self, forKey: .year)
        months = try container.decodeIfPresent(Set<Int>.self, forKey: .months) ?? []
        kinds = try container.decodeIfPresent(Set<HomeChatFilterKind>.self, forKey: .kinds) ?? []
        hideCompleted = try container.decodeIfPresent(Bool.self, forKey: .hideCompleted) ?? true
        hideCancelled = try container.decodeIfPresent(Bool.self, forKey: .hideCancelled) ?? true
        orderMethodIDs = try container.decodeIfPresent(Set<Int>.self, forKey: .orderMethodIDs) ?? []
        establishmentIDs = try container.decodeIfPresent(Set<Int>.self, forKey: .establishmentIDs) ?? []
        statusIDs = try container.decodeIfPresent(Set<Int>.self, forKey: .statusIDs) ?? []
    }
}

struct HomeReplyFragment: Equatable {
    let author: String
    let message: String
    let body: String?
}

enum HomeComposerKind: String, Identifiable {
    case order
    case inventory
    case productRegistration

    var id: String { rawValue }

    var title: String {
        switch self {
        case .order:
            return "Новый заказ"
        case .inventory:
            return "Новая инвентаризация"
        case .productRegistration:
            return "Новая приемка"
        }
    }
}

struct HomeComposerItemDraft: Identifiable, Hashable {
    let id: UUID
    var productID: Int?
    var article: String
    var name: String
    var quantity: Int
    var price: String
    var statusID: Int?
    var currencyID: Int?
    /// Поставщик и маршрут позиции. В редактировании заказа копируются с позиции
    /// и меняются вместе со статусом («Заказ поставщику» / «Перемещение»).
    var supplier: String?
    var sourceEstablishmentID: Int?
    var destinationEstablishmentID: Int?
    /// Вес одной штуки, кг — только для приёмки (доставка делится по весу).
    var weight: String = ""
    /// ID уже существующей позиции заказа, из которой сделан этот черновик — только
    /// для черновиков, заведённых через init(item:) при редактировании заказа. nil у
    /// заново добавленных товаров (даже если название/артикул совпадают с уже
    /// имеющейся позицией — это разные строки, не одна и та же).
    ///
    /// Раньше resolveEditingOrderItem искала совпадение по названию/артикулу — если
    /// в заказ повторно добавляли товар, который там уже был в другом статусе
    /// (например «Собрано»), новая позиция ошибочно получала статус старой вместо
    /// дефолтного «Не обработан» (баг на заказе №1372).
    var sourceOrderItemID: Int?

    init(id: UUID = UUID(), productID: Int? = nil, article: String = "", name: String = "", quantity: Int = 1, price: String = "0.00", statusID: Int? = nil, currencyID: Int? = nil) {
        self.id = id
        self.productID = productID
        self.article = article
        self.name = name
        self.quantity = quantity
        self.price = price
        self.statusID = statusID
        self.currencyID = currencyID
        self.sourceOrderItemID = nil
    }

    init(item: HomeInventoryItem) {
        self.init(productID: item.inventoryItemProductID, article: item.inventoryItemArticle ?? "", name: item.inventoryItemName, quantity: item.inventoryItemQuantity, price: item.inventoryItemCost, currencyID: item.inventoryItemCurrencyID)
    }

    init(item: HomeProductRegistrationItem) {
        self.init(productID: item.productRegistrationItemProductID, article: item.productRegistrationItemArticle ?? "", name: item.productRegistrationItemName, quantity: item.productRegistrationItemQuantity, price: item.productRegistrationItemCost, currencyID: item.productRegistrationItemCurrencyID)
        self.weight = Self.plainDecimal(item.productRegistrationItemWeight)
    }

    /// Вес из поля в формате API (до 3 знаков); пусто, ноль или мусор — nil.
    static func apiWeight(_ raw: String) -> String? {
        let normalized = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Decimal(string: normalized), value > 0 else { return nil }
        var rounded = Decimal()
        var source = value
        NSDecimalRound(&rounded, &source, 3, .plain)
        return rounded > 0 ? NSDecimalNumber(decimal: rounded).stringValue : nil
    }

    /// «1.000» → «1», «0.500» → «0.5» — для поля ввода без лишних нулей.
    static func plainDecimal(_ raw: String?) -> String {
        guard let raw, let value = Decimal(string: raw) else { return "" }
        return NSDecimalNumber(decimal: value).stringValue
    }

    init(item: HomeOrderItem) {
        self.id = UUID()
        self.productID = item.orderItemProductID
        self.article = item.orderItemArticle ?? ""
        self.name = item.orderItemName
        self.quantity = item.orderItemQuantity
        self.price = item.orderItemPrice
        self.statusID = item.orderItemStatusID
        self.currencyID = item.orderItemCurrencyID
        self.supplier = item.orderItemSupplier
        self.sourceEstablishmentID = item.orderItemSourceEstablishmentID
        self.destinationEstablishmentID = item.orderItemDestinationEstablishmentID
        self.sourceOrderItemID = item.id
    }
}

struct HomeMessageCreateRequest: Encodable {
    let messageType: String
    let messageText: String?
    let attachments: [HomeMessageAttachmentCreateRequest]
    var mentionedUserIDs: [Int] = []

    enum CodingKeys: String, CodingKey {
        case messageType = "message_type"
        case messageText = "message_text"
        case attachments
        case mentionedUserIDs = "mentioned_user_ids"
    }
}

struct ChatParticipant: Codable, Identifiable, Hashable {
    let id: Int
    let userLogin: String
    let userFirstName: String
    let userSecondName: String
    let userProfilePhoto: String?

    enum CodingKeys: String, CodingKey {
        case id = "user_id"
        case userLogin = "user_login"
        case userFirstName = "user_first_name"
        case userSecondName = "user_second_name"
        case userProfilePhoto = "user_profile_photo"
    }

    var displayName: String {
        let fullName = [userSecondName, userFirstName]
            .compactMap { $0.isEmpty ? nil : $0 }
            .joined(separator: " ")
        return fullName.isEmpty ? userLogin : fullName
    }
}

struct ChatParticipantsResponse: Decodable {
    let items: [ChatParticipant]
}

struct HomeMessageUpdateRequest: Encodable {
    let messageText: String

    enum CodingKeys: String, CodingKey {
        case messageText = "message_text"
    }
}

struct HomeOrderCdekRequest: Encodable {
    let recipientName: String?
    let recipientPhone: String?
    let cityCode: Int?
    let cityName: String?
    let deliveryMode: String?
    let pvzCode: String?
    let pvzAddress: String?
    let deliveryAddress: String?
    enum CodingKeys: String, CodingKey {
        case recipientName = "recipient_name"
        case recipientPhone = "recipient_phone"
        case cityCode = "city_code"
        case cityName = "city_name"
        case deliveryMode = "delivery_mode"
        case pvzCode = "pvz_code"
        case pvzAddress = "pvz_address"
        case deliveryAddress = "delivery_address"
    }
}

struct HomeOrderCreateRequest: Encodable {
    let orderEstablishmentID: Int
    let orderMethodID: Int?
    let orderSubMethod: String?
    let orderContactMethod: String?
    let orderSalesChannel: String?
    let orderCustomer: String
    let orderInfo: String
    let orderStatusID: Int?
    let saveContact: Bool
    let cdek: HomeOrderCdekRequest?
    let items: [HomeOrderItemCreateRequest]
    /// Покупатель, выбранный из поиска контактов. По имени заказ не привязывается.
    var orderContactID: Int? = nil

    enum CodingKeys: String, CodingKey {
        case orderEstablishmentID = "order_establishment_id"
        case orderMethodID = "order_method_id"
        case orderSubMethod = "order_sub_method"
        case orderContactMethod = "order_contact_method"
        case orderSalesChannel = "order_sales_channel"
        case orderCustomer = "order_customer"
        case orderInfo = "order_info"
        case orderStatusID = "order_status_id"
        case orderContactID = "order_contact_id"
        case saveContact = "save_contact"
        case cdek
        case items
    }
}

extension HomeMessage {
    var filterKind: HomeChatFilterKind {
        switch documentKind {
        case "order":
            return .order
        case "inventory":
            return .inventory
        case "product_registration":
            return .productRegistration
        default:
            return .message
        }
    }

    var filterEstablishmentID: Int? {
        if let order {
            return order.orderEstablishmentID
        }
        if let inventory {
            return inventory.inventoryEstablishmentID
        }
        if let productRegistration {
            return productRegistration.productRegistrationEstablishmentID
        }
        return nil
    }

    var filterOrderMethodID: Int? {
        order?.orderMethodID
    }

    var filterStatusID: Int? {
        if let order {
            return order.orderStatusID
        }
        if let inventory {
            return inventory.inventoryStatusID
        }
        if let productRegistration {
            return productRegistration.productRegistrationStatusID
        }
        return nil
    }

    var filterStatusText: String? {
        if let order {
            return order.orderStatus
        }
        if let inventory {
            return inventory.inventoryStatus
        }
        if let productRegistration {
            return productRegistration.productRegistrationStatus
        }
        return messageStatus
    }

    var replyFragment: HomeReplyFragment? {
        guard let text = messageText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }

        let parts = text.components(separatedBy: "\n")
        guard let firstLine = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines), firstLine.hasPrefix("| ") else {
            return nil
        }

        let author = String(firstLine.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard parts.count > 1 else {
            return HomeReplyFragment(author: author, message: "", body: nil)
        }

        let secondLine = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let replyMessage: String
        if secondLine.hasPrefix("> ") {
            replyMessage = String(secondLine.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if secondLine.hasPrefix("| ") {
            replyMessage = String(secondLine.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            return nil
        }

        let bodyLines = Array(parts.dropFirst(2))
        let bodyText = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return HomeReplyFragment(author: author, message: replyMessage, body: bodyText.isEmpty ? nil : bodyText)
    }

    var visibleMessageText: String {
        if let replyFragment {
            return replyFragment.body ?? ""
        }
        return messageText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var replyReferenceText: String {
        let sourceText: String
        if let replyFragment {
            sourceText = replyFragment.body ?? replyFragment.message
        } else if let documentReferenceTitle {
            sourceText = documentReferenceTitle
        } else if let attachment = attachments.first {
            if attachment.isPhoto {
                sourceText = attachments.count > 1 ? "Фото (\(attachments.count))" : "Фото"
            } else {
                sourceText = attachment.attachmentOriginalFilename
            }
        } else {
            sourceText = messageText ?? ""
        }

        let collapsedText = sourceText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsedText.isEmpty ? "Сообщение" : collapsedText
    }
}

enum HomeMessageDateParser {
    // Parsing a timestamp tries up to four formatters and is expensive; the same strings are
    // parsed thousands of times per body pass (filtering, sorting, row rendering) over the full
    // cached history. Memoize: each unique timestamp is parsed once, then served O(1). The lock
    // also serializes the non-thread-safe formatters. Timestamps are immutable, so never stale.
    private static let cacheLock = NSLock()
    private static var cache: [String: Date] = [:]

    static func parse(_ timestamp: String?) -> Date? {
        guard let timestamp, !timestamp.isEmpty else { return nil }
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let cached = cache[timestamp] { return cached }

        let parsed = timestampFormatterWithFractionalZone.date(from: timestamp)
            ?? timestampFormatterZone.date(from: timestamp)
            ?? timestampFormatterWithMicroseconds.date(from: timestamp)
            ?? timestampFormatterWithoutMicroseconds.date(from: timestamp)

        if let parsed {
            if cache.count > 20_000 { cache.removeAll(keepingCapacity: true) }
            cache[timestamp] = parsed
        }
        return parsed
    }

    private static let timestampFormatterWithFractionalZone: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let timestampFormatterZone: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let timestampFormatterWithMicroseconds: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS"
        return formatter
    }()

    private static let timestampFormatterWithoutMicroseconds: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter
    }()
}
