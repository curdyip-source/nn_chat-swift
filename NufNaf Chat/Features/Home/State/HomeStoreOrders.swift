// Заказы: поиск, статусы, оплата и сборка.

import Foundation

extension HomeStore {
    func searchProducts(accessToken: String?, query: String) async -> [HomeProduct] {
        guard let accessToken, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        do {
            return try await client.searchProducts(accessToken: accessToken, query: query)
        } catch {
            return []
        }
    }

    func searchContacts(accessToken: String?, contactType: String, query: String) async -> [HomeContact] {
        guard let accessToken else {
            return []
        }
        do {
            return try await client.searchContacts(accessToken: accessToken, contactType: contactType, query: query)
        } catch {
            return []
        }
    }

    // MARK: - СДЭК

    func searchCdekCities(accessToken: String?, query: String) async -> [CdekCity] {
        guard let accessToken, query.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 else { return [] }
        do { return try await client.suggestCdekCities(accessToken: accessToken, query: query) } catch { return [] }
    }

    func fetchCdekDeliveryPoints(accessToken: String?, cityCode: Int, query: String?) async -> [CdekPvz] {
        guard let accessToken else { return [] }
        do { return try await client.fetchCdekDeliveryPoints(accessToken: accessToken, cityCode: cityCode, query: query) } catch { return [] }
    }

    func fetchCdekTariffs(accessToken: String?, toCode: Int, weight: Int, fromCode: Int? = nil) async -> [CdekTariff] {
        guard let accessToken else { return [] }
        do { return try await client.fetchCdekTariffs(accessToken: accessToken, toCode: toCode, weight: weight, fromCode: fromCode) } catch { return [] }
    }

    func createCdekWaybill(accessToken: String?, orderID: Int, request: CdekWaybillCreateRequest) async throws -> HomeOrderCdek {
        guard let accessToken else { throw AuthServiceError.transport("Сессия не найдена") }
        return try await client.createCdekWaybill(accessToken: accessToken, orderID: orderID, request: request)
    }

    func cdekWaybillStatus(accessToken: String?, orderID: Int) async throws -> HomeOrderCdek {
        guard let accessToken else { throw AuthServiceError.transport("Сессия не найдена") }
        return try await client.cdekWaybillStatus(accessToken: accessToken, orderID: orderID)
    }

    /// СДЭК-данные покупателя из его прошлых заказов — только по ключу контакта.
    func cdekPrefill(accessToken: String?, contactID: Int) async -> CdekPrefill? {
        guard let accessToken else { return nil }
        do { return try await client.cdekPrefill(accessToken: accessToken, contactID: contactID) } catch { return nil }
    }

    func deleteCdekWaybill(accessToken: String?, orderID: Int) async throws -> HomeOrderCdek {
        guard let accessToken else { throw AuthServiceError.transport("Сессия не найдена") }
        return try await client.deleteCdekWaybill(accessToken: accessToken, orderID: orderID)
    }

    func cdekDefaults(accessToken: String?) async -> CdekOriginDefault? {
        guard let accessToken else { return nil }
        do { return try await client.cdekDefaults(accessToken: accessToken) } catch { return nil }
    }

    func fetchOrderHistory(accessToken: String?, orderID: Int) async throws -> [HomeOrderHistoryEntry] {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.fetchOrderHistory(accessToken: accessToken, orderID: orderID)
    }

    func matchProductsByName(accessToken: String?, names: [String]) async throws -> [HomeProductMatch] {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.matchProductsByName(accessToken: accessToken, names: names)
    }

    func createProduct(accessToken: String?, article: String, name: String, costUSD: String) async throws -> HomeProduct {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.createProduct(
            accessToken: accessToken,
            request: HomeProductCreateRequest(
                productArticle: article,
                productName: name,
                productCostUSD: costUSD
            )
        )
    }

    func fetchOrder(accessToken: String?, orderID: Int) async throws -> HomeOrder {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.getOrder(accessToken: accessToken, orderID: orderID)
    }

    /// The order already embedded in the chat feed cache, if any — used to render a detail view
    /// instantly while the fresh copy loads, so content animates in with the open transition
    /// instead of popping in after the network fetch.
    func cachedOrder(orderID: Int) -> HomeOrder? {
        messages.first(where: { $0.order?.id == orderID })?.order
    }

    func updateOrder(accessToken: String?, orderID: Int, request: HomeOrderUpdateRequest) async throws -> HomeOrder {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let order = try await client.updateOrder(accessToken: accessToken, orderID: orderID, request: request)
        await reloadMessages(accessToken: accessToken)
        return order
    }

    func deleteOrder(accessToken: String?, orderID: Int) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        try await client.deleteOrder(accessToken: accessToken, orderID: orderID)
        await reloadMessages(accessToken: accessToken)
    }

    func addOrderComment(accessToken: String?, orderID: Int, text: String, mentionedUserIDs: [Int] = []) async throws -> HomeOrderComment {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let comment = try await client.addOrderComment(accessToken: accessToken, orderID: orderID, text: text, mentionedUserIDs: mentionedUserIDs, idempotencyKey: UUID().uuidString)
        reloadMessagesInBackground(accessToken: accessToken)
        return comment
    }

    func addOrderComment(accessToken: String?, orderID: Int, text: String?, attachments: [HomeMessageAttachmentCreateRequest], mentionedUserIDs: [Int] = []) async throws -> HomeOrderComment {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let comment = try await client.addOrderComment(accessToken: accessToken, orderID: orderID, text: text, attachments: attachments, mentionedUserIDs: mentionedUserIDs, idempotencyKey: UUID().uuidString)
        reloadMessagesInBackground(accessToken: accessToken)
        return comment
    }

    func updateOrderComment(accessToken: String?, orderID: Int, commentID: Int, text: String, mentionedUserIDs: [Int] = []) async throws -> HomeOrderComment {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let updated = try await client.updateOrderComment(accessToken: accessToken, orderID: orderID, commentID: commentID, text: text, mentionedUserIDs: mentionedUserIDs)
        reloadMessagesInBackground(accessToken: accessToken)
        return updated
    }

    func setOrderCommentPinned(accessToken: String?, orderID: Int, commentID: Int, pinned: Bool) async throws -> HomeOrderComment {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let updated = try await client.setOrderCommentPinned(accessToken: accessToken, orderID: orderID, commentID: commentID, pinned: pinned)
        // Закреплённое сообщение видно в карточке заказа в списках СРМ — обновляем ленту,
        // как после правки комментария.
        reloadMessagesInBackground(accessToken: accessToken)
        return updated
    }

    func deleteOrderComment(accessToken: String?, orderID: Int, commentID: Int) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        try await client.deleteOrderComment(accessToken: accessToken, orderID: orderID, commentID: commentID)
        // Карточка заказа перечитается по SSE-дельте (notify_order_changed на бэке),
        // но подстрахуемся фоновой пересинхронизацией — как в deleteMessage.
        reloadMessagesInBackground(accessToken: accessToken)
    }

    // MARK: - Задачи заказа
    // Тудулист живёт своим стором, но карточка заказа умеет вести свои задачи сама:
    // после каждой операции заказ перечитывается, а лента обновляется в фоне.

    /// Создать задачу заказа целиком из формы: название, заметка, сроки и
    /// ответственные уходят одним запросом.
    func createOrderTodo(accessToken: String?, orderID: Int, draft: TodoItem) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let request = TodoCreateRequest(
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            listID: draft.listID,
            orderID: orderID,
            assigneeUserIDs: draft.assignees.map(\.id),
            note: draft.note,
            doAt: draft.doAt,
            deadlineAt: draft.deadlineAt
        )
        _ = try await client.createTodo(accessToken: accessToken, request: request)
        todoRevision &+= 1
        reloadMessagesInBackground(accessToken: accessToken)
    }

    func setTodoCompleted(accessToken: String?, todoID: Int, completed: Bool) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        _ = try await client.setTodoCompleted(accessToken: accessToken, todoID: todoID, completed: completed)
        todoRevision &+= 1
        reloadMessagesInBackground(accessToken: accessToken)
    }

    func archiveTodo(accessToken: String?, todoID: Int) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        _ = try await client.setTodoArchived(accessToken: accessToken, todoID: todoID, archived: true)
        todoRevision &+= 1
        reloadMessagesInBackground(accessToken: accessToken)
    }

    func saveTodo(accessToken: String?, item: TodoItem) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let request = TodoUpdateRequest(
            title: item.title.trimmingCharacters(in: .whitespacesAndNewlines),
            listID: item.listID,
            orderID: item.orderID,
            assigneeUserIDs: item.assignees.map(\.id),
            note: item.note,
            doAt: item.doAt,
            deadlineAt: item.deadlineAt,
            someday: item.someday,
            tags: item.tags,
            subtasks: item.subtasks.map { TodoSubtaskRequest(title: $0.title, done: $0.done) }
        )
        _ = try await client.updateTodo(accessToken: accessToken, todoID: item.id, request: request)
        todoRevision &+= 1
        reloadMessagesInBackground(accessToken: accessToken)
    }

    func deleteTodo(accessToken: String?, todoID: Int) async throws {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        try await client.deleteTodo(accessToken: accessToken, todoID: todoID)
        todoRevision &+= 1
        reloadMessagesInBackground(accessToken: accessToken)
    }

    func uploadOrderCommentAttachment(accessToken: String?, data: Data, filename: String, mimeType: String, attachmentKind: String) async throws -> HomeUploadedMessageAttachment {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        return try await client.uploadMessageAttachment(
            accessToken: accessToken,
            data: data,
            filename: filename,
            mimeType: mimeType,
            attachmentKind: attachmentKind
        )
    }

    func persistOrderCommentAttachmentToTemporaryURL(data: Data, filename: String) throws -> URL {
        try persistAttachmentToTemporaryURL(data: data, filename: filename)
    }

    func downloadOrderCommentAttachmentToTemporaryURL(_ attachment: HomeOrderCommentAttachment) async throws -> URL {
        guard let url = attachment.mediaURL else {
            throw AuthServiceError.invalidResponse
        }

        let downloaded = try await client.downloadAttachment(from: url)
        let directoryURL = FileManager.default.temporaryDirectory.appendingPathComponent("order-comment-attachments", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let sanitizedFilename = attachment.attachmentOriginalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetURL = directoryURL.appendingPathComponent(sanitizedFilename.isEmpty ? "attachment" : sanitizedFilename)
        if FileManager.default.fileExists(atPath: targetURL.path) {
            try FileManager.default.removeItem(at: targetURL)
        }
        try downloaded.data.write(to: targetURL, options: .atomic)
        return targetURL
    }

    func unreadOrderCommentCount(for order: HomeOrder, currentUserID: Int) -> Int {
        let lastReadID = lastReadOrderCommentID(orderID: order.id, userID: currentUserID)
        return order.comments.reduce(into: 0) { result, comment in
            guard comment.ownerUserID != currentUserID else { return }
            guard comment.id > lastReadID else { return }
            result += 1
        }
    }

    func markOrderCommentsRead(orderID: Int, comments: [HomeOrderComment], userID: Int) {
        let latestID = comments.map(\ .id).max() ?? 0
        let key = orderCommentsReadKey(orderID: orderID, userID: userID)
        if latestID > defaults.integer(forKey: key) {
            defaults.set(latestID, forKey: key)
            orderCommentReadRevision += 1
        }
    }

    func lastReadOrderCommentID(orderID: Int, userID: Int) -> Int {
        defaults.integer(forKey: orderCommentsReadKey(orderID: orderID, userID: userID))
    }

    func orderCommentsReadKey(orderID: Int, userID: Int) -> String {
        "home.order-comments.last-read.\(userID).\(orderID)"
    }

    func updateOrderStatus(accessToken: String?, order: HomeOrder, statusID: Int, cancelAllItems: Bool = false) async throws -> HomeOrder {
        // При отмене заказа с cancelAllItems=true всем товарам проставляем статус «Отменен».
        let cancelledItemStatusID = cancelAllItems ? cancelledOrderItemStatusID() : nil
        return try await updateOrder(
            accessToken: accessToken,
            orderID: order.id,
            request: HomeOrderUpdateRequest(
                orderEstablishmentID: order.orderEstablishmentID,
                orderMethodID: order.orderMethodID,
                orderSubMethod: order.orderSubMethod,
                orderContactMethod: order.orderContactMethod,
                orderSalesChannel: order.orderSalesChannel,
                orderCustomer: order.orderCustomer,
                orderInfo: order.orderInfo,
                orderStatusID: statusID,
                items: order.items.map {
                    HomeOrderItemCreateRequest(
                        productID: $0.orderItemProductID,
                        productArticle: $0.orderItemArticle,
                        productName: $0.orderItemName,
                        orderItemQuantity: $0.orderItemQuantity,
                        orderItemPrice: $0.orderItemPrice,
                        orderItemStatusID: cancelledItemStatusID ?? $0.orderItemStatusID,
                        orderItemNote: $0.orderItemNote,
                        orderItemSourceEstablishmentID: $0.orderItemSourceEstablishmentID,
                        orderItemDestinationEstablishmentID: $0.orderItemDestinationEstablishmentID,
                        orderItemCurrencyID: $0.orderItemCurrencyID,
                        orderItemCheckpointStarted: $0.orderItemCheckpointStarted,
                        orderItemCheckpointCompleted: $0.orderItemCheckpointCompleted
                    )
                }
            )
        )
    }

    /// Отметить заказ оплаченным (или снять отметку) — кнопка у «Итого» в карточке.
    func updateOrderPayment(accessToken: String?, order: HomeOrder, paid: Bool) async throws -> HomeOrder {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let updated = try await client.updateOrderPayment(accessToken: accessToken, orderID: order.id, paid: paid)
        // Карточка перечитается по SSE-дельте (notify_order_changed на бэке);
        // пересинхронизация — чтобы список обновился сразу, как при смене статуса.
        await reloadMessages(accessToken: accessToken)
        return updated
    }

    /// id статуса товара «Отменен» (order_products), если есть в справочнике.
    func cancelledOrderItemStatusID() -> Int? {
        referenceData.statuses.first { $0.statusType == "order_products" && $0.statusStatus == "Отменен" }?.id
    }

    /// Имя статуса ЗАКАЗА по id (orders).
    func orderStatusName(_ statusID: Int?) -> String? {
        guard let statusID else { return nil }
        return referenceData.statuses.first { $0.statusType == "orders" && $0.id == statusID }?.statusStatus
    }

    /// true, если в заказе есть хотя бы один товар не в статусе «Отменен» (значит есть что
    /// отменять — показываем диалог при переводе заказа в «Отменен»).
    func orderHasNonCancelledItems(_ order: HomeOrder) -> Bool {
        order.items.contains { orderItemStatusName($0.orderItemStatusID) != "Отменен" }
    }

    // MARK: - Сборка/отгрузка: отменённые позиции и перевод заказа в «На сборку»

    /// Статусы товара, считающиеся отменёнными: не участвуют в сборке и не влияют на
    /// статус заказа (не показываются в отгрузке, но остаются в карточке заказа).
    static let cancelledItemStatusNames: Set<String> = ["Отменен", "Не будет"]
    /// Статусы позиции, которая реально уходит в отгрузку сейчас: «В наличии» — надо
    /// собрать, «Собрано» — склад уже собрал, «Упаковано» — сборщик уже упаковал.
    static let collectableItemStatusNames: Set<String> = ["В наличии", "Собрано", "Упаковано"]
    /// Статусы товара, при которых заказ можно перевести в «На сборку».
    static let assemblyReadyItemStatusNames: Set<String> = ["В наличии", "Собрано", "Упаковано", "Отменен", "Не будет"]

    func orderItemStatusName(_ statusID: Int?) -> String? {
        guard let statusID else { return nil }
        return referenceData.statuses.first { $0.statusType == "order_products" && $0.id == statusID }?.statusStatus
    }

    func isCancelledOrderItem(_ item: HomeOrderItem) -> Bool {
        guard let name = orderItemStatusName(item.orderItemStatusID) else { return false }
        return Self.cancelledItemStatusNames.contains(name)
    }

    /// true, если все товары готовы к сборке («В наличии»/«Собрано» либо отменены)
    /// И есть хотя бы один собираемый («В наличии»/«Собрано», иначе собирать нечего) —
    /// тогда заказ можно перевести в «На сборку».
    func canMoveOrderToAssembly(_ order: HomeOrder) -> Bool {
        guard !order.items.isEmpty else { return false }
        let allResolved = order.items.allSatisfy { item in
            guard let name = orderItemStatusName(item.orderItemStatusID) else { return false }
            return Self.assemblyReadyItemStatusNames.contains(name)
        }
        return allResolved && orderHasCollectableItems(order)
    }

    /// Перевод заказа в «На сборку»: гейт (все товары в наличии/отменены) + конверсия
    /// «Не будет» → «Отменен», атомарно со сменой статуса заказа. Кидает при непройденном
    /// гейте или отсутствии статуса «Отменен».
    func moveOrderToAssembly(accessToken: String?, order: HomeOrder, assemblyStatusID: Int) async throws -> HomeOrder {
        let allResolved = !order.items.isEmpty && order.items.allSatisfy { item in
            guard let name = orderItemStatusName(item.orderItemStatusID) else { return false }
            return Self.assemblyReadyItemStatusNames.contains(name)
        }
        guard allResolved else {
            throw AuthServiceError.transport("В «На сборку» можно перевести, только когда все товары «В наличии»/«Собрано» (или отменены: «Не будет»/«Отменен»).")
        }
        guard orderHasCollectableItems(order) else {
            throw AuthServiceError.transport("Нельзя перевести в «На сборку»: нет товаров для сборки — все позиции отменены.")
        }
        guard let cancelledStatusID = referenceData.statuses.first(where: {
            $0.statusType == "order_products" && $0.statusStatus == "Отменен"
        })?.id else {
            throw AuthServiceError.transport("Не найден статус товара «Отменен»")
        }

        return try await updateOrder(
            accessToken: accessToken,
            orderID: order.id,
            request: HomeOrderUpdateRequest(
                orderEstablishmentID: order.orderEstablishmentID,
                orderMethodID: order.orderMethodID,
                orderSubMethod: order.orderSubMethod,
                orderContactMethod: order.orderContactMethod,
                orderSalesChannel: order.orderSalesChannel,
                orderCustomer: order.orderCustomer,
                orderInfo: order.orderInfo,
                orderStatusID: assemblyStatusID,
                items: order.items.map { item in
                    let convertedStatusID = orderItemStatusName(item.orderItemStatusID) == "Не будет"
                        ? cancelledStatusID
                        : item.orderItemStatusID
                    return HomeOrderItemCreateRequest(
                        productID: item.orderItemProductID,
                        productArticle: item.orderItemArticle,
                        productName: item.orderItemName,
                        orderItemQuantity: item.orderItemQuantity,
                        orderItemPrice: item.orderItemPrice,
                        orderItemStatusID: convertedStatusID,
                        orderItemSupplier: item.orderItemSupplier,
                        orderItemNote: item.orderItemNote,
                        orderItemSourceEstablishmentID: item.orderItemSourceEstablishmentID,
                        orderItemDestinationEstablishmentID: item.orderItemDestinationEstablishmentID,
                        orderItemCurrencyID: item.orderItemCurrencyID,
                        orderItemCheckpointStarted: item.orderItemCheckpointStarted,
                        orderItemCheckpointCompleted: item.orderItemCheckpointCompleted
                    )
                }
            )
        )
    }

    /// Есть ли позиции, готовые к отгрузке сейчас («В наличии» или уже «Собрано»).
    func orderHasCollectableItems(_ order: HomeOrder) -> Bool {
        order.items.contains { item in
            guard let name = orderItemStatusName(item.orderItemStatusID) else { return false }
            return Self.collectableItemStatusNames.contains(name)
        }
    }

    /// Есть ли ожидаемые товары (не готовы к сборке и не отменены) — для предложения сплита.
    func orderHasPendingItems(_ order: HomeOrder) -> Bool {
        order.items.contains { item in
            guard let name = orderItemStatusName(item.orderItemStatusID) else { return true }
            return !Self.assemblyReadyItemStatusNames.contains(name)
        }
    }

    /// Частичная отгрузка: бэкенд атомарно оставляет «В наличии» в этом заказе (→ «На
    /// сборку»), а остальное (ожидаемые + отменённые) переносит в новый заказ-дубль со
    /// статусом исходного. Оба заказа синхронизируются realtime (SSE + дельта-синк);
    /// возвращаем обновлённый исходный заказ.
    func splitOrderForAssembly(accessToken: String?, order: HomeOrder) async throws -> HomeOrder {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        guard orderHasCollectableItems(order) else {
            throw AuthServiceError.transport("Нет товаров для сборки")
        }
        let response = try await client.splitOrder(accessToken: accessToken, orderID: order.id)
        return response.order
    }
}
