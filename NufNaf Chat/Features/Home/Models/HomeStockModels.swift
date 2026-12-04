// Инвентаризация и приёмка.

import Foundation

struct HomeInventoryCreateRequest: Encodable {
    let inventoryEstablishmentID: Int
    let inventorySupplier: String?
    let saveContact: Bool
    let items: [HomeInventoryItemCreateRequest]

    enum CodingKeys: String, CodingKey {
        case inventoryEstablishmentID = "inventory_establishment_id"
        case inventorySupplier = "inventory_supplier"
        case saveContact = "save_contact"
        case items
    }
}

struct HomeInventory: Codable, Identifiable, Hashable {
    let id: Int
    let inventoryEstablishmentID: Int
    let inventoryEstablishmentName: String?
    let inventorySupplier: String?
    let inventoryStatusID: Int
    let inventoryStatus: String?
    let inventoryStatusColor: String?
    let inventoryCreatedAt: String?
    let inventoryOwnerUserLogin: String?
    let inventoryOwnerFirstName: String?
    let inventoryOwnerSecondName: String?
    let items: [HomeInventoryItem]

    enum CodingKeys: String, CodingKey {
        case id = "inventory_id"
        case inventoryEstablishmentID = "inventory_establishment_id"
        case inventoryEstablishmentName = "inventory_establishment_name"
        case inventorySupplier = "inventory_supplier"
        case inventoryStatusID = "inventory_status_id"
        case inventoryStatus = "inventory_status"
        case inventoryStatusColor = "inventory_status_color"
        case inventoryCreatedAt = "inventory_created_at"
        case inventoryOwnerUserLogin = "inventory_owner_user_login"
        case inventoryOwnerFirstName = "inventory_owner_first_name"
        case inventoryOwnerSecondName = "inventory_owner_second_name"
        case items
    }

    /// ФИО создателя (Фамилия Имя), иначе логин — для строки «Кем создана».
    var inventoryOwnerDisplayName: String? {
        documentOwnerDisplayName(secondName: inventoryOwnerSecondName, firstName: inventoryOwnerFirstName, login: inventoryOwnerUserLogin)
    }
}

/// «Фамилия Имя» создателя документа, иначе логин, иначе nil.
func documentOwnerDisplayName(secondName: String?, firstName: String?, login: String?) -> String? {
    let fullName = [secondName, firstName]
        .compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        .joined(separator: " ")
    if !fullName.isEmpty { return fullName }
    if let login, !login.isEmpty { return login }
    return nil
}

struct HomeInventoryItem: Codable, Identifiable, Hashable {
    let id: Int
    let inventoryItemProductID: Int?
    let inventoryItemName: String
    let inventoryItemArticle: String?
    let inventoryItemQuantity: Int
    let inventoryItemCost: String
    let inventoryItemCurrencyID: Int?

    enum CodingKeys: String, CodingKey {
        case id = "inventory_item_id"
        case inventoryItemProductID = "inventory_item_product_id"
        case inventoryItemName = "inventory_item_name"
        case inventoryItemArticle = "inventory_item_article"
        case inventoryItemQuantity = "inventory_item_quantity"
        case inventoryItemCost = "inventory_item_cost"
        case inventoryItemCurrencyID = "inventory_item_currency_id"
    }
}

/// Отметка об оплате заказа: true — «Оплачено», false — снять отметку.
struct HomeOrderPaymentUpdateRequest: Encodable {
    let orderPaid: Bool

    enum CodingKeys: String, CodingKey {
        case orderPaid = "order_paid"
    }
}

/// Полная правка инвентаризации (PUT /inventories/{id}) — позиции заменяются целиком.
struct HomeInventoryUpdateRequest: Encodable {
    let inventoryEstablishmentID: Int
    let inventorySupplier: String?
    let inventoryStatusID: Int
    let items: [HomeInventoryItemCreateRequest]

    enum CodingKeys: String, CodingKey {
        case inventoryEstablishmentID = "inventory_establishment_id"
        case inventorySupplier = "inventory_supplier"
        case inventoryStatusID = "inventory_status_id"
        case items
    }
}

struct HomeInventoryStatusUpdateRequest: Encodable {
    let inventoryStatusID: Int

    enum CodingKeys: String, CodingKey {
        case inventoryStatusID = "inventory_status_id"
    }
}

struct HomeInventoryItemCreateRequest: Encodable {
    let productID: Int?
    let productArticle: String?
    let productName: String?
    let inventoryItemQuantity: Int
    let inventoryItemCost: String
    let inventoryItemCurrencyID: Int?

    enum CodingKeys: String, CodingKey {
        case productID = "product_id"
        case productArticle = "product_article"
        case productName = "product_name"
        case inventoryItemQuantity = "inventory_item_quantity"
        case inventoryItemCost = "inventory_item_cost"
        case inventoryItemCurrencyID = "inventory_item_currency_id"
    }
}

struct HomeProductRegistrationCreateRequest: Encodable {
    let productRegistrationEstablishmentID: Int
    let productRegistrationSupplier: String
    let saveContact: Bool
    var productRegistrationShippingCost: String? = nil
    var productRegistrationShippingCurrencyID: Int? = nil
    let items: [HomeProductRegistrationItemCreateRequest]

    enum CodingKeys: String, CodingKey {
        case productRegistrationEstablishmentID = "product_registration_establishment_id"
        case productRegistrationSupplier = "product_registration_supplier"
        case saveContact = "save_contact"
        case productRegistrationShippingCost = "product_registration_shipping_cost"
        case productRegistrationShippingCurrencyID = "product_registration_shipping_currency_id"
        case items
    }
}

struct HomeProductRegistration: Codable, Identifiable, Hashable {
    let id: Int
    let productRegistrationEstablishmentID: Int
    let productRegistrationEstablishmentName: String?
    let productRegistrationSupplier: String?
    let productRegistrationStatusID: Int
    let productRegistrationStatus: String?
    let productRegistrationStatusColor: String?
    let productRegistrationCreatedAt: String?
    let productRegistrationShippingCost: String?
    let productRegistrationShippingCurrencyID: Int?
    let productRegistrationOwnerUserLogin: String?
    let productRegistrationOwnerFirstName: String?
    let productRegistrationOwnerSecondName: String?
    let items: [HomeProductRegistrationItem]

    enum CodingKeys: String, CodingKey {
        case id = "product_registration_id"
        case productRegistrationEstablishmentID = "product_registration_establishment_id"
        case productRegistrationEstablishmentName = "product_registration_establishment_name"
        case productRegistrationSupplier = "product_registration_supplier"
        case productRegistrationStatusID = "product_registration_status_id"
        case productRegistrationStatus = "product_registration_status"
        case productRegistrationStatusColor = "product_registration_status_color"
        case productRegistrationCreatedAt = "product_registration_created_at"
        case productRegistrationShippingCost = "product_registration_shipping_cost"
        case productRegistrationShippingCurrencyID = "product_registration_shipping_currency_id"
        case productRegistrationOwnerUserLogin = "product_registration_owner_user_login"
        case productRegistrationOwnerFirstName = "product_registration_owner_first_name"
        case productRegistrationOwnerSecondName = "product_registration_owner_second_name"
        case items
    }

    /// ФИО создателя (Фамилия Имя), иначе логин — для строки «Кем создана».
    var productRegistrationOwnerDisplayName: String? {
        documentOwnerDisplayName(secondName: productRegistrationOwnerSecondName, firstName: productRegistrationOwnerFirstName, login: productRegistrationOwnerUserLogin)
    }
}

struct HomeProductRegistrationItem: Codable, Identifiable, Hashable {
    let id: Int
    let productRegistrationItemProductID: Int?
    let productRegistrationItemName: String
    let productRegistrationItemArticle: String?
    let productRegistrationItemQuantity: Int
    let productRegistrationItemCost: String
    let productRegistrationItemCurrencyID: Int?
    /// Вес одной штуки, кг.
    let productRegistrationItemWeight: String?
    /// Доля доставки на штуку и себестоимость с доставкой — считает сервер по весу.
    /// Себестоимости нет, если доставка в другой валюте, чем позиция.
    let productRegistrationItemShippingPerUnit: String?
    let productRegistrationItemCostPerUnit: String?
    /// Итого по строке с доставкой (цена × кол-во + доля доставки).
    let productRegistrationItemLineTotal: String?

    enum CodingKeys: String, CodingKey {
        case productRegistrationItemWeight = "product_registration_item_weight"
        case productRegistrationItemShippingPerUnit = "product_registration_item_shipping_per_unit"
        case productRegistrationItemCostPerUnit = "product_registration_item_cost_per_unit"
        case productRegistrationItemLineTotal = "product_registration_item_line_total"
        case id = "product_registration_item_id"
        case productRegistrationItemProductID = "product_registration_item_product_id"
        case productRegistrationItemName = "product_registration_item_name"
        case productRegistrationItemArticle = "product_registration_item_article"
        case productRegistrationItemQuantity = "product_registration_item_quantity"
        case productRegistrationItemCost = "product_registration_item_cost"
        case productRegistrationItemCurrencyID = "product_registration_item_currency_id"
    }
}

/// Полная правка приёмки (PUT /product-registrations/{id}) — позиции заменяются целиком.
struct HomeProductRegistrationUpdateRequest: Encodable {
    let productRegistrationEstablishmentID: Int
    let productRegistrationSupplier: String
    let productRegistrationStatusID: Int
    let productRegistrationShippingCost: String?
    let productRegistrationShippingCurrencyID: Int?
    let items: [HomeProductRegistrationItemCreateRequest]

    enum CodingKeys: String, CodingKey {
        case productRegistrationEstablishmentID = "product_registration_establishment_id"
        case productRegistrationSupplier = "product_registration_supplier"
        case productRegistrationStatusID = "product_registration_status_id"
        case productRegistrationShippingCost = "product_registration_shipping_cost"
        case productRegistrationShippingCurrencyID = "product_registration_shipping_currency_id"
        case items
    }

    // Доставку шлём всегда, null в том числе: сервер отличает «очистить» (null) от
    // «не трогать» (ключа нет — так правит веб).
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(productRegistrationEstablishmentID, forKey: .productRegistrationEstablishmentID)
        try container.encode(productRegistrationSupplier, forKey: .productRegistrationSupplier)
        try container.encode(productRegistrationStatusID, forKey: .productRegistrationStatusID)
        try container.encode(productRegistrationShippingCost, forKey: .productRegistrationShippingCost)
        try container.encode(productRegistrationShippingCurrencyID, forKey: .productRegistrationShippingCurrencyID)
        try container.encode(items, forKey: .items)
    }
}

struct HomeProductRegistrationStatusUpdateRequest: Encodable {
    let productRegistrationStatusID: Int

    enum CodingKeys: String, CodingKey {
        case productRegistrationStatusID = "product_registration_status_id"
    }
}

struct HomeProductRegistrationItemCreateRequest: Encodable {
    let productID: Int?
    let productArticle: String?
    let productName: String?
    let productRegistrationItemQuantity: Int
    let productRegistrationItemCost: String
    let productRegistrationItemCurrencyID: Int?
    let productRegistrationItemWeight: String?

    enum CodingKeys: String, CodingKey {
        case productID = "product_id"
        case productArticle = "product_article"
        case productName = "product_name"
        case productRegistrationItemQuantity = "product_registration_item_quantity"
        case productRegistrationItemCost = "product_registration_item_cost"
        case productRegistrationItemCurrencyID = "product_registration_item_currency_id"
        case productRegistrationItemWeight = "product_registration_item_weight"
    }

    // Вес шлём всегда, null в том числе: иначе снять вес правкой было бы нельзя —
    // ключа нет, и сервер оставляет прежний (так правит веб, который про вес не знает).
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(productID, forKey: .productID)
        try container.encodeIfPresent(productArticle, forKey: .productArticle)
        try container.encodeIfPresent(productName, forKey: .productName)
        try container.encode(productRegistrationItemQuantity, forKey: .productRegistrationItemQuantity)
        try container.encode(productRegistrationItemCost, forKey: .productRegistrationItemCost)
        try container.encodeIfPresent(productRegistrationItemCurrencyID, forKey: .productRegistrationItemCurrencyID)
        try container.encode(productRegistrationItemWeight, forKey: .productRegistrationItemWeight)
    }
}
