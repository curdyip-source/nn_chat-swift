// Инвентаризация, приёмка, профиль и создание документа.

import Foundation

extension HomeStore {
    func fetchInventory(accessToken: String?, inventoryID: Int) async throws -> HomeInventory {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.getInventory(accessToken: accessToken, inventoryID: inventoryID)
    }

    /// Инвентаризация из ленты — чтобы экран документа открывался уже с содержимым,
    /// как заказ (см. cachedOrder), а не пустым со спиннером во время анимации.
    func cachedInventory(inventoryID: Int) -> HomeInventory? {
        messages.first(where: { $0.inventory?.id == inventoryID })?.inventory
    }

    func updateInventory(accessToken: String?, inventoryID: Int, request: HomeInventoryUpdateRequest) async throws -> HomeInventory {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let inventory = try await client.updateInventory(accessToken: accessToken, inventoryID: inventoryID, request: request)
        await reloadMessages(accessToken: accessToken)
        return inventory
    }

    func deleteInventory(accessToken: String?, inventoryID: Int) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        try await client.deleteInventory(accessToken: accessToken, inventoryID: inventoryID)
        await reloadMessages(accessToken: accessToken)
    }

    func fetchInventoryHistory(accessToken: String?, inventoryID: Int) async throws -> [HomeOrderHistoryEntry] {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.fetchInventoryHistory(accessToken: accessToken, inventoryID: inventoryID)
    }

    func updateInventoryStatus(accessToken: String?, inventoryID: Int, statusID: Int) async throws -> HomeInventory {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let inventory = try await client.updateInventoryStatus(
            accessToken: accessToken,
            inventoryID: inventoryID,
            request: HomeInventoryStatusUpdateRequest(inventoryStatusID: statusID)
        )
        await reloadMessages(accessToken: accessToken)
        return inventory
    }

    func fetchProductRegistration(accessToken: String?, productRegistrationID: Int) async throws -> HomeProductRegistration {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.getProductRegistration(accessToken: accessToken, productRegistrationID: productRegistrationID)
    }

    /// Приёмка из ленты — для открытия экрана сразу с содержимым (см. cachedInventory).
    func cachedProductRegistration(productRegistrationID: Int) -> HomeProductRegistration? {
        messages.first(where: { $0.productRegistration?.id == productRegistrationID })?.productRegistration
    }

    func updateProductRegistration(accessToken: String?, productRegistrationID: Int, request: HomeProductRegistrationUpdateRequest) async throws -> HomeProductRegistration {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let registration = try await client.updateProductRegistration(accessToken: accessToken, productRegistrationID: productRegistrationID, request: request)
        await reloadMessages(accessToken: accessToken)
        return registration
    }

    func deleteProductRegistration(accessToken: String?, productRegistrationID: Int) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        try await client.deleteProductRegistration(accessToken: accessToken, productRegistrationID: productRegistrationID)
        await reloadMessages(accessToken: accessToken)
    }

    func fetchProductRegistrationHistory(accessToken: String?, productRegistrationID: Int) async throws -> [HomeOrderHistoryEntry] {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.fetchProductRegistrationHistory(accessToken: accessToken, productRegistrationID: productRegistrationID)
    }

    func updateProductRegistrationStatus(accessToken: String?, productRegistrationID: Int, statusID: Int) async throws -> HomeProductRegistration {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let registration = try await client.updateProductRegistrationStatus(
            accessToken: accessToken,
            productRegistrationID: productRegistrationID,
            request: HomeProductRegistrationStatusUpdateRequest(productRegistrationStatusID: statusID)
        )
        await reloadMessages(accessToken: accessToken)
        return registration
    }

    func saveProfile(accessToken: String?, request: HomeProfileUpdateRequest) async throws -> AuthUser {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.updateProfile(accessToken: accessToken, request: request)
    }

    func uploadProfilePhoto(accessToken: String?, jpegData: Data) async throws -> AuthUser {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.uploadProfilePhoto(accessToken: accessToken, jpegData: jpegData)
    }

    func submitComposer(kind: HomeComposerKind, accessToken: String?, currentUser: AuthUser, establishmentID: Int, orderMethodID: Int?, orderSubMethod: String?, orderContactMethod: String?, orderSalesChannel: String? = nil, counterpartyName: String, info: String, saveContact: Bool, contactID: Int? = nil, orderStatusID: Int? = nil, defaultOrderItemStatusID: Int? = nil, cdek: HomeOrderCdekRequest? = nil, shippingCost: String? = nil, shippingCurrencyID: Int? = nil, items: [HomeComposerItemDraft]) async {
        guard let accessToken else { return }
        let normalizedItems = items.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.price.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !normalizedItems.isEmpty else { return }

        let localMessageID = nextLocalMessageID()
        let idempotencyKey = UUID().uuidString

        switch kind {
        case .order:
            let request = HomeOrderCreateRequest(
                orderEstablishmentID: establishmentID,
                orderMethodID: orderMethodID ?? referenceData.orderMethods.first?.id ?? 1,
                orderSubMethod: orderSubMethod,
                orderContactMethod: orderContactMethod,
                orderSalesChannel: orderSalesChannel,
                orderCustomer: counterpartyName,
                orderInfo: info,
                orderStatusID: orderStatusID,
                saveContact: saveContact,
                cdek: cdek,
                items: normalizedItems.map {
                    HomeOrderItemCreateRequest(
                        productID: $0.productID,
                        productArticle: $0.productID == nil ? $0.article : nil,
                        productName: $0.productID == nil ? $0.name : nil,
                        orderItemQuantity: $0.quantity,
                        orderItemPrice: $0.price,
                        orderItemStatusID: $0.statusID ?? defaultOrderItemStatusID,
                        orderItemCurrencyID: $0.currencyID
                    )
                },
                orderContactID: contactID
            )
            let localMessage = makeLocalBusinessDocumentMessage(
                id: localMessageID,
                currentUser: currentUser,
                kind: .order,
                establishmentID: establishmentID,
                counterpartyName: counterpartyName,
                info: info
            )
            let creation: PendingBusinessDocumentCreation = .order(request, idempotencyKey: idempotencyKey)
            pendingBusinessDocumentCreations[localMessageID] = creation
            mergeMessage(localMessage)
            Task { [weak self] in
                await self?.finishBusinessDocumentCreation(accessToken: accessToken, localMessageID: localMessageID, creation: creation)
            }
        case .inventory:
            let request = HomeInventoryCreateRequest(
                inventoryEstablishmentID: establishmentID,
                inventorySupplier: counterpartyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : counterpartyName,
                saveContact: saveContact,
                items: normalizedItems.map {
                    HomeInventoryItemCreateRequest(
                        productID: $0.productID,
                        productArticle: $0.productID == nil ? $0.article : nil,
                        productName: $0.productID == nil ? $0.name : nil,
                        inventoryItemQuantity: $0.quantity,
                        inventoryItemCost: $0.price,
                        inventoryItemCurrencyID: $0.currencyID
                    )
                }
            )
            let localMessage = makeLocalBusinessDocumentMessage(
                id: localMessageID,
                currentUser: currentUser,
                kind: .inventory,
                establishmentID: establishmentID,
                counterpartyName: counterpartyName,
                info: info
            )
            let creation: PendingBusinessDocumentCreation = .inventory(request, idempotencyKey: idempotencyKey)
            pendingBusinessDocumentCreations[localMessageID] = creation
            mergeMessage(localMessage)
            Task { [weak self] in
                await self?.finishBusinessDocumentCreation(accessToken: accessToken, localMessageID: localMessageID, creation: creation)
            }
        case .productRegistration:
            let request = HomeProductRegistrationCreateRequest(
                productRegistrationEstablishmentID: establishmentID,
                productRegistrationSupplier: counterpartyName,
                saveContact: saveContact,
                productRegistrationShippingCost: shippingCost,
                productRegistrationShippingCurrencyID: shippingCurrencyID,
                items: normalizedItems.map {
                    HomeProductRegistrationItemCreateRequest(
                        productID: $0.productID,
                        productArticle: $0.productID == nil ? $0.article : nil,
                        productName: $0.productID == nil ? $0.name : nil,
                        productRegistrationItemQuantity: $0.quantity,
                        productRegistrationItemCost: $0.price,
                        productRegistrationItemCurrencyID: $0.currencyID,
                        productRegistrationItemWeight: HomeComposerItemDraft.apiWeight($0.weight)
                    )
                }
            )
            let localMessage = makeLocalBusinessDocumentMessage(
                id: localMessageID,
                currentUser: currentUser,
                kind: .productRegistration,
                establishmentID: establishmentID,
                counterpartyName: counterpartyName,
                info: info
            )
            let creation: PendingBusinessDocumentCreation = .productRegistration(request, idempotencyKey: idempotencyKey)
            pendingBusinessDocumentCreations[localMessageID] = creation
            mergeMessage(localMessage)
            Task { [weak self] in
                await self?.finishBusinessDocumentCreation(accessToken: accessToken, localMessageID: localMessageID, creation: creation)
            }
        }
    }

    func finishBusinessDocumentCreation(accessToken: String, localMessageID: Int, creation: PendingBusinessDocumentCreation) async {
        do {
            switch creation {
            case let .order(request, idempotencyKey):
                try await client.createOrder(accessToken: accessToken, request: request, idempotencyKey: idempotencyKey)
            case let .inventory(request, idempotencyKey):
                try await client.createInventory(accessToken: accessToken, request: request, idempotencyKey: idempotencyKey)
            case let .productRegistration(request, idempotencyKey):
                try await client.createProductRegistration(accessToken: accessToken, request: request, idempotencyKey: idempotencyKey)
            }
            pendingBusinessDocumentCreations.removeValue(forKey: localMessageID)
            updateLocalMessageState(messageID: localMessageID, deliveryState: .sent)
            scheduleConfirmationReloads(accessToken: accessToken, localMessageID: localMessageID)
        } catch {
            if error.isPermissionDenied {
                // No rights to create this document — don't leave a "failed" card
                // stuck in the chat; drop the optimistic card and show the global
                // permission overlay instead.
                if let message = messages.first(where: { $0.id == localMessageID }) {
                    discardLocalMessage(message)
                }
                AppAlertCenter.shared.showPermissionDenied()
            } else {
                updateLocalMessageState(messageID: localMessageID, deliveryState: .failed)
            }
        }
    }

    func makeLocalBusinessDocumentMessage(
        id: Int,
        currentUser: AuthUser,
        kind: HomeComposerKind,
        establishmentID: Int,
        counterpartyName: String,
        info: String
    ) -> HomeMessage {
        let messageText = [counterpartyName.trimmingCharacters(in: .whitespacesAndNewlines), info.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: " | ")

        return HomeMessage(
            id: id,
            messageType: "document",
            messageText: messageText.isEmpty ? nil : messageText,
            messageOwnerUserID: currentUser.userID,
            messageOwnerUserLogin: currentUser.userLogin,
            messageOwnerFirstName: currentUser.userFirstName,
            messageOwnerSecondName: currentUser.userSecondName,
            messageOwnerProfilePhoto: currentUser.userProfilePhoto,
            messageOrderID: kind == .order ? id : nil,
            messageInventoryID: kind == .inventory ? id : nil,
            messageProductRegistrationID: kind == .productRegistration ? id : nil,
            messageStatus: nil,
            messageStatusColor: nil,
            messageCreatedAt: ISO8601DateFormatter.localMessageTimestamp.string(from: Date()),
            attachments: [],
            order: nil,
            inventory: nil,
            productRegistration: nil,
            deliveryState: .pending
        )
    }
}
