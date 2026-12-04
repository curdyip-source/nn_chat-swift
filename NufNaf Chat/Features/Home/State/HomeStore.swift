//
//  HomeStore.swift
//  myclearprojectIOS
//
//  Created by GitHub Copilot on 24.03.2026.
//

import Combine
import Foundation

@MainActor
final class HomeStore: ObservableObject {
    @Published var messages: [HomeMessage] = [] {
        didSet { messagesRevision &+= 1 }
    }
    /// Счётчик изменений ленты. Производные списки во вью (фильтр чата, карточки СРМ)
    /// пересчитываются по нему: сравнивать сами массивы на каждом проходе тела дорого —
    /// сообщений сотни, а тело перевычисляется в том числе на каждом кадре свайпа.
    @Published private(set) var messagesRevision: Int = 0
    /// Счётчик изменений задач, сделанных ВНЕ экрана «Задачи» (из карточки заказа).
    /// Экран задач слушает его и перечитывает доску — иначе задача появлялась бы там
    /// только после перезахода.
    @Published var todoRevision: Int = 0
    @Published var messageDraft = ""
    @Published var isLoading = false
    /// Первый вход без кеша: последние сообщения уже на экране, а история ещё догружается
    /// в фоне. СРМ показывает плашку, чтобы старые заказы не сочли пропавшими.
    @Published private(set) var isLoadingHistory = false
    @Published var isSendingMessage = false
    @Published var loadErrorMessage: String?
    @Published var isAttachmentMenuPresented = false
    @Published var activeComposer: HomeComposerKind?
    @Published var isMediaAlertPresented = false
    @Published var mediaAlertTitle = ""
    @Published var referenceData = HomeReferenceDataResponse(establishments: [], orderMethods: [], statuses: [], currencies: [])
    @Published var participants: [ChatParticipant] = []
    @Published var orderCommentReadRevision = 0
    /// Тик SSE `price_suppliers_changed`: бэкенд прайса принял прайс поставщика —
    /// экран поиска по прайсам перечитывает список «В каких прайсах искать».
    @Published private(set) var priceSuppliersRevision = 0

    /// Вызывается при SSE-событии `user_updated` (реалтайм-смена прав) с id затронутого
    /// пользователя. Проводится из HomeView, чтобы перечитать /me и применить доступ на лету.
    var onUserUpdated: ((Int) -> Void)?

    let client: HomeAPIClient
    let stream = MessageStreamClient()
    let defaults = UserDefaults.standard
    var localAttachmentPayloads: [Int: PendingAttachmentUpload] = [:]
    var pendingBusinessDocumentCreations: [Int: PendingBusinessDocumentCreation] = [:]
    // Stable idempotency key per pending local message (text/attachment). Reused across automatic
    // and manual retries so the server discards a duplicate POST whose first response was lost.
    var localMessageIdempotencyKeys: [Int: String] = [:]

    // Incremental sync state: local cache keyed per user + the server delta cursor.
    var cache: MessageCache?
    var referenceCache: ReferenceDataCache?
    var syncCursor: String?
    var isSyncing = false
    /// Идёт фоновая подгрузка истории (первый вход): дельта-синк ждёт её окончания.
    var isBackfilling = false
    /// Поколение ленты: растёт при смене пользователя и полном пере-синке — фоновая
    /// подгрузка старого поколения видит это и молча останавливается.
    var feedGeneration = 0
    var persistTask: Task<Void, Never>?

    struct PendingAttachmentUpload {
        let data: Data
        let filename: String
        let mimeType: String
        let attachmentKind: String
        let localFileURL: URL
    }

    enum PendingBusinessDocumentCreation {
        case order(HomeOrderCreateRequest, idempotencyKey: String)
        case inventory(HomeInventoryCreateRequest, idempotencyKey: String)
        case productRegistration(HomeProductRegistrationCreateRequest, idempotencyKey: String)

        var idempotencyKey: String {
            switch self {
            case let .order(_, key), let .inventory(_, key), let .productRegistration(_, key):
                return key
            }
        }
    }

    init(client: HomeAPIClient? = nil) {
        self.client = client ?? HomeAPIClient()
    }

    func sortedMessages(_ items: [HomeMessage]) -> [HomeMessage] {
        items.sorted { lhs, rhs in
            switch (lhs.parsedCreatedAt, rhs.parsedCreatedAt) {
            case let (leftDate?, rightDate?) where leftDate != rightDate:
                return leftDate < rightDate
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                if lhs.messageCreatedAt != rhs.messageCreatedAt {
                    return (lhs.messageCreatedAt ?? "") < (rhs.messageCreatedAt ?? "")
                }
                return lhs.id < rhs.id
            }
        }
    }

    func mergeMessage(_ item: HomeMessage) {
        if let index = messages.firstIndex(where: { $0.id == item.id }) {
            messages[index] = item
        } else {
            messages.append(item)
        }
        messages = sortedMessages(messages)
    }

    func nextLocalMessageID() -> Int {
        min(-1, (messages.map(\.id).min() ?? 0) - 1)
    }

    func replaceMessage(localID: Int, with item: HomeMessage) {
        messages.removeAll { $0.id == localID }
        mergeMessage(item)
    }

    func reconcileMessages(with loadedMessages: [HomeMessage]) -> [HomeMessage] {
        var reconciled = loadedMessages

        for localMessage in messages where localMessage.isLocalOnly {
            if reconciled.contains(where: { matchesServerMessage($0, for: localMessage) }) {
                continue
            }
            reconciled.append(localMessage)
        }

        return sortedMessages(reconciled)
    }

    func matchesServerMessage(_ serverMessage: HomeMessage, for localMessage: HomeMessage) -> Bool {
        guard !serverMessage.isLocalOnly else { return false }
        guard serverMessage.messageOwnerUserID == localMessage.messageOwnerUserID else { return false }
        guard isCreatedNearInTime(serverMessage, localMessage) else { return false }

        if !localMessage.attachments.isEmpty {
            return matchesAttachmentMessage(serverMessage, localMessage: localMessage)
        }

        if localMessage.documentKind != nil {
            return matchesBusinessDocumentMessage(serverMessage, localMessage: localMessage)
        }

        return serverMessage.documentKind == nil
            && serverMessage.attachments.isEmpty
            && normalizedText(serverMessage.messageText) == normalizedText(localMessage.messageText)
    }

    func matchesAttachmentMessage(_ serverMessage: HomeMessage, localMessage: HomeMessage) -> Bool {
        guard serverMessage.documentKind == nil else { return false }
        guard serverMessage.attachments.count == localMessage.attachments.count else { return false }
        guard let serverAttachment = serverMessage.attachments.first,
              let localAttachment = localMessage.attachments.first else {
            return false
        }

        return serverAttachment.attachmentKind == localAttachment.attachmentKind
            && normalizedText(serverAttachment.attachmentOriginalFilename) == normalizedText(localAttachment.attachmentOriginalFilename)
            && serverAttachment.attachmentMimeType == localAttachment.attachmentMimeType
            && serverAttachment.attachmentSizeBytes == localAttachment.attachmentSizeBytes
    }

    func matchesBusinessDocumentMessage(_ serverMessage: HomeMessage, localMessage: HomeMessage) -> Bool {
        guard serverMessage.documentKind == localMessage.documentKind else { return false }

        switch localMessage.documentKind {
        case "order":
            return normalizedText(serverMessage.order?.orderCustomer) == normalizedText(documentCounterparty(for: localMessage))
                && normalizedText(serverMessage.order?.orderInfo) == normalizedText(documentInfo(for: localMessage))
        case "inventory":
            return normalizedText(serverMessage.inventory?.inventorySupplier) == normalizedText(documentCounterparty(for: localMessage))
        case "product_registration":
            return normalizedText(serverMessage.productRegistration?.productRegistrationSupplier) == normalizedText(documentCounterparty(for: localMessage))
        default:
            return false
        }
    }

    func documentCounterparty(for message: HomeMessage) -> String {
        let components = message.messageText?
            .components(separatedBy: " | ")
            .map { normalizedText($0) } ?? []
        return components.first ?? ""
    }

    func documentInfo(for message: HomeMessage) -> String {
        let components = message.messageText?
            .components(separatedBy: " | ")
            .map { normalizedText($0) } ?? []
        guard components.count > 1 else { return "" }
        return components.dropFirst().joined(separator: " | ")
    }

    func normalizedText(_ value: String?) -> String {
        value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "ru_RU")) ?? ""
    }

    func isCreatedNearInTime(_ lhs: HomeMessage, _ rhs: HomeMessage, tolerance: TimeInterval = 180) -> Bool {
        guard let leftDate = lhs.parsedCreatedAt,
              let rightDate = rhs.parsedCreatedAt else {
            return true
        }
        return abs(leftDate.timeIntervalSince(rightDate)) <= tolerance
    }

    func scheduleConfirmationReloads(accessToken: String, localMessageID: Int) {
        Task { [weak self] in
            await self?.performConfirmationReloads(accessToken: accessToken, localMessageID: localMessageID)
        }
    }

    func performConfirmationReloads(accessToken: String, localMessageID: Int) async {
        let delays: [UInt64] = [0, 700_000_000, 1_500_000_000, 3_000_000_000]
        for delay in delays {
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            guard messages.contains(where: { $0.id == localMessageID }) else { return }
            await reloadMessages(accessToken: accessToken)
            guard messages.contains(where: { $0.id == localMessageID }) else { return }
        }
    }

    func updateLocalMessageState(messageID: Int, deliveryState: HomeMessageDeliveryState) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].deliveryState = deliveryState
        messages = sortedMessages(messages)
    }

    func discardLocalMessage(_ message: HomeMessage) {
        guard message.isLocalOnly else { return }
        messages.removeAll { $0.id == message.id }
        localAttachmentPayloads.removeValue(forKey: message.id)
        pendingBusinessDocumentCreations.removeValue(forKey: message.id)
        localMessageIdempotencyKeys.removeValue(forKey: message.id)
    }

    func reloadMessagesInBackground(accessToken: String) {
        Task { [weak self] in
            await self?.reloadMessages(accessToken: accessToken)
        }
    }

    func load(accessToken: String?, userID: Int) async {
        configureCache(for: userID)

        guard let accessToken else {
            loadErrorMessage = "Сессия не найдена"
            return
        }

        ServerLink.shared.markConnecting()
        isLoading = true
        defer { isLoading = false }

        // Cache is already on screen (configureCache); pull only the delta since last sync.
        await syncDelta(accessToken: accessToken)

        do {
            referenceData = try await client.getReferenceData(accessToken: accessToken)
            AppVersionGate.shared.update(minBuild: referenceData.minSupportedIosBuild)
            referenceCache?.save(referenceData)
        } catch {
        }

        // На случай, если получатель был оффлайн в момент отправки — SSE не догонит.
        refreshSystemMessages(accessToken: accessToken)

        await loadParticipants(accessToken: accessToken)
    }

    /// Перечитать неподтверждённые системные сообщения. Кроме старта сессии (load),
    /// зовётся при каждом возврате приложения из фона (см. HomeView .onChange(scenePhase))
    /// — иначе сообщение, отправленное пока приложение было свёрнуто (не закрыто целиком),
    /// не появлялось бы, пока SSE случайно не подхватит следующее отправленное сообщение.
    func refreshSystemMessages(accessToken: String?) {
        guard let accessToken else { return }
        SystemMessageCenter.shared.refresh(client: client, accessToken: accessToken)
    }

    /// Полный пере-синк ленты С НУЛЯ: сбрасываем курсор и текущие сообщения, затем тянем весь
    /// (уже отфильтрованный сервером по правам склада) фид заново. Нужно при реалтайм-смене прав —
    /// обычный дельта-синк НЕ убирает уже закешированные карточки, ставшие недоступными.
    func reloadFeedFromScratch(accessToken: String?) async {
        guard let accessToken, cache != nil else { return }
        // Подгрузка истории по старым правам больше не нужна — останавливаем её.
        feedGeneration += 1
        isBackfilling = false
        isLoadingHistory = false
        syncCursor = nil
        messages = []
        persistCache()
        await syncDelta(accessToken: accessToken)
    }

    /// Point the store at this user's cache and show it immediately. No-op if already configured.
    func configureCache(for userID: Int) {
        if cache?.userID == userID { return }
        feedGeneration += 1
        isBackfilling = false
        isLoadingHistory = false
        let cache = MessageCache(userID: userID)
        self.cache = cache
        let referenceCache = ReferenceDataCache(userID: userID)
        self.referenceCache = referenceCache
        if let cached = referenceCache.load() {
            referenceData = cached
            AppVersionGate.shared.update(minBuild: cached.minSupportedIosBuild)
        }
        if let cached = cache.load() {
            syncCursor = cached.cursor
            messages = reconcileMessages(with: cached.messages)
        } else {
            syncCursor = nil
            messages = []
        }
    }

    /// Pull and apply all changes since the stored cursor, draining pagination.
    func syncDelta(accessToken: String) async {
        guard cache != nil, !isSyncing, !isBackfilling else { return }
        // Кеша нет (первый вход) — грузим ленту с конца, а не от самого старого сообщения:
        // иначе каждая пачка сдвигала «последнее сообщение» и чат прыгал вниз.
        if syncCursor == nil {
            await bootstrapFromLatest(accessToken: accessToken)
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        ServerLink.shared.beginAttempt()

        do {
            var cursor = syncCursor
            while true {
                let response = try await client.syncMessages(accessToken: accessToken, cursor: cursor)
                applySyncItems(response.items)
                cursor = response.cursor
                syncCursor = response.cursor
                if !response.hasMore { break }
            }
            loadErrorMessage = nil
            ServerLink.shared.markOnline()
            persistCache()
            await refreshReferenceData(accessToken: accessToken)
        } catch {
            if error.isCancellation { return }
            // Лента из кеша остаётся. Связь показывает точка в шапке, не красная строка.
            loadErrorMessage = error.localizedDescription
            ServerLink.shared.markOffline()
        }
    }

    /// Первый вход: одна страница последних сообщений — чат сразу открыт на них; история
    /// догружается в фоне страницами от новых к старым. Старые сообщения встают выше
    /// последнего, поэтому экран чата не двигается. В конце дельта-синк продолжается с
    /// отметки первой страницы и догоняет всё, что изменилось за время загрузки.
    func bootstrapFromLatest(accessToken: String) async {
        let generation = feedGeneration
        isSyncing = true
        ServerLink.shared.beginAttempt()
        let first: HomeMessageHistoryResponse
        do {
            first = try await client.fetchMessageHistory(accessToken: accessToken, before: nil, limit: 100, linkProbe: true)
        } catch {
            if error.isCancellation {
                isSyncing = false
                return
            }
            isSyncing = false
            loadErrorMessage = error.localizedDescription
            ServerLink.shared.markOffline()
            return
        }
        isSyncing = false
        guard generation == feedGeneration else { return }
        applySyncItems(first.items.map { .message($0) })
        loadErrorMessage = nil
        ServerLink.shared.markOnline()
        let handoverCursor = first.syncCursor ?? ""

        guard first.hasMore else {
            syncCursor = handoverCursor
            persistCache()
            await syncDelta(accessToken: accessToken)
            return
        }

        // Курсор синка не сохраняем до конца подгрузки: если приложение закроют посередине,
        // следующий запуск начнёт заново с конца (дубли — просто upsert по id).
        persistCache()
        isBackfilling = true
        isLoadingHistory = true
        Task { [weak self] in
            await self?.backfillHistory(accessToken: accessToken, before: first.before, handoverCursor: handoverCursor, generation: generation)
        }
    }

    func backfillHistory(accessToken: String, before: String, handoverCursor: String, generation: Int) async {
        var before = before
        while true {
            let page: HomeMessageHistoryResponse
            do {
                page = try await client.fetchMessageHistory(accessToken: accessToken, before: before, limit: 500)
            } catch {
                guard generation == feedGeneration else { return }
                // Сеть оборвалась — курсора нет, следующий синк начнёт подгрузку заново.
                isBackfilling = false
                isLoadingHistory = false
                persistCache()
                return
            }
            guard generation == feedGeneration else { return }
            applySyncItems(page.items.map { .message($0) })
            before = page.before
            if !page.hasMore { break }
        }
        syncCursor = handoverCursor
        isBackfilling = false
        isLoadingHistory = false
        persistCache()
        await syncDelta(accessToken: accessToken)
    }

    func applySyncItems(_ items: [HomeMessageSyncItem]) {
        guard !items.isEmpty else { return }
        var working = messages
        for item in items {
            switch item {
            case let .message(message):
                // Drop the optimistic local twin, if any, then upsert the server message.
                working.removeAll { $0.isLocalOnly && matchesServerMessage(message, for: $0) }
                if let index = working.firstIndex(where: { $0.id == message.id }) {
                    working[index] = message
                } else {
                    working.append(message)
                }
            case let .tombstone(id):
                working.removeAll { $0.id == id }
            }
        }
        messages = sortedMessages(working)
    }

    func applyStreamEvent(_ event: MessageStreamEvent, accessToken: String) {
        switch event.type {
        case "created", "updated":
            guard let message = event.message else { return }
            applySyncItems([.message(message)])
            schedulePersist()
        case "deleted":
            guard let id = event.messageID else { return }
            applySyncItems([.tombstone(id: id)])
            schedulePersist()
        case "user_updated":
            // Реалтайм-смена прав/разделов/статуса. Пробрасываем наверх (сверку с текущим
            // пользователем и перечитывание /me делает HomeView).
            if let userID = event.subjectUserID {
                onUserUpdated?(userID)
            }
        case "app_config_updated":
            // Реалтайм-смена порога форс-апдейта из «Админки» — применяем сразу.
            if let minBuild = event.minSupportedIosBuild {
                AppVersionGate.shared.update(minBuild: minBuild)
            }
        case "price_suppliers_changed":
            priceSuppliersRevision += 1
        case "system_message_created":
            // Эвент без содержимого (см. комментарий в SystemMessageCenter) — перечитываем
            // список адресно, по текущему пользователю.
            SystemMessageCenter.shared.refresh(client: client, accessToken: accessToken)
        default:
            break
        }
    }

    /// Справочник маленький. После возврата сети подтягиваем заново: меню статусов
    /// живёт не в карточке заказа, а отдельно, и без этого после офлайна не возвращается.
    func refreshReferenceData(accessToken: String) async {
        do {
            let fresh = try await client.getReferenceData(accessToken: accessToken)
            referenceData = fresh
            AppVersionGate.shared.update(minBuild: fresh.minSupportedIosBuild)
            referenceCache?.save(fresh)
        } catch {
        }
    }

    func persistCache() {
        guard let cache else { return }
        cache.save(CachedChatFeed(messages: messages.filter { !$0.isLocalOnly }, cursor: syncCursor))
    }

    /// Coalesce frequent SSE-driven writes: persist at most once per short window.
    func schedulePersist() {
        persistTask?.cancel()
        persistTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            self?.persistCache()
        }
    }

    /// Long-lived realtime loop: catch up via delta sync, then consume SSE until the connection
    /// drops, then back off and reconnect. Cancelled by the owning SwiftUI `.task`.
    func runRealtime(accessToken: String?) async {
        guard let accessToken else { return }
        while !Task.isCancelled {
            if !ServerLink.shared.interfaceUp {
                ServerLink.shared.markOffline()
                await ServerLink.shared.waitUntilInterfaceUp()
                if Task.isCancelled { return }
                continue
            }
            let attempt = Task { [weak self] in
                guard let self else { return }
                await self.syncDelta(accessToken: accessToken)
                if Task.isCancelled || !ServerLink.shared.interfaceUp { return }
                try? await self.watchServer(accessToken: accessToken)
            }
            ServerLink.shared.beginLinkAttempt(attempt)
            await attempt.value
            if Task.isCancelled { return }
            // Сервер ещё не ответил, сеть на месте — короткая пауза и снова.
            // Если за эту паузу сеть пропадёт и вернётся, попытку оборвёт монитор.
            if ServerLink.shared.interfaceUp, ServerLink.shared.phase != .online {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    /// Пока кружок зелёный, раз в несколько секунд спрашиваем сервер коротким запросом.
    /// Оборванный поток сам молчит около минуты — из-за этого точка и зависание.
    func watchServer(accessToken: String) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor [weak self] in
                guard let self else { return }
                for try await payload in self.stream.events(accessToken: accessToken) {
                    if Task.isCancelled { return }
                    if !ServerLink.shared.interfaceUp {
                        ServerLink.shared.markOffline()
                        return
                    }
                    ServerLink.shared.markOnline()
                    if let event = try? JSONDecoder().decode(MessageStreamEvent.self, from: payload) {
                        self.applyStreamEvent(event, accessToken: accessToken)
                    }
                }
            }
            group.addTask { @MainActor [weak self] in
                while !Task.isCancelled {
                    if !ServerLink.shared.interfaceUp {
                        ServerLink.shared.markOffline()
                        return
                    }
                    let alive = await self?.probeServer() ?? false
                    if Task.isCancelled { return }
                    if !alive || !ServerLink.shared.interfaceUp {
                        ServerLink.shared.markOffline()
                        return
                    }
                    try await Task.sleep(nanoseconds: 3_000_000_000)
                }
            }
            try await group.next()
            group.cancelAll()
        }
    }

    /// Короткий запрос «жив ли сервер». Три секунды, без повторов: либо ответил, либо связи нет.
    func probeServer() async -> Bool {
        guard ServerLink.shared.interfaceUp else { return false }
        var request = URLRequest(url: APIEndpoints.shared.current.appending(path: "health").appending(path: "live"))
        request.httpMethod = "GET"
        request.timeoutInterval = 3
        do {
            let (_, response) = try await APIEndpoints.shared.perform(request, session: .shared, safeToRetry: false)
            guard let http = response as? HTTPURLResponse else { return false }
            return (200 ..< 300).contains(http.statusCode)
        } catch {
            return false
        }
    }
}
