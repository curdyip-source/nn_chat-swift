// Заказ, доставка СДЭК и комментарии к заказу.

import Foundation

struct HomeOrder: Codable, Identifiable, Hashable {
    let id: Int
    let orderEstablishmentID: Int
    let orderEstablishmentName: String?
    // Способ заказа может быть не выбран: заказы с сайта приходят без него.
    let orderMethodID: Int?
    let orderMethodName: String?
    let orderSubMethod: String?
    let orderContactMethod: String?
    let orderSalesChannel: String?
    let orderCustomer: String
    /// Покупатель по ключу (карточка «Контрагенты»); nil — заказ ни к кому не привязан.
    let orderContactID: Int?
    let orderInfo: String
    let orderStatusID: Int
    let orderStatus: String?
    let orderStatusColor: String?
    let orderCreatedAt: String?
    /// Момент перехода в «Выполнен» или «Отменен». Пока заказ в работе — nil,
    /// и счётчик дней считается до сегодня. Между этими статусами дата не сдвигается.
    let orderClosedAt: String?
    let orderOwnerUserLogin: String?
    let orderOwnerFirstName: String?
    let orderOwnerSecondName: String?
    // Оплата: отметка с надписи «Не оплачено!» в карточке заказа. Поля опциональные —
    // в кэше сообщений могут лежать карточки, снятые до появления оплаты.
    let orderPaid: Bool?
    let orderPaidAt: String?
    let orderPaidByUserLogin: String?
    let orderPaidByFirstName: String?
    let orderPaidBySecondName: String?
    let items: [HomeOrderItem]
    let comments: [HomeOrderComment]
    /// Задачи заказа — приезжают прямо в карточке (как комментарии): из них рисуется
    /// блок «Задачи» в просмотре заказа и бабл с количеством в списках СРМ.
    var todos: [TodoItem] = []
    let cdek: HomeOrderCdek?

    enum CodingKeys: String, CodingKey {
        case id = "order_id"
        case orderEstablishmentID = "order_establishment_id"
        case orderEstablishmentName = "order_establishment_name"
        case orderMethodID = "order_method_id"
        case orderMethodName = "order_method_name"
        case orderSubMethod = "order_sub_method"
        case orderContactMethod = "order_contact_method"
        case orderSalesChannel = "order_sales_channel"
        case orderCustomer = "order_customer"
        case orderContactID = "order_contact_id"
        case orderInfo = "order_info"
        case orderStatusID = "order_status_id"
        case orderStatus = "order_status"
        case orderStatusColor = "order_status_color"
        case orderCreatedAt = "order_created_at"
        case orderClosedAt = "order_closed_at"
        case orderOwnerUserLogin = "order_owner_user_login"
        case orderOwnerFirstName = "order_owner_first_name"
        case orderOwnerSecondName = "order_owner_second_name"
        case orderPaid = "order_paid"
        case orderPaidAt = "order_paid_at"
        case orderPaidByUserLogin = "order_paid_by_user_login"
        case orderPaidByFirstName = "order_paid_by_first_name"
        case orderPaidBySecondName = "order_paid_by_second_name"
        case items
        case comments
        case todos
        case cdek
    }

    /// Заказ отмечен оплаченным.
    var isPaid: Bool { orderPaid ?? false }

    /// Незакрытые задачи заказа — по ним бабл в СРМ красится цветом, а не серым.
    var openTodoCount: Int { todos.filter { !$0.completed && !$0.archived }.count }

    /// Тексты закреплённых сообщений чата заказа — в порядке отправки, для карточки
    /// заказа в списках СРМ. Без автора и вложений: в карточке нужен только текст.
    var pinnedCommentTexts: [String] {
        comments
            .filter(\.isPinned)
            .sorted { $0.id < $1.id }
            .map(\.visibleText)
            .filter { !$0.isEmpty }
    }

    /// Кто отметил оплату: ФИО (Фамилия Имя), иначе логин.
    var orderPaidByDisplayName: String? {
        let fullName = [orderPaidBySecondName, orderPaidByFirstName]
            .compactMap { value -> String? in
                guard let value, !value.isEmpty else { return nil }
                return value
            }
            .joined(separator: " ")
        if !fullName.isEmpty { return fullName }
        if let login = orderPaidByUserLogin, !login.isEmpty { return login }
        return nil
    }

    /// Календарные дни с даты создания. В «Выполнен» и «Отменен» отсчёт
    /// останавливается на order_closed_at и дальше не растёт.
    var ageInDays: Int? {
        guard let created = HomeMessageDateParser.parse(orderCreatedAt) else { return nil }
        let end: Date
        if orderStatus == "Выполнен" || orderStatus == "Отменен" {
            end = HomeMessageDateParser.parse(orderClosedAt) ?? Date()
        } else {
            end = Date()
        }
        let calendar = Calendar.current
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: created),
            to: calendar.startOfDay(for: end)
        ).day ?? 0
        return max(0, days)
    }

    /// «(10 д)» — короткая подпись счётчика дней.
    var ageDayLabel: String? {
        ageInDays.map { "(\($0) д)" }
    }

    /// ФИО создателя заказа (Фамилия Имя), иначе логин. Для строки «Кем создана».
    var orderOwnerDisplayName: String? {
        let fullName = [orderOwnerSecondName, orderOwnerFirstName]
            .compactMap { value -> String? in
                guard let value, !value.isEmpty else { return nil }
                return value
            }
            .joined(separator: " ")
        if !fullName.isEmpty { return fullName }
        if let login = orderOwnerUserLogin, !login.isEmpty { return login }
        return nil
    }
}

// MARK: - СДЭК (доставка)

/// Блок cdek у заказа (и ответ статуса накладной). Отдаётся бэкендом в serialize_order.
struct HomeOrderCdek: Codable, Hashable {
    let hasWaybill: Bool
    let uuid: String?
    let trackNumber: String?
    let status: String?
    let statusUpdatedAt: String?
    let recipientName: String?
    let recipientPhone: String?
    let cityCode: Int?
    let cityName: String?
    let deliveryMode: String?
    let pvzCode: String?
    let pvzAddress: String?
    let deliveryAddress: String?

    enum CodingKeys: String, CodingKey {
        case hasWaybill = "has_waybill"
        case uuid
        case trackNumber = "track_number"
        case status
        case statusUpdatedAt = "status_updated_at"
        case recipientName = "recipient_name"
        case recipientPhone = "recipient_phone"
        case cityCode = "city_code"
        case cityName = "city_name"
        case deliveryMode = "delivery_mode"
        case pvzCode = "pvz_code"
        case pvzAddress = "pvz_address"
        case deliveryAddress = "delivery_address"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hasWaybill = (try? c.decode(Bool.self, forKey: .hasWaybill)) ?? false
        uuid = try? c.decode(String.self, forKey: .uuid)
        trackNumber = try? c.decode(String.self, forKey: .trackNumber)
        status = try? c.decode(String.self, forKey: .status)
        statusUpdatedAt = try? c.decode(String.self, forKey: .statusUpdatedAt)
        recipientName = try? c.decode(String.self, forKey: .recipientName)
        recipientPhone = try? c.decode(String.self, forKey: .recipientPhone)
        cityCode = try? c.decode(Int.self, forKey: .cityCode)
        cityName = try? c.decode(String.self, forKey: .cityName)
        deliveryMode = try? c.decode(String.self, forKey: .deliveryMode)
        pvzCode = try? c.decode(String.self, forKey: .pvzCode)
        pvzAddress = try? c.decode(String.self, forKey: .pvzAddress)
        deliveryAddress = try? c.decode(String.self, forKey: .deliveryAddress)
    }
}

struct CdekCity: Codable, Hashable, Identifiable {
    let code: Int
    let fullName: String?
    let cityUuid: String?
    var id: Int { code }
    enum CodingKeys: String, CodingKey {
        case code
        case fullName = "full_name"
        case cityUuid = "city_uuid"
    }
}

struct CdekPvz: Codable, Hashable, Identifiable {
    let code: String
    let name: String?
    let address: String?
    let workTime: String?
    let type: String?
    var id: String { code }
    enum CodingKeys: String, CodingKey {
        case code, name, address, type
        case workTime = "work_time"
    }
}

struct CdekTariff: Codable, Hashable, Identifiable {
    let tariffCode: Int
    let tariffName: String?
    let deliverySum: Double?
    let periodMin: Int?
    let periodMax: Int?
    var id: Int { tariffCode }
    enum CodingKeys: String, CodingKey {
        case tariffCode = "tariff_code"
        case tariffName = "tariff_name"
        case deliverySum = "delivery_sum"
        case periodMin = "period_min"
        case periodMax = "period_max"
    }
}

struct CdekPrefill: Codable, Hashable {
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

struct CdekPackageRequest: Encodable {
    var weight: Int = 200
    var length: Int = 20
    var width: Int = 15
    var height: Int = 10
}

struct CdekWaybillCreateRequest: Encodable {
    let tariffCode: Int
    let recipientName: String
    let recipientPhone: String
    let fromCityCode: Int?
    let fromCityName: String?
    let shipmentPoint: String?
    let shipmentPointAddress: String?
    let cityCode: Int
    let cityName: String?
    let deliveryMode: String        // pvz | door
    let pvzCode: String?
    let pvzAddress: String?
    let deliveryAddress: String?
    let package: CdekPackageRequest
    let comment: String?
    let declaredValue: Double
    let insurance: Bool
    let sms: Bool
    let codAmount: Double
    let deliveryPaidByRecipient: Bool
    let deliveryCost: Double

    enum CodingKeys: String, CodingKey {
        case tariffCode = "tariff_code"
        case recipientName = "recipient_name"
        case recipientPhone = "recipient_phone"
        case fromCityCode = "from_city_code"
        case fromCityName = "from_city_name"
        case shipmentPoint = "shipment_point"
        case shipmentPointAddress = "shipment_point_address"
        case cityCode = "city_code"
        case cityName = "city_name"
        case deliveryMode = "delivery_mode"
        case pvzCode = "pvz_code"
        case pvzAddress = "pvz_address"
        case deliveryAddress = "delivery_address"
        case package
        case comment
        case declaredValue = "declared_value"
        case insurance
        case sms
        case codAmount = "cod_amount"
        case deliveryPaidByRecipient = "delivery_paid_by_recipient"
        case deliveryCost = "delivery_cost"
    }
}

struct CdekCitiesResponse: Decodable { let items: [CdekCity] }
struct CdekPvzResponse: Decodable { let items: [CdekPvz] }
struct CdekTariffsResponse: Decodable { let items: [CdekTariff] }

/// Дефолт отправителя (последний использованный ПВЗ сдачи + город) — /cdek/defaults.
struct CdekOriginDefault: Decodable {
    let fromCityCode: Int?
    let fromCityName: String?
    let shipmentPoint: String?
    let shipmentPointAddress: String?

    enum CodingKeys: String, CodingKey {
        case fromCityCode = "from_city_code"
        case fromCityName = "from_city_name"
        case shipmentPoint = "shipment_point"
        case shipmentPointAddress = "shipment_point_address"
    }
}

struct HomeOrderComment: Codable, Identifiable, Hashable {
    let id: Int
    let orderID: Int
    let text: String?
    let ownerUserID: Int
    let ownerUserLogin: String?
    let ownerFirstName: String?
    let ownerSecondName: String?
    let ownerProfilePhoto: String?
    let createdAt: String?
    let attachments: [HomeOrderCommentAttachment]
    // Опционально — как order_paid у заказа: закешированные payload'ы старых версий поля
    // не содержат, а обязательный Bool сломал бы им декодирование.
    var pinned: Bool? = nil
    var deliveryState: HomeMessageDeliveryState = .sent

    enum CodingKeys: String, CodingKey {
        case id = "order_comment_id"
        case orderID = "order_comment_order_id"
        case text = "order_comment_text"
        case ownerUserID = "order_comment_owner_user_id"
        case ownerUserLogin = "order_comment_owner_user_login"
        case ownerFirstName = "order_comment_owner_first_name"
        case ownerSecondName = "order_comment_owner_second_name"
        case ownerProfilePhoto = "order_comment_owner_profile_photo"
        case createdAt = "order_comment_created_at"
        case pinned = "order_comment_is_pinned"
        case attachments
    }

    /// Закреплённое сообщение: его текст выводится в карточке заказа в списках СРМ.
    var isPinned: Bool { pinned ?? false }

    var displayName: String {
        let fullName = [ownerSecondName, ownerFirstName]
            .compactMap { value in
                guard let value, !value.isEmpty else { return nil }
                return value
            }
            .joined(separator: " ")
        if !fullName.isEmpty { return fullName }
        return ownerUserLogin ?? "Пользователь"
    }

    var parsedCreatedAt: Date? {
        HomeMessageDateParser.parse(createdAt)
    }

    /// Reply в чате заказа — как в основном чате — кодируется префиксом в тексте:
    /// «| Автор\n> цитата\nтело». Бэкенд про reply не знает, это чисто клиентская
    /// конвенция (см. HomeMessage.replyFragment).
    var replyFragment: HomeReplyFragment? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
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

    /// Видимый текст сообщения без reply-префикса (тело). Для обычных сообщений — весь текст.
    var visibleText: String {
        if let replyFragment {
            return replyFragment.body ?? ""
        }
        return (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Короткая цитата для reply-превью / нового ответа на этот комментарий.
    var replyReferenceText: String {
        let sourceText: String
        if let replyFragment {
            sourceText = replyFragment.body ?? replyFragment.message
        } else if let attachment = attachments.first {
            if attachment.isPhoto {
                sourceText = attachments.count > 1 ? "Фото (\(attachments.count))" : "Фото"
            } else {
                sourceText = attachment.attachmentOriginalFilename
            }
        } else {
            sourceText = text ?? ""
        }

        let collapsedText = sourceText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsedText.isEmpty ? "Сообщение" : collapsedText
    }

    /// Есть ли что копировать (текст, без учёта reply-префикса).
    var hasCopyableText: Bool {
        !visibleText.isEmpty
    }

    var isLocalOnly: Bool {
        id < 0
    }

    var canRetryDelivery: Bool {
        deliveryState == .failed
    }
}

struct HomeOrderCommentCreateRequest: Encodable {
    let orderCommentText: String?
    let attachments: [HomeMessageAttachmentCreateRequest]
    var mentionedUserIDs: [Int] = []

    enum CodingKeys: String, CodingKey {
        case orderCommentText = "order_comment_text"
        case attachments
        case mentionedUserIDs = "mentioned_user_ids"
    }
}

struct HomeOrderCommentUpdateRequest: Encodable {
    let orderCommentText: String
    var mentionedUserIDs: [Int] = []

    enum CodingKeys: String, CodingKey {
        case orderCommentText = "order_comment_text"
        case mentionedUserIDs = "mentioned_user_ids"
    }
}

struct HomeOrderCommentPinRequest: Encodable {
    let orderCommentIsPinned: Bool

    enum CodingKeys: String, CodingKey {
        case orderCommentIsPinned = "order_comment_is_pinned"
    }
}

extension HomeOrderComment {
    static func makeLocalTextComment(id: Int, orderID: Int, text: String, user: AuthUser, deliveryState: HomeMessageDeliveryState) -> HomeOrderComment {
        HomeOrderComment(
            id: id,
            orderID: orderID,
            text: text,
            ownerUserID: user.userID,
            ownerUserLogin: user.userLogin,
            ownerFirstName: user.userFirstName,
            ownerSecondName: user.userSecondName,
            ownerProfilePhoto: user.userProfilePhoto,
            createdAt: ISO8601DateFormatter.localMessageTimestamp.string(from: Date()),
            attachments: [],
            deliveryState: deliveryState
        )
    }

    static func makeLocalAttachmentComment(id: Int, orderID: Int, attachment: HomeOrderCommentAttachment, user: AuthUser, deliveryState: HomeMessageDeliveryState) -> HomeOrderComment {
        HomeOrderComment(
            id: id,
            orderID: orderID,
            text: nil,
            ownerUserID: user.userID,
            ownerUserLogin: user.userLogin,
            ownerFirstName: user.userFirstName,
            ownerSecondName: user.userSecondName,
            ownerProfilePhoto: user.userProfilePhoto,
            createdAt: ISO8601DateFormatter.localMessageTimestamp.string(from: Date()),
            attachments: [attachment],
            deliveryState: deliveryState
        )
    }
}

struct HomeOrderCommentAttachment: Codable, Hashable, Identifiable {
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

    var id: Int { attachmentID }

    var isPhoto: Bool {
        attachmentKind == "photo"
    }

    var localFileURL: URL? {
        guard let attachmentLocalFilePath, !attachmentLocalFilePath.isEmpty else { return nil }
        return URL(fileURLWithPath: attachmentLocalFilePath)
    }

    var mediaURL: URL? {
        localFileURL ?? AppConfig.orderCommentAttachmentURL(for: attachmentID)
    }
}

extension HomeOrderCommentAttachment {
    static func makeLocal(id: Int, kind: String, filename: String, mimeType: String, sizeBytes: Int, localFileURL: URL) -> HomeOrderCommentAttachment {
        HomeOrderCommentAttachment(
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

struct HomeOrderItem: Codable, Identifiable, Hashable {
    let id: Int
    let orderItemProductID: Int?
    let orderItemName: String
    let orderItemArticle: String?
    let orderItemQuantity: Int
    let orderItemPrice: String
    let orderItemStatusID: Int?
    let orderItemStatus: String?
    let orderItemStatusColor: String?
    let orderItemSupplier: String?
    let orderItemNote: String?
    let orderItemSourceEstablishmentID: Int?
    let orderItemSourceEstablishmentName: String?
    let orderItemDestinationEstablishmentID: Int?
    let orderItemDestinationEstablishmentName: String?
    let orderItemCurrencyID: Int?
    let orderItemCheckpointStarted: Bool
    let orderItemCheckpointCompleted: Bool

    enum CodingKeys: String, CodingKey {
        case id = "order_item_id"
        case orderItemProductID = "order_item_product_id"
        case orderItemName = "order_item_name"
        case orderItemArticle = "order_item_article"
        case orderItemQuantity = "order_item_quantity"
        case orderItemPrice = "order_item_price"
        case orderItemStatusID = "order_item_status_id"
        case orderItemStatus = "order_item_status"
        case orderItemStatusColor = "order_item_status_color"
        case orderItemSupplier = "order_item_supplier"
        case orderItemNote = "order_item_note"
        case orderItemSourceEstablishmentID = "order_item_source_establishment_id"
        case orderItemSourceEstablishmentName = "order_item_source_establishment_name"
        case orderItemDestinationEstablishmentID = "order_item_destination_establishment_id"
        case orderItemDestinationEstablishmentName = "order_item_destination_establishment_name"
        case orderItemCurrencyID = "order_item_currency_id"
        case orderItemCheckpointStarted = "order_item_checkpoint_started"
        case orderItemCheckpointCompleted = "order_item_checkpoint_completed"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        orderItemProductID = try container.decodeIfPresent(Int.self, forKey: .orderItemProductID)
        orderItemName = try container.decode(String.self, forKey: .orderItemName)
        orderItemArticle = try container.decodeIfPresent(String.self, forKey: .orderItemArticle)
        orderItemQuantity = try container.decode(Int.self, forKey: .orderItemQuantity)
        orderItemPrice = try container.decode(String.self, forKey: .orderItemPrice)
        orderItemStatusID = try container.decodeIfPresent(Int.self, forKey: .orderItemStatusID)
        orderItemStatus = try container.decodeIfPresent(String.self, forKey: .orderItemStatus)
        orderItemStatusColor = try container.decodeIfPresent(String.self, forKey: .orderItemStatusColor)
        orderItemSupplier = try container.decodeIfPresent(String.self, forKey: .orderItemSupplier)
        orderItemNote = try container.decodeIfPresent(String.self, forKey: .orderItemNote)
        orderItemSourceEstablishmentID = try container.decodeIfPresent(Int.self, forKey: .orderItemSourceEstablishmentID)
        orderItemSourceEstablishmentName = try container.decodeIfPresent(String.self, forKey: .orderItemSourceEstablishmentName)
        orderItemDestinationEstablishmentID = try container.decodeIfPresent(Int.self, forKey: .orderItemDestinationEstablishmentID)
        orderItemDestinationEstablishmentName = try container.decodeIfPresent(String.self, forKey: .orderItemDestinationEstablishmentName)
        orderItemCurrencyID = try container.decodeIfPresent(Int.self, forKey: .orderItemCurrencyID)
        orderItemCheckpointStarted = try container.decodeIfPresent(Bool.self, forKey: .orderItemCheckpointStarted) ?? false
        orderItemCheckpointCompleted = try container.decodeIfPresent(Bool.self, forKey: .orderItemCheckpointCompleted) ?? false
    }
}

struct HomeOrderItemCreateRequest: Encodable {
    let productID: Int?
    let productArticle: String?
    let productName: String?
    let orderItemQuantity: Int
    let orderItemPrice: String
    let orderItemStatusID: Int?
    let orderItemSupplier: String?
    let orderItemNote: String?
    let orderItemSourceEstablishmentID: Int?
    let orderItemDestinationEstablishmentID: Int?
    let orderItemCurrencyID: Int?
    let orderItemCheckpointStarted: Bool
    let orderItemCheckpointCompleted: Bool

    init(
        productID: Int?,
        productArticle: String?,
        productName: String?,
        orderItemQuantity: Int,
        orderItemPrice: String,
        orderItemStatusID: Int?,
        orderItemSupplier: String? = nil,
        orderItemNote: String? = nil,
        orderItemSourceEstablishmentID: Int? = nil,
        orderItemDestinationEstablishmentID: Int? = nil,
        orderItemCurrencyID: Int?,
        orderItemCheckpointStarted: Bool = false,
        orderItemCheckpointCompleted: Bool = false
    ) {
        self.productID = productID
        self.productArticle = productArticle
        self.productName = productName
        self.orderItemQuantity = orderItemQuantity
        self.orderItemPrice = orderItemPrice
        self.orderItemStatusID = orderItemStatusID
        self.orderItemSupplier = orderItemSupplier
        self.orderItemNote = orderItemNote
        self.orderItemSourceEstablishmentID = orderItemSourceEstablishmentID
        self.orderItemDestinationEstablishmentID = orderItemDestinationEstablishmentID
        self.orderItemCurrencyID = orderItemCurrencyID
        self.orderItemCheckpointStarted = orderItemCheckpointStarted
        self.orderItemCheckpointCompleted = orderItemCheckpointCompleted
    }

    enum CodingKeys: String, CodingKey {
        case productID = "product_id"
        case productArticle = "product_article"
        case productName = "product_name"
        case orderItemQuantity = "order_item_quantity"
        case orderItemPrice = "order_item_price"
        case orderItemStatusID = "order_item_status_id"
        case orderItemSupplier = "order_item_supplier"
        case orderItemNote = "order_item_note"
        case orderItemSourceEstablishmentID = "order_item_source_establishment_id"
        case orderItemDestinationEstablishmentID = "order_item_destination_establishment_id"
        case orderItemCurrencyID = "order_item_currency_id"
        case orderItemCheckpointStarted = "order_item_checkpoint_started"
        case orderItemCheckpointCompleted = "order_item_checkpoint_completed"
    }
}

/// Привязка заказа к покупателю в PUT: `.keep` — поле не отправляется, бэкенд
/// оставляет текущую привязку (точечные правки статусов/позиций); `.set` —
/// отправляется как есть, `nil` снимает привязку (форма заказа).
enum HomeOrderContactLink: Equatable {
    case keep
    case set(Int?)
}

struct HomeOrderUpdateRequest: Encodable {
    let orderEstablishmentID: Int
    let orderMethodID: Int?
    let orderSubMethod: String?
    let orderContactMethod: String?
    let orderSalesChannel: String?
    let orderCustomer: String
    let orderInfo: String
    let orderStatusID: Int
    let items: [HomeOrderItemCreateRequest]
    var orderContact: HomeOrderContactLink = .keep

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
        case items
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(orderEstablishmentID, forKey: .orderEstablishmentID)
        try c.encodeIfPresent(orderMethodID, forKey: .orderMethodID)
        try c.encodeIfPresent(orderSubMethod, forKey: .orderSubMethod)
        try c.encodeIfPresent(orderContactMethod, forKey: .orderContactMethod)
        try c.encodeIfPresent(orderSalesChannel, forKey: .orderSalesChannel)
        try c.encode(orderCustomer, forKey: .orderCustomer)
        try c.encode(orderInfo, forKey: .orderInfo)
        try c.encode(orderStatusID, forKey: .orderStatusID)
        if case .set(let contactID) = orderContact {
            try c.encode(contactID, forKey: .orderContactID)
        }
        try c.encode(items, forKey: .items)
    }
}

struct HomeOrderSplitResponse: Decodable {
    let order: HomeOrder
    let newOrder: HomeOrder

    enum CodingKeys: String, CodingKey {
        case order
        case newOrder = "new_order"
    }
}
