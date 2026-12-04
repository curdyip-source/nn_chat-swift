import SwiftUI
import UIKit

struct OrderDetailView: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject var store: HomeStore
    @FocusState private var isCommentFieldFocused: Bool

    let orderID: Int
    let onClose: () -> Void

    init(store: HomeStore, orderID: Int, onClose: @escaping () -> Void) {
        _store = ObservedObject(wrappedValue: store)
        self.orderID = orderID
        self.onClose = onClose
        // Seed from the feed cache so the full card (items, prices) is on screen during the open
        // animation; loadOrder() then refreshes it (and pulls comments).
        _order = State(initialValue: store.cachedOrder(orderID: orderID))
    }

    @State private var order: HomeOrder?
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var isEditSheetPresented = false
    @State private var isDeleteConfirmPresented = false
    @State private var isDeleting = false
    @State private var isHistorySheetPresented = false
    @State private var historyEntries: [HomeOrderHistoryEntry] = []
    @State private var isLoadingHistory = false
    @State private var historyErrorMessage: String?
    @State private var comments: [HomeOrderComment] = []
    @State private var commentDraft = ""
    @State private var commentReplyTarget: HomeOrderComment?
    @State private var commentEditTarget: HomeOrderComment?
    @State private var isSendingComment = false
    @State private var isCommentAttachmentMenuPresented = false
    @State private var movementSelection: OrderItemMovementSelection?
    @State private var isPhotoLibraryPresented = false
    @State private var isCameraPresented = false
    @State private var isFilePickerPresented = false
    @State private var attachmentErrorMessage: String?
    @State private var localFilePreview: LocalAttachmentPreview?
    @State private var activePhotoAttachment: HomeOrderCommentAttachment?
    @State private var pendingCommentPayloads: [Int: PendingOrderCommentPayload] = [:]
    @State private var assemblySplitStatusID: Int?
    @State private var pendingCancelStatusID: Int?
    /// Статус для массовой смены всех товаров (удержание на бабле статуса позиции) —
    /// ждёт подтверждения.
    @State private var pendingBulkItemStatusID: Int?
    @State private var assemblyAlertMessage: String?
    @State private var commentScrollRequest = 0
    @State private var cdekSheetOrder: HomeOrder?
    @State private var cdekOverride: HomeOrderCdek?
    @State private var didCopyTrack = false
    @State private var cdekRecreating = false
    @State private var cdekRecreateConfirm = false
    // Задачи заказа: и создание, и правка идут через одну форму-оверлей.
    @State private var isSavingTodo = false
    @State private var todoSheet: OrderTodoSheetTarget?
    // Mirrors the detail container's slide offset so the comment dock (a safeAreaInset, outside the
    // container) slides out together with the card on close instead of lingering.
    @State private var dockOffsetX: CGFloat = 0

    private enum PendingOrderCommentPayload {
        case text(String)
        case attachment(PickedChatAttachment, URL)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            contentView

            if let movementSelection {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        self.movementSelection = nil
                    }
                    .zIndex(20)

                OrderItemMovementRouteSheet(
                    establishments: store.referenceData.establishments,
                    initialSourceEstablishmentID: movementSelection.sourceEstablishmentID,
                    initialDestinationEstablishmentID: movementSelection.destinationEstablishmentID,
                    onClose: {
                        self.movementSelection = nil
                    },
                    onConfirm: { sourceID, destinationID in
                        updateItemStatus(
                            itemID: movementSelection.itemID,
                            statusID: movementSelection.statusID,
                            sourceEstablishmentID: sourceID,
                            destinationEstablishmentID: destinationID
                        )
                        self.movementSelection = nil
                    }
                )
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .zIndex(21)
            }

        }
        .animation(.easeInOut(duration: 0.18), value: isCommentAttachmentMenuPresented)
        .task(id: orderID) {
            await loadOrder()
            // Авто-обновление статуса СДЭК при открытии заказа (если накладная уже создана).
            if let oid = order?.id, order?.cdek?.hasWaybill == true,
               let upd = try? await store.cdekWaybillStatus(accessToken: session.currentAccessToken, orderID: oid) {
                cdekOverride = upd
            }
        }
        .alert("Пересоздать накладную СДЭК?", isPresented: $cdekRecreateConfirm) {
            Button("Отмена", role: .cancel) {}
            Button("Сбросить и создать заново", role: .destructive) {
                if let order { recreateCdek(order: order) }
            }
        } message: {
            Text("Текущая накладная будет удалена в СДЭК. Данные получателя сохранятся — форма откроется заново.")
        }
        .alert(
            "Нельзя перевести в «На сборку»",
            isPresented: Binding(get: { assemblyAlertMessage != nil }, set: { if !$0 { assemblyAlertMessage = nil } })
        ) {
            Button("Понятно", role: .cancel) { assemblyAlertMessage = nil }
        } message: {
            Text(assemblyAlertMessage ?? "")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if order != nil {
                commentComposerDock
                    .environment(\.colorScheme, .light)
                    .offset(x: dockOffsetX) // slide out together with the card on close
            }
        }
        // Оверлей редактирования — поверх всего экрана (включая док комментариев),
        // чтобы выезжал от нижнего края, как при создании заказа.
        .overlay {
            if let order, isEditSheetPresented {
                orderEditOverlay(order: order)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: isEditSheetPresented)
        // История заказа — таким же выезжающим окном, как редактирование.
        .overlay {
            if isHistorySheetPresented {
                historyOverlay
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: isHistorySheetPresented)
        // Подтверждения (сплит на сборку / отмена заказа) — карточкой поверх всего.
        .overlay {
            if assemblySplitStatusID != nil {
                AppConfirmCard(
                    title: "Разделить заказ?",
                    message: "В заказе есть товары не в наличии. «В наличии» уйдут на сборку, остальные — в новый заказ (дубль).",
                    buttons: [
                        AppConfirmButton(label: "Разделить и на сборку", style: .primary) {
                            assemblySplitStatusID = nil
                            performAssemblySplit()
                        },
                        AppConfirmButton(label: "Отмена", style: .cancel) { assemblySplitStatusID = nil },
                    ]
                )
                .transition(.opacity)
            } else if let statusID = pendingCancelStatusID {
                AppConfirmCard(
                    title: "Отменить заказ",
                    message: "Отменить и все товары заказа, или оставить их текущие статусы?",
                    buttons: [
                        AppConfirmButton(label: "Отменить и все товары", style: .destructive) {
                            pendingCancelStatusID = nil
                            performOrderCancel(statusID: statusID, cancelAllItems: true)
                        },
                        AppConfirmButton(label: "Оставить статусы товаров", style: .primary) {
                            pendingCancelStatusID = nil
                            performOrderCancel(statusID: statusID, cancelAllItems: false)
                        },
                        AppConfirmButton(label: "Отмена", style: .cancel) { pendingCancelStatusID = nil },
                    ]
                )
                .transition(.opacity)
            } else if let statusID = pendingBulkItemStatusID, let order {
                // Массовая смена статуса всех товаров — тот же текст, что в «Все заказы».
                AppConfirmCard(
                    title: "Изменить статус всех товаров?",
                    message: "Текущее действие изменит статус всех товаров заказа №\(order.id) на «\(orderItemStatuses.first(where: { $0.id == statusID })?.statusStatus ?? "Статус")».",
                    buttons: [
                        AppConfirmButton(label: "Изменить", style: .primary) {
                            pendingBulkItemStatusID = nil
                            updateAllItemsStatus(statusID: statusID)
                        },
                        AppConfirmButton(label: "Отмена", style: .cancel) { pendingBulkItemStatusID = nil },
                    ]
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: assemblySplitStatusID)
        .animation(.easeInOut(duration: 0.18), value: pendingCancelStatusID)
        .animation(.easeInOut(duration: 0.18), value: pendingBulkItemStatusID)
        .overlay {
            if isDeleteConfirmPresented {
                DocumentDeleteConfirmOverlay(
                    title: "Удалить заказ",
                    message: "Точно удалить заказ №\(orderID) целиком, вместе с позициями, комментариями и карточкой в чате? Действие необратимо.",
                    isDeleting: isDeleting,
                    onConfirm: deleteOrder,
                    onCancel: { isDeleteConfirmPresented = false }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: isDeleteConfirmPresented)
        .onChange(of: isEditSheetPresented) { _, isPresented in
            if isPresented {
                closeCommentAttachmentMenu()
                dismissCommentKeyboard()
            }
        }
        // Скролл к чату на фокус не дёргаем — его делает единый обработчик появления
        // клавиатуры (в скаффолде), иначе две анимации компаундятся и подъём «тянет».
        .onChange(of: isCommentAttachmentMenuPresented) { _, isPresented in
            guard isPresented || isCommentFieldFocused else { return }
            commentScrollRequest += 1
        }
        .sheet(isPresented: $isPhotoLibraryPresented) {
            PhotoLibraryAttachmentPicker(
                onPick: { attachment in
                    isPhotoLibraryPresented = false
                    handlePickedCommentAttachment(attachment)
                },
                onCancel: {
                    isPhotoLibraryPresented = false
                }
            )
        }
        .sheet(isPresented: $isCameraPresented) {
            CameraAttachmentPicker(
                onPick: { attachment in
                    isCameraPresented = false
                    handlePickedCommentAttachment(attachment)
                },
                onCancel: {
                    isCameraPresented = false
                }
            )
        }
        .sheet(isPresented: $isFilePickerPresented) {
            FileAttachmentPicker(
                onPick: { attachment in
                    isFilePickerPresented = false
                    handlePickedCommentAttachment(attachment)
                },
                onCancel: {
                    isFilePickerPresented = false
                }
            )
        }
        .sheet(item: $localFilePreview) { preview in
            LocalFileQuickLookPreview(fileURL: preview.url)
        }
        .sheet(item: $todoSheet) { target in
            switch target {
            case let .create(orderID):
                OrderTodoSheet(
                    todo: TodoCreateRequest.draft(orderID: orderID),
                    isNew: true,
                    participants: store.participants,
                    onSave: { draft in createTodo(draft, orderID: orderID) }
                )
            case let .edit(todo):
                OrderTodoSheet(
                    todo: todo,
                    participants: store.participants,
                    onSave: { updated in saveTodo(updated) },
                    onDelete: { deleteTodo(todo) }
                )
            }
        }
        .sheet(item: $cdekSheetOrder) { snapshot in
            CdekWaybillSheet(order: snapshot, store: store, accessToken: session.currentAccessToken, onCreated: afterCdekWaybillCreated)
        }
        .fullScreenCover(item: $activePhotoAttachment) { attachment in
            OrderCommentPhotoViewer(attachment: attachment) {
                activePhotoAttachment = nil
            }
        }
        .alert("Не удалось обработать вложение", isPresented: Binding(
            get: { attachmentErrorMessage != nil },
            set: { if !$0 { attachmentErrorMessage = nil } }
        )) {
            Button("Закрыть", role: .cancel) {}
        } message: {
            Text(attachmentErrorMessage ?? "Неизвестная ошибка")
        }
    }

    /// Поверх заказа открыт лист (задача, накладная, редактирование) — страница
    /// под ним должна стоять на месте.
    private var isModalSheetPresented: Bool {
        todoSheet != nil || cdekSheetOrder != nil || isEditSheetPresented || isHistorySheetPresented
    }

    private var contentView: some View {
        BusinessDocumentDetailContainer(
            title: "Заказ №\(orderID)",
            isLoading: isLoading,
            isSaving: isSaving,
            errorMessage: errorMessage,
            dockOffset: $dockOffsetX,
            onClose: onClose,
            onInteractiveDismissStart: {
                dismissCommentKeyboard()
                closeCommentAttachmentMenu()
            },
            headerActionSystemImage: order == nil ? nil : "pencil",
            onHeaderAction: order == nil ? nil : { isEditSheetPresented = true },
            onHeaderActionLongPress: order == nil ? nil : { isDeleteConfirmPresented = true },
            headerSecondaryActionSystemImage: order == nil ? nil : "clock.arrow.circlepath",
            onHeaderSecondaryAction: order == nil ? nil : { openHistory() },
            prefersDarkHeader: true,
            scrollTargetID: "order-comments-section",
            scrollRequest: commentScrollRequest,
            ignoresKeyboardScroll: isModalSheetPresented,
            contentHorizontalPadding: 0,
            headerContent: {
                if let order {
                    BusinessDocumentStatusButtons(
                        statuses: orderStatuses,
                        selectedStatusID: order.orderStatusID,
                        isSaving: isSaving,
                        prefersDarkAppearance: true,
                        onSelect: updateStatus
                    )
                }
            },
            content: {
                if let order {
                    VStack(spacing: 16) {
                        BusinessDocumentInfoSection(
                            title: "Параметры",
                            rows: infoRows(for: order),
                            labelWidth: 108
                        )

                        // Задачи — отдельный раздел приложения: нет доступа к экрану
                        // «Задачи» — нет и блока в заказе.
                        if session.hasSectionAccess("todo") {
                            todosBlock(order: order)
                        }

                        if isCdekOrder(order) {
                            cdekBlock(order: order)
                        }

                        OrderDocumentItemsSection(
                            title: "Позиции",
                            items: order.items.map {
                                OrderDocumentItemViewModel(
                                    id: $0.id,
                                    name: $0.orderItemName,
                                    statusTitle: orderItemStatusTitle(for: $0),
                                    statusColor: orderItemStatusColor(for: $0),
                                    selectedStatusID: $0.orderItemStatusID,
                                    statuses: orderItemStatuses,
                                    quantity: "\($0.orderItemQuantity)",
                                    price: $0.orderItemPrice,
                                    currencyTitle: currencyTitle(for: $0.orderItemCurrencyID),
                                    quantityValue: $0.orderItemQuantity,
                                    priceValue: parseOrderItemPrice($0.orderItemPrice)
                                )
                            },
                            isSaving: isSaving,
                            onSelectStatus: handleItemStatusSelection,
                            onRequestBulkStatus: { statusID in
                                pendingBulkItemStatusID = statusID
                            }
                        )

                        OrderCommentsSection(
                            comments: comments,
                            currentUserID: session.currentUser?.userID,
                            currentUserIsAdmin: session.currentUser?.userAdmin ?? false,
                            mentionNames: store.participants.map(\.displayName),
                            isComposerActive: isCommentFieldFocused || isCommentAttachmentMenuPresented,
                            onOpenAttachment: openAttachment,
                            onRetryComment: retryFailedComment,
                            onReplyComment: startReplyToComment,
                            onEditComment: startEditComment,
                            onCopyComment: copyComment,
                            onDeleteComment: deleteComment,
                            onTogglePinComment: togglePinComment,
                            onBackgroundTap: {
                                dismissCommentKeyboard()
                                closeCommentAttachmentMenu()
                            }
                        )
                        .id("order-comments-section")
                    }
                }
            }
        )
        .contentShape(Rectangle())
        .onTapGesture {
            dismissCommentKeyboard()
            closeCommentAttachmentMenu()
        }
    }

    private var commentComposerDock: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isCommentAttachmentMenuPresented {
                OrderCommentAttachmentMenu(
                    onPhotoTap: { presentAttachmentAction(kind: "Фото") },
                    onCameraTap: { presentAttachmentAction(kind: "Камера") },
                    onFileTap: { presentAttachmentAction(kind: "Файл") }
                )
                .transition(.asymmetric(insertion: .scale(scale: 0.96, anchor: .bottomLeading).combined(with: .opacity), removal: .opacity))
                .padding(.leading, 8)
            }

            if !commentMentionSuggestions.isEmpty {
                MentionSuggestionsView(participants: commentMentionSuggestions) { participant in
                    commentDraft = MentionEngine.insertMention(participant, into: commentDraft)
                    isCommentFieldFocused = true
                }
            }

            if commentEditTarget != nil {
                OrderCommentComposeBanner(
                    title: "Редактирование",
                    author: nil,
                    snippet: commentDraft,
                    onCancel: { cancelCommentEdit() }
                )
            } else if let commentReplyTarget {
                OrderCommentComposeBanner(
                    title: "Ответ",
                    author: commentReplyTarget.displayName,
                    snippet: commentReplyTarget.replyReferenceText,
                    onCancel: { self.commentReplyTarget = nil }
                )
            }

            OrderCommentInputPanel(
                text: $commentDraft,
                isTextFieldFocused: $isCommentFieldFocused,
                isSending: isSendingComment,
                onAttach: {
                    dismissCommentKeyboard()
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                        isCommentAttachmentMenuPresented.toggle()
                    }
                },
                onSend: {
                    Task {
                        await sendComment()
                    }
                }
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background(Color(UIColor.systemBackground).shadow(color: .black.opacity(0.08), radius: 14, x: 0, y: -4))
    }

    private var commentMentionSuggestions: [ChatParticipant] {
        guard isCommentFieldFocused, let query = MentionEngine.activeQuery(in: commentDraft) else { return [] }
        return MentionEngine.suggestions(from: store.participants, query: query, excludingUserID: session.currentUser?.userID)
    }

    private var orderStatuses: [HomeStatus] {
        // «Собран»/«Выполнен» ставятся только флоу отгрузки — убираем из ручного
        // селекта. Текущий статус заказа оставляем, чтобы он отображался как выбранный.
        let hidden: Set<String> = ["Собран", "Выполнен"]
        let currentID = order?.orderStatusID
        return store.referenceData.statuses.filter {
            $0.statusType == "orders" && (!hidden.contains($0.statusStatus) || $0.id == currentID)
        }
    }

    private var orderItemStatuses: [HomeStatus] {
        store.referenceData.statuses.filter { $0.statusType == "order_products" }
    }

    private func editingItemStatusIDs(for order: HomeOrder) -> [Int: Int?] {
        Dictionary(uniqueKeysWithValues: order.items.map { ($0.id, $0.orderItemStatusID) })
    }

    private func openHistory() {
        closeCommentAttachmentMenu()
        dismissCommentKeyboard()
        isHistorySheetPresented = true
        Task { await loadHistory() }
    }

    private func loadHistory() async {
        isLoadingHistory = true
        historyErrorMessage = nil
        defer { isLoadingHistory = false }

        do {
            historyEntries = try await store.fetchOrderHistory(accessToken: session.currentAccessToken, orderID: orderID)
        } catch {
            historyErrorMessage = quietViewError(error)
        }
    }

    private var historyOverlay: some View {
        DocumentHistoryOverlay(
            title: "История заказа",
            entries: historyEntries,
            isLoading: isLoadingHistory,
            errorMessage: historyErrorMessage,
            onClose: { isHistorySheetPresented = false }
        )
    }

    private func orderEditOverlay(order: HomeOrder) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.24)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isEditSheetPresented = false
                    }

                ComposerSheetView(
                    kind: .order,
                    editingOrder: order,
                    editingItemStatusIDs: editingItemStatusIDs(for: order),
                    store: store,
                    onClose: {
                        isEditSheetPresented = false
                    },
                    onOrderUpdated: { updatedOrder in
                        self.order = updatedOrder
                        self.comments = sortComments(updatedOrder.comments)
                        markCommentsRead(updatedOrder.comments)
                    }
                )
                .frame(maxWidth: .infinity)
                .frame(maxHeight: proxy.size.height * 0.9)
                .background(Color(UIColor.systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .shadow(color: .black.opacity(0.16), radius: 24, x: 0, y: -4)
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                // Светлый экран редактирования (как при создании заказа) в тёмном приложении.
                .environment(\.colorScheme, .light)
            }
        }
    }

    private func loadOrder() async {
        // If the order is already on screen (seeded from cache), refresh silently so the content
        // doesn't blink to a loading spinner — only show the spinner on a true cold open.
        let showSpinner = order == nil
        if showSpinner { isLoading = true }
        errorMessage = nil
        defer { if showSpinner { isLoading = false } }

        do {
            let loadedOrder = try await store.fetchOrder(accessToken: session.currentAccessToken, orderID: orderID)
            order = loadedOrder
            comments = sortComments(loadedOrder.comments)
            markCommentsRead(loadedOrder.comments)
        } catch {
            errorMessage = quietViewError(error)
        }
    }

    private func deleteOrder() {
        guard !isDeleting else { return }
        isDeleting = true
        Task {
            defer { isDeleting = false }
            do {
                try await store.deleteOrder(accessToken: session.currentAccessToken, orderID: orderID)
                isDeleteConfirmPresented = false
                onClose()
            } catch {
                isDeleteConfirmPresented = false
                errorMessage = orderChangeError(error)
            }
        }
    }

    private func updateStatus(_ statusID: Int) {
        guard let order else { return }
        guard order.orderStatusID != statusID else { return }
        if blockedByOfflineLink() { return }

        let targetName = orderStatuses.first(where: { $0.id == statusID })?.statusStatus
            ?? store.referenceData.statuses.first(where: { $0.statusType == "orders" && $0.id == statusID })?.statusStatus

        // Смешанный заказ (есть и «В наличии», и ожидаемые) — предлагаем сплит.
        if targetName == "На сборку", store.orderHasPendingItems(order), store.orderHasCollectableItems(order) {
            assemblySplitStatusID = statusID
            return
        }

        // Отмена заказа — предлагаем отменить и все товары.
        if targetName == "Отменен", store.orderHasNonCancelledItems(order) {
            pendingCancelStatusID = statusID
            return
        }

        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }

            do {
                let updatedOrder: HomeOrder
                if targetName == "На сборку" {
                    // Гейт (все товары в наличии/отменены) + конверсия «Не будет»→«Отменен».
                    updatedOrder = try await store.moveOrderToAssembly(accessToken: session.currentAccessToken, order: order, assemblyStatusID: statusID)
                } else {
                    updatedOrder = try await store.updateOrderStatus(accessToken: session.currentAccessToken, order: order, statusID: statusID)
                }
                self.order = updatedOrder
                self.comments = sortComments(updatedOrder.comments)
                markCommentsRead(updatedOrder.comments)
            } catch {
                // Ошибку гейта «На сборку» показываем оверлейным алертом.
                if targetName == "На сборку" {
                    assemblyAlertMessage = orderChangeError(error)
                } else {
                    errorMessage = orderChangeError(error)
                }
            }
        }
    }

    private func performAssemblySplit() {
        guard let order else { return }
        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }

            do {
                // «В наличии» → этот заказ в «На сборку», остальное → новый заказ-дубль.
                let updatedOrder = try await store.splitOrderForAssembly(accessToken: session.currentAccessToken, order: order)
                self.order = updatedOrder
                self.comments = sortComments(updatedOrder.comments)
                markCommentsRead(updatedOrder.comments)
            } catch {
                assemblyAlertMessage = orderChangeError(error)
            }
        }
    }

    private func performOrderCancel(statusID: Int, cancelAllItems: Bool) {
        guard let order else { return }
        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }

            do {
                let updatedOrder = try await store.updateOrderStatus(accessToken: session.currentAccessToken, order: order, statusID: statusID, cancelAllItems: cancelAllItems)
                self.order = updatedOrder
                self.comments = sortComments(updatedOrder.comments)
                markCommentsRead(updatedOrder.comments)
            } catch {
                errorMessage = orderChangeError(error)
            }
        }
    }

    private func handleItemStatusSelection(itemID: Int, statusID: Int) {
        guard let order else { return }
        guard let item = order.items.first(where: { $0.id == itemID }) else { return }
        guard item.orderItemStatusID != statusID else { return }

        if orderItemStatuses.first(where: { $0.id == statusID })?.statusStatus == "Перемещение" {
            movementSelection = OrderItemMovementSelection(
                itemID: itemID,
                statusID: statusID,
                sourceEstablishmentID: item.orderItemSourceEstablishmentID,
                destinationEstablishmentID: item.orderItemDestinationEstablishmentID
            )
            return
        }

        updateItemStatus(itemID: itemID, statusID: statusID)
    }

    /// Массовая смена статуса всех товаров заказа — удержание на бабле статуса
    /// позиции (подтверждение уже показано). Как в «Все заказы»: статус самого
    /// заказа не трогаем, «Заказ поставщику»/«Перемещение» сюда не попадают.
    private func updateAllItemsStatus(statusID: Int) {
        if blockedByOfflineLink() { return }
        guard let order else { return }
        let targetIDs = Set(order.items.filter { $0.orderItemStatusID != statusID }.map(\.id))
        guard !targetIDs.isEmpty else { return }

        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }

            do {
                let updatedOrder = try await store.updateOrder(
                    accessToken: session.currentAccessToken,
                    orderID: order.id,
                    request: HomeOrderUpdateRequest(
                        orderEstablishmentID: order.orderEstablishmentID,
                        orderMethodID: order.orderMethodID,
                        orderSubMethod: order.orderSubMethod,
                        orderContactMethod: order.orderContactMethod,
                        orderSalesChannel: order.orderSalesChannel,
                        orderCustomer: order.orderCustomer,
                        orderInfo: order.orderInfo,
                        orderStatusID: order.orderStatusID,
                        items: order.items.map { item in
                            makeOrderItemRequest(
                                item: item,
                                statusID: targetIDs.contains(item.id) ? statusID : item.orderItemStatusID,
                                sourceEstablishmentID: item.orderItemSourceEstablishmentID,
                                destinationEstablishmentID: item.orderItemDestinationEstablishmentID,
                                checkpointStarted: item.orderItemCheckpointStarted,
                                checkpointCompleted: item.orderItemCheckpointCompleted
                            )
                        }
                    )
                )
                self.order = updatedOrder
                self.comments = sortComments(updatedOrder.comments)
                markCommentsRead(updatedOrder.comments)
            } catch {
                errorMessage = orderChangeError(error)
            }
        }
    }

    private func updateItemStatus(
        itemID: Int,
        statusID: Int,
        sourceEstablishmentID: Int? = nil,
        destinationEstablishmentID: Int? = nil
    ) {
        if blockedByOfflineLink() { return }
        guard let order else { return }
        guard let currentItem = order.items.first(where: { $0.id == itemID }) else { return }

        let nextSourceID = sourceEstablishmentID ?? currentItem.orderItemSourceEstablishmentID
        let nextDestinationID = destinationEstablishmentID ?? currentItem.orderItemDestinationEstablishmentID
        let resetCheckpoints = shouldResetChecklistState(for: statusID)

        guard currentItem.orderItemStatusID != statusID
            || currentItem.orderItemSourceEstablishmentID != nextSourceID
            || currentItem.orderItemDestinationEstablishmentID != nextDestinationID else {
            return
        }

        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }

            do {
                let updatedOrder = try await store.updateOrder(
                    accessToken: session.currentAccessToken,
                    orderID: order.id,
                    request: HomeOrderUpdateRequest(
                        orderEstablishmentID: order.orderEstablishmentID,
                        orderMethodID: order.orderMethodID,
                        orderSubMethod: order.orderSubMethod,
                        orderContactMethod: order.orderContactMethod,
                        orderSalesChannel: order.orderSalesChannel,
                        orderCustomer: order.orderCustomer,
                        orderInfo: order.orderInfo,
                        orderStatusID: order.orderStatusID,
                        items: order.items.map { item in
                            makeOrderItemRequest(
                                item: item,
                                statusID: item.id == itemID ? statusID : item.orderItemStatusID,
                                sourceEstablishmentID: item.id == itemID ? nextSourceID : item.orderItemSourceEstablishmentID,
                                destinationEstablishmentID: item.id == itemID ? nextDestinationID : item.orderItemDestinationEstablishmentID,
                                checkpointStarted: item.id == itemID && resetCheckpoints ? false : item.orderItemCheckpointStarted,
                                checkpointCompleted: item.id == itemID && resetCheckpoints ? false : item.orderItemCheckpointCompleted
                            )
                        }
                    )
                )
                self.order = updatedOrder
                self.comments = sortComments(updatedOrder.comments)
                markCommentsRead(updatedOrder.comments)
            } catch {
                errorMessage = orderChangeError(error)
            }
        }
    }

    private func sendComment() async {
        let trimmedText = commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return }

        // Режим редактирования: обновляем существующий комментарий на сервере,
        // сохраняя reply-префикс исходного сообщения.
        if let editTarget = commentEditTarget {
            let composedText = composedEditedCommentText(from: trimmedText, original: editTarget)
            commentDraft = ""
            commentEditTarget = nil
            do {
                let mentionedUserIDs = MentionEngine.mentionedUserIDs(in: composedText, participants: store.participants)
                let updated = try await store.updateOrderComment(accessToken: session.currentAccessToken, orderID: orderID, commentID: editTarget.id, text: composedText, mentionedUserIDs: mentionedUserIDs)
                replaceComment(localID: editTarget.id, with: updated)
            } catch {
                errorMessage = orderChangeError(error)
            }
            return
        }

        // Ответ на сообщение кодируем текстовым префиксом (как в основном чате):
        // «| Автор\n> цитата\nтело». Бэкенд про reply не знает.
        let composedText = composedCommentReplyText(from: trimmedText)
        commentReplyTarget = nil

        let localCommentID = nextLocalCommentID()
        let localComment = HomeOrderComment.makeLocalTextComment(
            id: localCommentID,
            orderID: orderID,
            text: composedText,
            user: currentUser,
            deliveryState: .pending
        )
        pendingCommentPayloads[localCommentID] = .text(composedText)
        mergeComment(localComment)
        requestCommentScrollToBottom()
        commentDraft = ""
        errorMessage = nil
        isSendingComment = false

        await finishSendingComment(localCommentID: localCommentID, payload: .text(composedText))
    }

    private func composedCommentReplyText(from text: String) -> String {
        guard let commentReplyTarget else { return text }
        return "| \(commentReplyTarget.displayName)\n> \(commentReplyTarget.replyReferenceText)\n\(text)"
    }

    private func startReplyToComment(_ comment: HomeOrderComment) {
        commentEditTarget = nil
        commentReplyTarget = comment
        closeCommentAttachmentMenu()
        isCommentFieldFocused = true
        requestCommentScrollToBottom()
    }

    private func startEditComment(_ comment: HomeOrderComment) {
        commentReplyTarget = nil
        commentEditTarget = comment
        commentDraft = comment.visibleText
        closeCommentAttachmentMenu()
        isCommentFieldFocused = true
        requestCommentScrollToBottom()
    }

    private func cancelCommentEdit() {
        commentEditTarget = nil
        commentDraft = ""
    }

    private func composedEditedCommentText(from text: String, original: HomeOrderComment) -> String {
        guard let reply = original.replyFragment else { return text }
        return "| \(reply.author)\n> \(reply.message)\n\(text)"
    }

    private func copyComment(_ comment: HomeOrderComment) {
        let text = comment.visibleText
        guard !text.isEmpty else { return }
        UIPasteboard.general.string = text
    }

    private func sortComments(_ comments: [HomeOrderComment]) -> [HomeOrderComment] {
        comments.sorted {
            switch ($0.parsedCreatedAt, $1.parsedCreatedAt) {
            case let (left?, right?) where left != right:
                return left < right
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                return $0.id < $1.id
            }
        }
    }

    private func markCommentsRead(_ comments: [HomeOrderComment]) {
        guard let userID = session.currentUser?.userID else { return }
        store.markOrderCommentsRead(orderID: orderID, comments: comments, userID: userID)
    }

    private func closeCommentAttachmentMenu() {
        withAnimation(.easeOut(duration: 0.16)) {
            isCommentAttachmentMenuPresented = false
        }
    }

    private func dismissCommentKeyboard() {
        isCommentFieldFocused = false
    }

    private func presentAttachmentAction(kind: String) {
        closeCommentAttachmentMenu()
        switch kind {
        case "Фото":
            isPhotoLibraryPresented = true
        case "Камера":
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                attachmentErrorMessage = "Камера на этом устройстве недоступна"
                return
            }
            isCameraPresented = true
        case "Файл":
            isFilePickerPresented = true
        default:
            store.presentMediaPlaceholder(kind: kind)
        }
    }

    private var currentUser: AuthUser {
        session.currentUser ?? AuthUser(
            userID: 0,
            userLogin: "",
            userAdmin: false,
            userActive: true,
            userFirstName: "",
            userSecondName: "",
            userProfilePhoto: nil,
            userAge: 0,
            userAddress: "",
            userVerifiedUserID: nil,
            userCreatedAt: nil,
            userEstablishmentRoles: nil,
            userSections: nil
        )
    }

    private func nextLocalCommentID() -> Int {
        min(-1, (comments.map(\.id).min() ?? 0) - 1)
    }

    private func mergeComment(_ comment: HomeOrderComment) {
        if let index = comments.firstIndex(where: { $0.id == comment.id }) {
            comments[index] = comment
        } else {
            comments.append(comment)
        }
        comments = sortComments(comments)
    }

    private func requestCommentScrollToBottom() {
        DispatchQueue.main.async {
            commentScrollRequest += 1
        }
    }

    private func replaceComment(localID: Int, with comment: HomeOrderComment) {
        comments.removeAll { $0.id == localID }
        pendingCommentPayloads.removeValue(forKey: localID)
        mergeComment(comment)
        markCommentsRead(comments)
        requestCommentScrollToBottom()
    }

    private func updateCommentState(commentID: Int, deliveryState: HomeMessageDeliveryState) {
        guard let index = comments.firstIndex(where: { $0.id == commentID }) else { return }
        comments[index].deliveryState = deliveryState
        comments = sortComments(comments)
    }

    private func handlePickedCommentAttachment(_ attachment: PickedChatAttachment) {
        Task {
            do {
                let localFileURL = try store.persistOrderCommentAttachmentToTemporaryURL(data: attachment.data, filename: attachment.filename)
                let localCommentID = nextLocalCommentID()
                let localAttachment = HomeOrderCommentAttachment.makeLocal(
                    id: localCommentID,
                    kind: attachment.attachmentKind,
                    filename: attachment.filename,
                    mimeType: attachment.mimeType,
                    sizeBytes: attachment.data.count,
                    localFileURL: localFileURL
                )
                let localComment = HomeOrderComment.makeLocalAttachmentComment(
                    id: localCommentID,
                    orderID: orderID,
                    attachment: localAttachment,
                    user: currentUser,
                    deliveryState: .pending
                )
                pendingCommentPayloads[localCommentID] = .attachment(attachment, localFileURL)
                mergeComment(localComment)
                requestCommentScrollToBottom()
                await finishSendingComment(localCommentID: localCommentID, payload: .attachment(attachment, localFileURL))
            } catch {
                attachmentErrorMessage = resolveActionError(error)
            }
        }
    }

    private func finishSendingComment(localCommentID: Int, payload: PendingOrderCommentPayload) async {
        do {
            let createdComment: HomeOrderComment
            switch payload {
            case let .text(text):
                let mentionedUserIDs = MentionEngine.mentionedUserIDs(in: text, participants: store.participants)
                createdComment = try await store.addOrderComment(accessToken: session.currentAccessToken, orderID: orderID, text: text, mentionedUserIDs: mentionedUserIDs)
            case let .attachment(attachment, _):
                let uploadedAttachment = try await store.uploadOrderCommentAttachment(
                    accessToken: session.currentAccessToken,
                    data: attachment.data,
                    filename: attachment.filename,
                    mimeType: attachment.mimeType,
                    attachmentKind: attachment.attachmentKind
                )
                createdComment = try await store.addOrderComment(
                    accessToken: session.currentAccessToken,
                    orderID: orderID,
                    text: nil,
                    attachments: [
                        HomeMessageAttachmentCreateRequest(
                            attachmentKind: uploadedAttachment.attachmentKind,
                            attachmentOriginalFilename: uploadedAttachment.attachmentOriginalFilename,
                            attachmentMimeType: uploadedAttachment.attachmentMimeType,
                            attachmentStorageKey: uploadedAttachment.attachmentStorageKey,
                            attachmentSizeBytes: uploadedAttachment.attachmentSizeBytes
                        )
                    ]
                )
            }
            replaceComment(localID: localCommentID, with: createdComment)
        } catch {
            updateCommentState(commentID: localCommentID, deliveryState: .failed)
            errorMessage = orderChangeError(error)
        }
    }

    private func retryFailedComment(_ comment: HomeOrderComment) {
        guard let payload = pendingCommentPayloads[comment.id] else { return }
        updateCommentState(commentID: comment.id, deliveryState: .pending)
        requestCommentScrollToBottom()
        Task {
            await finishSendingComment(localCommentID: comment.id, payload: payload)
        }
    }

    private func deleteComment(_ comment: HomeOrderComment) {
        if commentReplyTarget?.id == comment.id {
            commentReplyTarget = nil
        }
        if commentEditTarget?.id == comment.id {
            cancelCommentEdit()
        }

        // Неотправленные (локальные) сообщения просто убираем — на сервере их ещё нет.
        if comment.isLocalOnly {
            comments.removeAll { $0.id == comment.id }
            pendingCommentPayloads.removeValue(forKey: comment.id)
            return
        }

        // Отправленные удаляем на сервере (для всех), как в основном чате. Оптимистично
        // убираем из списка, при ошибке возвращаем обратно.
        comments.removeAll { $0.id == comment.id }
        Task {
            do {
                try await store.deleteOrderComment(accessToken: session.currentAccessToken, orderID: orderID, commentID: comment.id)
            } catch {
                mergeComment(comment)
                errorMessage = orderChangeError(error)
            }
        }
    }

    /// Столько же закреплённых принимает бэкенд (MAX_PINNED_ORDER_COMMENTS) — проверяем
    /// и на клиенте, чтобы отказ был мгновенным, без запроса.
    private static let maxPinnedComments = 3

    private func togglePinComment(_ comment: HomeOrderComment) {
        let shouldPin = !comment.isPinned
        if shouldPin, comments.filter(\.isPinned).count >= Self.maxPinnedComments {
            // Действие пришло из контекстного меню — инлайновую красную строку под
            // карточкой там не видно, поэтому говорим через общий оверлей-алерт.
            AppAlertCenter.shared.show(
                title: "Закреплено максимум",
                message: "В карточке заказа помещается не больше \(Self.maxPinnedComments) закреплённых сообщений. Открепите лишнее и попробуйте снова.",
                icon: "pin.slash.fill"
            )
            return
        }

        // Оптимистично: скрепка появляется сразу, при ошибке возвращаем как было.
        setCommentPinned(commentID: comment.id, pinned: shouldPin)
        Task {
            do {
                _ = try await store.setOrderCommentPinned(
                    accessToken: session.currentAccessToken,
                    orderID: orderID,
                    commentID: comment.id,
                    pinned: shouldPin
                )
            } catch {
                setCommentPinned(commentID: comment.id, pinned: !shouldPin)
                // 403 уедет в свой оверлей «нет прав», остальное (напр. лимит с сервера,
                // если закрепляли с двух устройств разом) — в тот же общий алерт.
                if let message = orderChangeError(error) {
                    AppAlertCenter.shared.show(
                        title: shouldPin ? "Не удалось закрепить" : "Не удалось открепить",
                        message: message
                    )
                }
            }
        }
    }

    private func setCommentPinned(commentID: Int, pinned: Bool) {
        guard let index = comments.firstIndex(where: { $0.id == commentID }) else { return }
        comments[index].pinned = pinned
    }

    private func openAttachment(_ attachment: HomeOrderCommentAttachment) {
        if attachment.isPhoto {
            activePhotoAttachment = attachment
            return
        }

        if let localURL = attachment.localFileURL {
            localFilePreview = LocalAttachmentPreview(url: localURL)
            return
        }

        Task {
            do {
                let localURL = try await store.downloadOrderCommentAttachmentToTemporaryURL(attachment)
                localFilePreview = LocalAttachmentPreview(url: localURL)
            } catch {
                attachmentErrorMessage = quietViewError(error)
            }
        }
    }

    private func makeOrderItemRequest(
        item: HomeOrderItem,
        statusID: Int?,
        sourceEstablishmentID: Int?,
        destinationEstablishmentID: Int?,
        checkpointStarted: Bool,
        checkpointCompleted: Bool
    ) -> HomeOrderItemCreateRequest {
        HomeOrderItemCreateRequest(
            productID: item.orderItemProductID,
            productArticle: item.orderItemArticle,
            productName: item.orderItemName,
            orderItemQuantity: item.orderItemQuantity,
            orderItemPrice: item.orderItemPrice,
            orderItemStatusID: statusID,
            orderItemNote: item.orderItemNote,
            orderItemSourceEstablishmentID: sourceEstablishmentID,
            orderItemDestinationEstablishmentID: destinationEstablishmentID,
            orderItemCurrencyID: item.orderItemCurrencyID,
            orderItemCheckpointStarted: checkpointStarted,
            orderItemCheckpointCompleted: checkpointCompleted
        )
    }

    private func shouldResetChecklistState(for statusID: Int?) -> Bool {
        guard let statusID else { return false }
        guard let status = orderItemStatuses.first(where: { $0.id == statusID }) else { return false }
        return ["Заказ поставщику", "Перемещение"].contains(status.statusStatus)
    }

    // MARK: - Задачи заказа

    /// Блок «Задачи» между «Параметрами» и СДЭК. Задачи общие: их видит каждый, кому
    /// виден заказ, и они же попадают в раздел «Заказы» тудулиста.
    @ViewBuilder
    private func todosBlock(order: HomeOrder) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Задачи").font(.system(size: 17, weight: .semibold, design: .rounded))
                if !order.todos.isEmpty {
                    Text("\(order.todos.count - openTodoCount(order))/\(order.todos.count)")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isSavingTodo {
                    ProgressView().controlSize(.small)
                }
            }

            ForEach(order.todos) { todo in
                orderTodoRow(todo)
            }

            Button {
                todoSheet = .create(orderID: order.id)
            } label: {
                Label("Создать задачу", systemImage: "checklist").font(.subheadline.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func openTodoCount(_ order: HomeOrder) -> Int {
        order.todos.filter { !$0.completed && !$0.archived }.count
    }

    @ViewBuilder
    private func orderTodoRow(_ todo: TodoItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                toggleTodoCompleted(todo)
            } label: {
                Image(systemName: todo.completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(todo.completed ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .disabled(isSavingTodo)

            VStack(alignment: .leading, spacing: 3) {
                Text(todo.title)
                    .font(.subheadline)
                    .strikethrough(todo.completed, color: .secondary)
                    .foregroundStyle(todo.completed ? Color.secondary : Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !todoSubtitle(todo).isEmpty {
                    Text(todoSubtitle(todo))
                        .font(.caption)
                        .foregroundStyle(todo.isDeadlineOverdue ? Color.red : Color.secondary)
                }
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture { todoSheet = .edit(todo) }
    }

    private func todoSubtitle(_ todo: TodoItem) -> String {
        var parts: [String] = []
        if let deadline = todo.deadlineMoment {
            parts.append("до \(TodoDay.shortTitle(for: deadline))")
        } else if let doMoment = todo.doMoment {
            parts.append(TodoDay.shortTitle(for: doMoment))
        }
        if !todo.assignees.isEmpty {
            parts.append(todo.assignees.map(\.shortName).joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }

    private func createTodo(_ draft: TodoItem, orderID: Int) {
        guard !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        runTodoTask { try await store.createOrderTodo(accessToken: session.currentAccessToken, orderID: orderID, draft: draft) }
    }

    private func toggleTodoCompleted(_ todo: TodoItem) {
        let completed = !todo.completed
        runTodoTask { try await store.setTodoCompleted(accessToken: session.currentAccessToken, todoID: todo.id, completed: completed) }
        guard completed else { return }

        // Правило одно на всё приложение: выполненная задача пару секунд ещё висит
        // зачёркнутой и уезжает в архив — неважно, закрыли её в тудулисте или здесь.
        // В карточке заказа она остаётся видна: архив прячет её только в тудулисте.
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let fresh = order?.todos.first(where: { $0.id == todo.id }), fresh.completed, !fresh.archived else { return }
            do {
                try await store.archiveTodo(accessToken: session.currentAccessToken, todoID: todo.id)
                await loadOrder()
            } catch {
                errorMessage = resolveActionError(error)
            }
        }
    }

    private func saveTodo(_ todo: TodoItem) {
        runTodoTask { try await store.saveTodo(accessToken: session.currentAccessToken, item: todo) }
    }

    private func deleteTodo(_ todo: TodoItem) {
        runTodoTask { try await store.deleteTodo(accessToken: session.currentAccessToken, todoID: todo.id) }
    }

    /// Любое изменение задачи меняет карточку заказа (в т.ч. бабл в СРМ) — после
    /// запроса перечитываем заказ.
    private func runTodoTask(_ operation: @escaping () async throws -> Void) {
        isSavingTodo = true
        Task {
            do {
                try await operation()
                await loadOrder()
            } catch {
                errorMessage = resolveActionError(error)
            }
            isSavingTodo = false
        }
    }

    private func isCdekOrder(_ order: HomeOrder) -> Bool {
        order.orderMethodName == "СДЭК" || order.orderSubMethod == "СДЭК"
    }

    @ViewBuilder
    private func cdekBlock(order: HomeOrder) -> some View {
        let c = cdekOverride ?? order.cdek
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Text("СДЭК").font(.system(size: 17, weight: .semibold, design: .rounded))
                if let c, c.hasWaybill, let track = c.trackNumber, !track.isEmpty {
                    Menu {
                        Button("Скопировать трек-номер") { copyTrack(track) }
                        Button("Скопировать ссылку") { copyTrack(cdekTrackingLink(track)) }
                    } label: {
                        Image(systemName: didCopyTrack ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(didCopyTrack ? Color.green : Color.accentColor)
                            .frame(width: 30, height: 30)
                            .background((didCopyTrack ? Color.green : Color.accentColor).opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Копировать трек-номер или ссылку")
                }
                Spacer()
            }
            if let c, c.hasWaybill {
                // Трек + иконка «Пересоздать» в одну строку. Пересоздание сбрасывает
                // накладную (спасает от «Некорректный заказ») и открывает форму заново.
                HStack(spacing: 8) {
                    if let track = c.trackNumber, !track.isEmpty {
                        Text("Трек-номер: \(track)").font(.subheadline)
                    } else {
                        Text("Трек-номер: создаётся…").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Button { cdekRecreateConfirm = true } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(cdekRecreating ? Color.secondary : Color.orange)
                            .frame(width: 28, height: 28)
                            .background((cdekRecreating ? Color.secondary : Color.orange).opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(cdekRecreating)
                    .accessibilityLabel("Пересоздать накладную")
                    Spacer()
                }
                if let st = c.status, !st.isEmpty {
                    Text("Статус: \(st)").font(.subheadline).foregroundStyle(.secondary)
                }
                // Статус обновляется автоматически (вебхук СДЭК + при открытии карточки).
            } else {
                Button { cdekSheetOrder = order } label: {
                    Label("Создать накладную", systemImage: "shippingbox").font(.subheadline.weight(.semibold))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func afterCdekWaybillCreated(_ c: HomeOrderCdek) {
        cdekOverride = c
        // Печать асинхронна: ~несколько секунд ждём трек И подтягиваем комментарии
        // (накладные-PDF от cdek_helper) в открытую карточку, не дожидаясь переоткрытия.
        Task {
            for _ in 0..<8 {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if let oid = order?.id,
                   let upd = try? await store.cdekWaybillStatus(accessToken: session.currentAccessToken, orderID: oid) {
                    cdekOverride = upd
                }
                await loadOrder()
            }
        }
    }

    private func recreateCdek(order: HomeOrder) {
        guard !cdekRecreating else { return }
        cdekRecreating = true
        Task {
            defer { cdekRecreating = false }
            if let upd = try? await store.deleteCdekWaybill(accessToken: session.currentAccessToken, orderID: order.id) {
                cdekOverride = upd
                await loadOrder()
                // Открываем форму пересоздания с сохранёнными данными.
                cdekSheetOrder = cachedOrderForSheet(order)
            }
        }
    }

    private func cachedOrderForSheet(_ fallback: HomeOrder) -> HomeOrder {
        order ?? fallback
    }

    /// Публичная страница отслеживания СДЭК по трек-номеру.
    private func cdekTrackingLink(_ track: String) -> String {
        "https://cdek.ru/m/order/\(track)"
    }

    private func copyTrack(_ value: String) {
        UIPasteboard.general.string = value
        didCopyTrack = true
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            await MainActor.run { didCopyTrack = false }
        }
    }

    private func infoRows(for order: HomeOrder) -> [BusinessDocumentInfoRowModel] {
        var rows = [
            BusinessDocumentInfoRowModel(title: "Точка", value: order.orderEstablishmentName ?? establishmentTitle(for: order.orderEstablishmentID)),
            BusinessDocumentInfoRowModel(title: "Клиент", value: order.orderCustomer),
            BusinessDocumentInfoRowModel(title: "Комментарий", value: normalizedValue(order.orderInfo)),
            BusinessDocumentInfoRowModel(title: "Метод", value: methodTitle(for: order))
        ]
        if let salesChannel = order.orderSalesChannel, !salesChannel.isEmpty {
            rows.append(BusinessDocumentInfoRowModel(title: "Канал", value: salesChannel))
        }
        if let contactMethod = order.orderContactMethod, !contactMethod.isEmpty {
            rows.append(BusinessDocumentInfoRowModel(title: "Способ связи", value: contactMethod))
        }
        rows.append(BusinessDocumentInfoRowModel(title: "Оплата", value: paymentValue(for: order)))
        rows.append(BusinessDocumentInfoRowModel(title: "Создана", value: formattedDate(order.orderCreatedAt)))
        if let owner = order.orderOwnerDisplayName {
            rows.append(BusinessDocumentInfoRowModel(title: "Кем создана", value: owner))
        }
        return rows
    }

    /// Строка «Оплата» в параметрах: когда и кто отметил (кнопка — в карточке СРМ).
    private func paymentValue(for order: HomeOrder) -> String {
        guard order.isPaid else { return "Не оплачено" }
        var parts = ["Оплачено"]
        if let paidAt = order.orderPaidAt, !paidAt.isEmpty {
            parts.append(formattedDate(paidAt))
        }
        if let paidBy = order.orderPaidByDisplayName {
            parts.append(paidBy)
        }
        return parts.joined(separator: " · ")
    }

    private func methodTitle(for order: HomeOrder) -> String {
        // Способ может быть не выбран (заказ с сайта) — показываем прочерк, как у
        // любого незаполненного параметра, а не подставляем что-то своё.
        guard order.orderMethodID != nil || order.orderMethodName != nil else { return "-" }
        let baseTitle = order.orderMethodName ?? store.referenceData.orderMethods.first(where: { $0.id == order.orderMethodID })?.orderMethodName ?? "Метод"
        guard let orderSubMethod = order.orderSubMethod, !orderSubMethod.isEmpty else {
            return baseTitle
        }
        return "\(baseTitle) / \(orderSubMethod)"
    }

    private func establishmentTitle(for id: Int) -> String {
        store.referenceData.establishments.first(where: { $0.id == id })?.establishmentName ?? "Точка"
    }

    private func currencyTitle(for currencyID: Int?) -> String {
        guard let currency = store.referenceData.currencies.first(where: { $0.id == currencyID }) else {
            return "USD"
        }
        if let currencySign = currency.currencySign, !currencySign.isEmpty {
            return currencySign
        }
        return currency.currencyName
    }

    private func orderItemStatusTitle(for item: HomeOrderItem) -> String {
        if let title = item.orderItemStatus, !title.isEmpty {
            return title
        }
        return "Статус"
    }

    private func orderItemStatusColor(for item: HomeOrderItem) -> Color {
        BusinessDocumentColors.statusColor(item.orderItemStatusColor)
    }

    private func normalizedValue(_ value: String?) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "-" : trimmed
    }

    private func formattedDate(_ rawValue: String?) -> String {
        guard let date = HomeMessageDateParser.parse(rawValue) else {
            return rawValue ?? "-"
        }
        return BusinessDocumentFormatters.dateTime.string(from: date)
    }
}

private struct OrderDocumentItemsSection: View {
    let title: String
    let items: [OrderDocumentItemViewModel]
    let isSaving: Bool
    let onSelectStatus: (Int, Int) -> Void
    /// Удержание на бабле статуса — статус для всех товаров заказа (подтверждение выше).
    let onRequestBulkStatus: (Int) -> Void

    @State private var didCopy = false

    // Итоги, сгруппированные по валюте (в заказе позиции могут быть в разных валютах),
    // в порядке первого появления валюты в списке.
    private var totalsByCurrency: [(currency: String, total: Double)] {
        var totals: [String: Double] = [:]
        var order: [String] = []
        for item in items {
            guard let lineTotal = item.lineTotal else { continue }
            if totals[item.currencyTitle] == nil { order.append(item.currencyTitle) }
            totals[item.currencyTitle, default: 0] += lineTotal
        }
        return order.compactMap { currency in
            totals[currency].map { (currency, $0) }
        }
    }

    private var totalSummaryText: String {
        totalsByCurrency
            .map { "\(AppAmount.grouped(formatOrderAmount($0.total))) \($0.currency)" }
            .joined(separator: " + ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                if !items.isEmpty {
                    Menu {
                        Button("Скопировать номенклатуру") { copyItems(withPrice: false) }
                        Button("Скопировать с кол-вом и ценой") { copyItems(withPrice: true) }
                    } label: {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(didCopy ? Color.green : Color.accentColor)
                            .frame(width: 30, height: 30)
                            .background((didCopy ? Color.green : Color.accentColor).opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Копировать позиции")
                }

                Spacer()
            }

            if items.isEmpty {
                Text("Позиции отсутствуют")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center, spacing: 10) {
                            // Тот же контрол, что в «Все заказы»: тап — статус позиции,
                            // удержание — статус всех товаров заказа.
                            CRMOrderItemStatusControl(
                                title: item.statusTitle,
                                color: item.statusColor,
                                statuses: item.statuses,
                                bulkStatuses: CRMOrderItemStatusControl.bulkOptions(from: item.statuses),
                                selectedStatusID: item.selectedStatusID,
                                isDisabled: isSaving,
                                onSelect: { statusID in
                                    onSelectStatus(item.id, statusID)
                                },
                                onRequestBulkStatus: onRequestBulkStatus
                            )

                            Text(item.name)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))

                            Spacer()
                        }

                        HStack(spacing: 8) {
                            OrderCompactMetricView(title: "Кол-во", value: item.quantity)
                            OrderCompactMetricView(title: "Цена", value: AppAmount.grouped(item.price))
                            OrderCompactMetricView(title: "Валюта", value: item.currencyTitle)
                            OrderCompactMetricView(
                                title: "Сумма",
                                value: item.lineTotal.map { "\(AppAmount.grouped(formatOrderAmount($0))) \(item.currencyTitle)" } ?? "—"
                            )
                        }
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 12)
                    .padding(.trailing, 12)
                    .padding(.leading, 6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color(uiColor: .separator).opacity(0.35), lineWidth: 1)
                    )
                }

                if !totalsByCurrency.isEmpty {
                    Divider()
                        .padding(.vertical, 2)

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Spacer()
                        Text("Итого")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                        Text(totalSummaryText)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func copyItems(withPrice: Bool) {
        var lines = items.map { item -> String in
            if withPrice {
                let priceText = item.priceValue.map { formatOrderAmount($0) } ?? item.price
                return "\(item.quantityValue) шт. *  \(item.name) *  \(priceText) \(item.currencyTitle)"
            }
            return "\(item.quantityValue) шт. *  \(item.name)"
        }
        if withPrice && !totalsByCurrency.isEmpty {
            lines.append("")
            lines.append("Итого: \(totalSummaryText)")
        }
        UIPasteboard.general.string = lines.joined(separator: "\n")

        didCopy = true
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            await MainActor.run { didCopy = false }
        }
    }
}
