import SwiftUI
import UIKit

struct CRMDocumentsListView: View {
    @EnvironmentObject private var session: AppSession

    let messages: [HomeMessage]
    let referenceData: HomeReferenceDataResponse
    let isLoading: Bool
    /// Первый вход: свежие документы уже есть, старые ещё догружаются в фоне.
    var isLoadingHistory: Bool = false
    let errorMessage: String?
    let updatingDocumentKey: String?
    @Binding var selectedSection: CRMSection
    /// Разделы СРМ, доступные пользователю по правам (гейтинг вкладок). Пустой список
    /// трактуем как «все» (сейф-нет, чтобы не оставить экран без вкладок).
    let allowedSections: [CRMSection]
    /// Непрочитанные сообщения чата заказа — для бабла у номера заказа (красный,
    /// пока есть непрочитанные, дальше серый). Ревизия нужна, чтобы бабл гас сразу
    /// после прочтения, без перезагрузки списка.
    var unreadCommentsCount: (HomeOrder) -> Int = { _ in 0 }
    var commentReadRevision: Int = 0
    /// Задачи — отдельный раздел приложения: без доступа к нему бабл не показываем.
    var showsTodoBadge: Bool = true
    let onOpenDocument: (String, Int) -> Void
    let onSelectOrderStatus: (HomeOrder, Int) -> Void
    let onSelectOrderItemStatus: (HomeOrder, Int, Int, Int?, Int?, String?) -> Void
    let onCollectShipmentItem: (HomeOrder, Int) -> Void
    /// «Упаковать все» из удержания на кнопке сборки.
    var onCollectAllShipmentItems: (HomeOrder) -> Void = { _ in }
    /// Массовая смена статуса всех товаров заказа — из удержания на бабле статуса
    /// товара в «Все заказы» (аналог «Упаковать все», но для любого статуса).
    var onSelectAllOrderItemsStatus: (HomeOrder, Int) -> Void = { _, _ in }
    /// Финал заказа: «Выполнен» + все неотменённые товары «Отгружено».
    let onCompleteOrder: (HomeOrder) -> Void
    /// Отметить заказ оплаченным / снять отметку (подтверждение уже показано).
    let onToggleOrderPayment: (HomeOrder, Bool) -> Void
    let onUpdateOrderItemNote: (HomeOrder, Int, String?) -> Void
    /// Удержание карточки в «Товарах»: разложить позицию по штукам и записать
    /// обратно в заказ уже сгруппированные строки.
    var onSplitOrderItem: (HomeOrder, Int, [CRMOrderItemSplitPiece]) -> Void = { _, _, _ in }
    let onSearchSupplierContacts: (String) async -> [HomeContact]
    let onSelectInventoryStatus: (HomeInventory, Int) -> Void
    let onSelectProductRegistrationStatus: (HomeProductRegistration, Int) -> Void

    @State private var movementSelection: CRMMovementSelection?
    @State private var supplierSelection: CRMSupplierSelection?
    @State private var shipmentCompletionConfirmation: CRMShipmentOrderCompletionConfirmation?
    @State private var orderCompletionConfirmation: CRMOrderCompletionConfirmation?
    @State private var paymentConfirmation: CRMOrderPaymentConfirmation?
    @State private var bulkItemStatusConfirmation: CRMBulkItemStatusConfirmation?
    @State private var productSplit: CRMOrderProductEntry?
    @State private var supplierQuery = ""
    @State private var supplierResults: [HomeContact] = []
    @State private var isSearchingSuppliers = false
    @State private var isWordSearchOpen = false
    @State private var wordQuery = ""
    @State private var wordMatches: [CRMWordMatch] = []
    @State private var wordMatchIndex = 0
    @State private var wordScrollToken = 0
    /// Заказы, чья карточка уже построена: к слову внутри можно прокрутить сразу.
    @State private var loadedOrderIDs: Set<Int> = []
    @FocusState private var searchFocus: CRMListSearchFocus?

    var body: some View {
        ZStack {
            // «Финансы» — свой экран (итоги, фильтр периода, ввод закупки) вместо
            // общего поиска и списка заказов; меню разделов снизу — то же.
            Group {
                if selectedSection == .finance {
                    CRMFinanceView()
                } else {
                    crmDocumentList
                }
            }
            .blur(radius: productSplit == nil ? 0 : 18)
            .scaleEffect(productSplit == nil ? 1 : 0.985)
            .allowsHitTesting(productSplit == nil)

            if let movementSelection {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        self.movementSelection = nil
                    }

                CRMMovementRouteSheet(
                    establishments: referenceData.establishments,
                    initialSourceEstablishmentID: movementSelection.sourceEstablishmentID,
                    initialDestinationEstablishmentID: movementSelection.destinationEstablishmentID,
                    onClose: {
                        self.movementSelection = nil
                    },
                    onConfirm: { sourceID, destinationID in
                        onSelectOrderItemStatus(
                            movementSelection.order,
                            movementSelection.itemID,
                            movementSelection.statusID,
                            sourceID,
                            destinationID,
                            nil
                        )
                        self.movementSelection = nil
                    }
                )
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

            if let supplierSelection {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        dismissSupplierSelection()
                    }

                CRMSupplierSelectionSheet(
                    query: $supplierQuery,
                    results: supplierResults,
                    isSearching: isSearchingSuppliers,
                    onQueryChange: handleSupplierQueryChange,
                    onClose: {
                        dismissSupplierSelection()
                    },
                    onClear: {
                        clearSupplierQuery()
                    },
                    onSelectContact: { contact in
                        applySupplierContact(contact)
                    },
                    onCreateContact: {
                        let normalizedSupplier = supplierQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !normalizedSupplier.isEmpty else { return }
                        onSelectOrderItemStatus(
                            supplierSelection.order,
                            supplierSelection.itemID,
                            supplierSelection.statusID,
                            nil,
                            nil,
                            normalizedSupplier
                        )
                        dismissSupplierSelection()
                    },
                    onConfirm: {
                        let normalizedSupplier = supplierQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSelectOrderItemStatus(
                            supplierSelection.order,
                            supplierSelection.itemID,
                            supplierSelection.statusID,
                            nil,
                            nil,
                            normalizedSupplier.isEmpty ? nil : normalizedSupplier
                        )
                        dismissSupplierSelection()
                    },
                    onSkip: {
                        onSelectOrderItemStatus(
                            supplierSelection.order,
                            supplierSelection.itemID,
                            supplierSelection.statusID,
                            nil,
                            nil,
                            nil
                        )
                        dismissSupplierSelection()
                    }
                )
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

            // Меню закреплено внизу. Клавиатура сдвигает весь CRM-блок вверх; компенсируем
            // сдвиг меню ровно на текущую вставку клавиатуры (geo.safeAreaInsets.bottom).
            // Это та же системная величина, что двигает блок, в той же анимации —
            // поэтому без рассинхрона и без «всплывания».
            GeometryReader { geo in
                CRMSectionBar(selection: $selectedSection, sections: visibleSections)
                    .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
                    .padding(.top, 10)
                    .padding(.bottom, max(AppTheme.PageLayout.bottomPadding - 8, 8) + 15)
                    .background(AppTheme.background.opacity(0.96))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .offset(y: geo.safeAreaInsets.bottom)
            }
            .blur(radius: productSplit == nil ? 0 : 18)
            .allowsHitTesting(productSplit == nil)

            // Подтверждение оплаты — последним в ZStack, чтобы затемнение легло и на
            // меню разделов, а не только на список.
            if let paymentConfirmation {
                AppConfirmCard(
                    title: paymentConfirmation.isPaid ? "Отменить оплату?" : "Подтвердите оплату",
                    message: paymentConfirmation.isPaid
                        ? "Снять с заказа №\(paymentConfirmation.order.id) отметку «Оплачено»?"
                        : "Отметить заказ №\(paymentConfirmation.order.id) как оплаченный?",
                    buttons: [
                        AppConfirmButton(
                            label: paymentConfirmation.isPaid ? "Отменить оплату" : "Оплачено",
                            style: paymentConfirmation.isPaid ? .destructive : .primary
                        ) {
                            self.paymentConfirmation = nil
                            onToggleOrderPayment(paymentConfirmation.order, !paymentConfirmation.isPaid)
                        },
                        AppConfirmButton(label: "Отмена", style: .cancel) {
                            self.paymentConfirmation = nil
                        },
                    ]
                )
                .transition(.opacity)
            }

            // Выполнение заказа «мимо сборки»: перечисляем, что именно изменится,
            // — действие затрагивает и заказ, и все его позиции разом.
            if let orderCompletionConfirmation {
                AppConfirmCard(
                    title: "Выполнить заказ?",
                    message: completionMessage(for: orderCompletionConfirmation.order),
                    buttons: [
                        AppConfirmButton(label: "Выполнить", style: .primary) {
                            self.orderCompletionConfirmation = nil
                            onCompleteOrder(orderCompletionConfirmation.order)
                        },
                        AppConfirmButton(label: "Отмена", style: .cancel) {
                            self.orderCompletionConfirmation = nil
                        },
                    ]
                )
                .transition(.opacity)
            }

            // Массовая смена статуса всех товаров — из удержания на бабле статуса
            // в «Все заказы». Явное предупреждение: действие задевает все позиции разом.
            if let bulkItemStatusConfirmation {
                AppConfirmCard(
                    title: "Изменить статус всех товаров?",
                    message: "Текущее действие изменит статус всех товаров заказа №\(bulkItemStatusConfirmation.order.id) на «\(bulkItemStatusConfirmation.statusTitle)».",
                    buttons: [
                        AppConfirmButton(label: "Изменить", style: .primary) {
                            let confirmation = bulkItemStatusConfirmation
                            self.bulkItemStatusConfirmation = nil
                            onSelectAllOrderItemsStatus(confirmation.order, confirmation.statusID)
                        },
                        AppConfirmButton(label: "Отмена", style: .cancel) {
                            self.bulkItemStatusConfirmation = nil
                        },
                    ]
                )
                .transition(.opacity)
            }

            productSplitOverlay
        }
        .animation(.easeInOut(duration: 0.18), value: paymentConfirmation?.id)
        .animation(.easeInOut(duration: 0.18), value: orderCompletionConfirmation?.id)
        .animation(.easeInOut(duration: 0.18), value: bulkItemStatusConfirmation?.id)
        .animation(.spring(response: 0.26, dampingFraction: 0.88), value: productSplit?.id)
        .onChange(of: selectedSection) { _, section in
            if section != .products { productSplit = nil }
            if section == .finance {
                closeWordSearch()
            } else if isWordSearchOpen {
                rebuildWordMatches(scrollToFirst: true)
            }
        }
        .onChange(of: wordQuery) { _, _ in
            rebuildWordMatches(scrollToFirst: true)
        }
        .onChange(of: messages) { _, _ in
            guard isWordSearchOpen else { return }
            rebuildWordMatches(scrollToFirst: false)
        }
        .alert(item: $shipmentCompletionConfirmation) { confirmation in
            Alert(
                title: Text("Подтвердите выполнение"),
                message: Text("Отметить заказ как выполненный?"),
                primaryButton: .default(Text("Подтвердить"), action: {
                    onCompleteOrder(confirmation.order)
                    shipmentCompletionConfirmation = nil
                }),
                secondaryButton: .cancel(Text("Отмена"), action: {
                    shipmentCompletionConfirmation = nil
                })
            )
        }
        // Если выбранная вкладка недоступна по правам — переводим на первую доступную.
        .onAppear { snapSelectionIfNeeded() }
        .onChange(of: allowedSections) { _, _ in snapSelectionIfNeeded() }
    }

    /// Доступные вкладки; пустой список означает «все» (сейф-нет).
    private var visibleSections: [CRMSection] {
        allowedSections.isEmpty ? CRMSection.allCases : allowedSections
    }

    private func snapSelectionIfNeeded() {
        let visible = visibleSections
        if !visible.contains(selectedSection), let first = visible.first {
            selectedSection = first
        }
    }

    private var crmSearchField: some View {
        HStack(spacing: 8) {
            Button(action: openWordSearch) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isWordSearchOpen ? Color.white : Color.white.opacity(0.78))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Поиск по словам")

            TextField(
                "",
                text: $session.crmSearchQuery,
                prompt: Text("Товар, заказ, точка, клиент")
                    .foregroundStyle(Color.white.opacity(0.82))
            )
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white)
                .submitLabel(.search)
                .focused($searchFocus, equals: .list)
                .onSubmit { searchFocus = nil }

            if !session.crmSearchQuery.isEmpty {
                Button {
                    // Крестик: чистим текст и заодно убираем клавиатуру.
                    session.crmSearchQuery = ""
                    searchFocus = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.78))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Color.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .stroke(Color.white.opacity(0.82), lineWidth: 1)
        )
    }

    private var displayedOrders: [HomeOrder] {
        switch selectedSection {
        case .orders:
            return orderMessages.compactMap(\.order)
        case .shipments:
            return orderMessages.compactMap(\.order).filter(isShipmentOrder)
        case .products, .finance:
            return []
        }
    }

    private var orderMessages: [HomeMessage] {
        messages.filter { $0.order != nil }
    }

    private var productEntries: [CRMOrderProductEntry] {
        orderMessages.compactMap(\.order)
            .flatMap { order in
                order.items.map { item in
                    CRMOrderProductEntry(order: order, item: item)
                }
            }
            .filter { entry in
                visibleProductStatuses.contains(normalizedOrderItemStatusTitle(for: entry).lowercased())
            }
            .sorted { lhs, rhs in
                let lhsPriority = orderItemStatusPriority(for: lhs)
                let rhsPriority = orderItemStatusPriority(for: rhs)
                if lhsPriority != rhsPriority {
                    return lhsPriority < rhsPriority
                }
                // Внутри группы статуса — по дате добавления товара: order_item_id
                // сквозной инкремент, поэтому самый свежий товар оказывается вверху
                // независимо от возраста заказа, в который он добавлен.
                return lhs.item.id > rhs.item.id
            }
    }

    private var currentSectionIsEmpty: Bool {
        switch selectedSection {
        case .orders, .shipments:
            return displayedOrders.isEmpty
        case .products:
            return productEntries.isEmpty
        case .finance:
            return false
        }
    }

    private var emptyStateTitle: String {
        switch selectedSection {
        case .orders:
            return "По текущему фильтру заказы не найдены"
        case .products:
            return "По текущему фильтру товары не найдены"
        case .shipments:
            return "Нет заказов в статусах На сборку или Собран"
        case .finance:
            return ""
        }
    }

    /// Что именно произойдёт: позиции в «Отгружено», отменённые — нетронутыми,
    /// плюс напоминание про неоплаченный заказ (частый повод не закрывать).
    private func completionMessage(for order: HomeOrder) -> String {
        let cancelled = order.items.filter { isCancelledOrderItem($0) }
        let active = order.items.count - cancelled.count

        var lines = ["Заказ №\(order.id) перейдёт в «Выполнен», сборка пропускается."]
        if active > 0 {
            lines.append("Позиций в «Отгружено»: \(active).")
        }
        if !cancelled.isEmpty {
            lines.append("Отменённые позиции (\(cancelled.count)) останутся как есть.")
        }
        if !order.isPaid {
            lines.append("Заказ не оплачен.")
        }
        return lines.joined(separator: "\n")
    }

    private func isCancelledOrderItem(_ item: HomeOrderItem) -> Bool {
        ["Отменен", "Не будет"].contains(orderItemStatusTitle(for: item))
    }

    private func orderItemStatusTitle(for item: HomeOrderItem) -> String {
        if let status = item.orderItemStatus?.trimmingCharacters(in: .whitespacesAndNewlines), !status.isEmpty {
            return status
        }
        return orderItemStatuses.first(where: { $0.id == item.orderItemStatusID })?.statusStatus ?? ""
    }

    /// Право на «Выполнить заказ» из «Все заказы» = право на раздел «Отгрузки»
    /// (`app_shipments`): закрывать заказ может тот, кто и так закрывает отгрузки.
    /// Отдельного ключа в правах пока нет — не хотим менять бэкенд ради одной кнопки.
    private var canCompleteOrders: Bool {
        allowedSections.isEmpty || allowedSections.contains(.shipments)
    }

    private var orderItemStatuses: [HomeStatus] {
        referenceData.statuses.filter { $0.statusType == "order_products" }
    }

    private var visibleProductStatuses: Set<String> {
        ["не обработан", "перемещение", "заказ поставщику", "заказано", "собрано"]
    }

    // Набор статусов — статикой: функция зовётся на каждый заказ при каждом проходе
    // тела (а их сотни), литерал массива аллоцировался бы каждый раз.
    private static let shipmentOrderStatuses: Set<String> = ["На сборку", "Собран"]

    private func isShipmentOrder(_ order: HomeOrder) -> Bool {
        guard let title = normalizedOrderStatusTitle(for: order) else { return false }
        return Self.shipmentOrderStatuses.contains(title)
    }

    private func normalizedOrderStatusTitle(for order: HomeOrder) -> String? {
        if let status = order.orderStatus, !status.isEmpty {
            // Тримим только если реально есть что тримить — иначе лишняя строка на заказ.
            let needsTrim = status.first?.isWhitespace == true || status.last?.isWhitespace == true
            let normalized = needsTrim ? status.trimmingCharacters(in: .whitespacesAndNewlines) : status
            if !normalized.isEmpty { return normalized }
        }
        return referenceData.statuses.first(where: { $0.id == order.orderStatusID })?.statusStatus
    }

    private func normalizedOrderItemStatusTitle(for entry: CRMOrderProductEntry) -> String {
        if let status = entry.item.orderItemStatus?.trimmingCharacters(in: .whitespacesAndNewlines), !status.isEmpty {
            return status
        }
        return orderItemStatuses.first(where: { $0.id == entry.item.orderItemStatusID })?.statusStatus ?? ""
    }

    private func orderItemStatusPriority(for entry: CRMOrderProductEntry) -> Int {
        switch normalizedOrderItemStatusTitle(for: entry).lowercased() {
        case "не обработан":
            return 0
        case "заказ поставщику":
            return 1
        case "заказано":
            return 2
        case "перемещение":
            return 3
        // «Собрано» — уже отработанная позиция, держим её в самом низу списка.
        case "собрано":
            return 4
        default:
            return 5
        }
    }

    private func currencyTitle(for currencyID: Int?) -> String {
        guard let currency = referenceData.currencies.first(where: { $0.id == currencyID }) else {
            return "USD"
        }
        if let sign = currency.currencySign, !sign.isEmpty {
            return sign
        }
        return currency.currencyName
    }

    private func documentKey(kind: String, id: Int) -> String {
        "\(kind):\(id)"
    }

    private var wordFindContext: CRMWordFindContext {
        guard isWordSearchOpen, wordMatches.indices.contains(wordMatchIndex) else {
            return CRMWordFindContext(query: isWordSearchOpen ? wordQuery : "")
        }
        let match = wordMatches[wordMatchIndex]
        return CRMWordFindContext(
            query: wordQuery,
            activeMarkID: match.markID,
            activeOccurrence: match.occurrence
        )
    }

    private var wordSearchBar: some View {
        HStack(spacing: 2) {
            TextField(
                "",
                text: $wordQuery,
                prompt: Text("Поиск по словам").foregroundStyle(Color.white.opacity(0.82))
            )
            .textFieldStyle(.plain)
            .padding(.leading, 4)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(Color.white)
            .tint(Color.white)
            .submitLabel(.search)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($searchFocus, equals: .words)
            .onSubmit { stepWordMatch(1) }

            if !wordQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(wordMatches.isEmpty ? "0" : "\(wordMatchIndex + 1)/\(wordMatches.count)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(wordMatches.isEmpty ? 0.4 : 0.72))
                    .monospacedDigit()
                    .padding(.trailing, 2)
            }

            wordStepButton(systemName: "chevron.up", label: "Предыдущее", enabled: !wordMatches.isEmpty) {
                stepWordMatch(-1)
            }
            wordStepButton(systemName: "chevron.down", label: "Следующее", enabled: !wordMatches.isEmpty) {
                stepWordMatch(1)
            }
            Button(action: closeWordSearch) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.9))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Закрыть поиск по словам")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: 36)
        .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.82), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
    }

    private func wordStepButton(systemName: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white.opacity(enabled ? 0.92 : 0.28))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var crmDocumentList: some View {
        VStack(spacing: 6) {
            crmSearchField
                .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
                .padding(.top, 8)

            ZStack(alignment: .top) {
                crmScrollList
                if isWordSearchOpen {
                    wordSearchBar
                        .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
                        .padding(.top, 2)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(2)
                }
            }
        }
        .environment(\.crmWordFind, wordFindContext)
        .onChange(of: session.chatFilterState.displayMode) { _, newMode in
            if newMode != .crm {
                searchFocus = nil
                closeWordSearch()
            }
        }
    }

    private var crmScrollList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if isLoadingHistory {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small).tint(.white)
                            Text("Загружаем историю — старые заказы появятся ниже")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(AppTheme.mutedText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.red.opacity(0.92))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    if isLoading && messages.isEmpty {
                        Text("Загружаем CRM...")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AppTheme.mutedText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if currentSectionIsEmpty {
                        Text(emptyStateTitle)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(AppTheme.mutedText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    } else {
                        crmDocumentRows
                    }
                }
                .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
                .padding(.top, 8)
                // Резерв снизу под закреплённое меню разделов (оно — оверлей, не в потоке).
                .padding(.bottom, 96)
            }
            // Небольшой запас снизу, чтобы поле «Заметка» поднималось чуть выше
            // клавиатуры, а не упиралось в неё.
            .contentMargins(.bottom, 16, for: .scrollContent)
            .scrollDismissesKeyboard(.immediately)
            .simultaneousGesture(TapGesture().onEnded { searchFocus = nil })
            .onChange(of: wordScrollToken) { _, _ in
                guard wordMatches.indices.contains(wordMatchIndex) else { return }
                revealWordMatch(wordMatches[wordMatchIndex], proxy: proxy)
            }
        }
    }

    @ViewBuilder
    private var crmDocumentRows: some View {
        if selectedSection == .products {
            ForEach(productEntries) { entry in
                CRMOrderProductRow(
                    entry: entry,
                    itemStatuses: orderItemStatuses,
                    currencyTitleProvider: currencyTitle(for:),
                    isSaving: updatingDocumentKey == documentKey(kind: "order", id: entry.order.id),
                    onOpen: {
                        onOpenDocument("order", entry.order.id)
                    },
                    onSelectStatus: { statusID in
                        handleOrderItemStatusSelection(order: entry.order, itemID: entry.item.id, statusID: statusID, promptForSupplier: true)
                    },
                    onUpdateNote: { note in
                        onUpdateOrderItemNote(entry.order, entry.item.id, note)
                    },
                    onLongPress: {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        searchFocus = nil
                        productSplit = entry
                    }
                )
                .environment(\.colorScheme, .light)
            }
        } else {
            ForEach(displayedOrders) { order in
                orderCardView(for: order)
                    .id(CRMWordFind.cardID(order.id))
                    .onAppear { loadedOrderIDs.insert(order.id) }
                    .onDisappear { loadedOrderIDs.remove(order.id) }
            }
        }
    }

    @ViewBuilder
    private var productSplitOverlay: some View {
        if let productSplit {
            CRMProductSplitOverlay(
                entry: productSplit,
                statuses: orderItemStatuses,
                establishments: referenceData.establishments,
                currencyTitle: currencyTitle(for:),
                onSearchSuppliers: onSearchSupplierContacts,
                onCancel: { self.productSplit = nil },
                onApply: { pieces in
                    let order = productSplit.order
                    let itemID = productSplit.item.id
                    self.productSplit = nil
                    onSplitOrderItem(order, itemID, pieces)
                }
            )
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
            .zIndex(30)
        }
    }

    /// Вынесено из ForEach отдельной функцией — инлайн-вызов с таким числом
    /// closure-параметров укладывал тайпчекер по таймауту.
    @ViewBuilder
    private func orderCardView(for order: HomeOrder) -> some View {
        CRMOrderCardView(
            order: order,
            isShipmentMode: selectedSection == .shipments,
            unreadCommentsCount: unreadCommentsCount(order),
            commentReadRevision: commentReadRevision,
            showsTodoBadge: showsTodoBadge,
            orderMethods: referenceData.orderMethods,
            itemStatuses: orderItemStatuses,
            // «Собран»/«Выполнен» ставит только флоу отгрузки — убираем
            // из ручного селекта, текущий статус заказа оставляем.
            statuses: referenceData.statuses.filter {
                $0.statusType == "orders"
                    && (!["Собран", "Выполнен"].contains($0.statusStatus) || $0.id == order.orderStatusID)
            },
            currencyTitleProvider: currencyTitle(for:),
            isSaving: updatingDocumentKey == documentKey(kind: "order", id: order.id),
            onOpen: {
                onOpenDocument("order", order.id)
            },
            onSelectStatus: { statusID in
                onSelectOrderStatus(order, statusID)
            },
            onSelectItemStatus: { itemID, statusID in
                handleOrderItemStatusSelection(order: order, itemID: itemID, statusID: statusID, promptForSupplier: true)
            },
            onCollectShipmentItem: { itemID in
                onCollectShipmentItem(order, itemID)
            },
            onCollectAllShipmentItems: {
                onCollectAllShipmentItems(order)
            },
            onRequestBulkItemStatus: { statusID in
                let title = orderItemStatuses.first(where: { $0.id == statusID })?.statusStatus ?? "Статус"
                bulkItemStatusConfirmation = CRMBulkItemStatusConfirmation(order: order, statusID: statusID, statusTitle: title)
            },
            canCompleteOrder: canCompleteOrders,
            onCompleteOrder: {
                if selectedSection == .shipments {
                    shipmentCompletionConfirmation = CRMShipmentOrderCompletionConfirmation(order: order)
                } else {
                    orderCompletionConfirmation = CRMOrderCompletionConfirmation(order: order)
                }
            },
            onTogglePayment: {
                paymentConfirmation = CRMOrderPaymentConfirmation(order: order)
            }
        )
        .environment(\.colorScheme, .light)
    }

    private func handleOrderItemStatusSelection(order: HomeOrder, itemID: Int, statusID: Int, promptForSupplier: Bool = false) {
        guard let item = order.items.first(where: { $0.id == itemID }) else { return }
        guard let status = orderItemStatuses.first(where: { $0.id == statusID }) else {
            onSelectOrderItemStatus(order, itemID, statusID, nil, nil, nil)
            return
        }

        if status.statusStatus == "Перемещение" {
            movementSelection = CRMMovementSelection(
                order: order,
                itemID: itemID,
                statusID: statusID,
                sourceEstablishmentID: item.orderItemSourceEstablishmentID,
                destinationEstablishmentID: item.orderItemDestinationEstablishmentID
            )
            return
        }

        if promptForSupplier && status.statusStatus == "Заказ поставщику" {
            supplierSelection = CRMSupplierSelection(order: order, itemID: itemID, statusID: statusID)
            supplierQuery = item.orderItemSupplier ?? ""
            supplierResults = []
            isSearchingSuppliers = true
            handleSupplierQueryChange(supplierQuery)
            return
        }

        onSelectOrderItemStatus(order, itemID, statusID, nil, nil, nil)
    }

    private func dismissSupplierSelection() {
        supplierSelection = nil
        supplierResults = []
        isSearchingSuppliers = false
    }

    private func clearSupplierQuery() {
        supplierQuery = ""
        handleSupplierQueryChange("")
    }

    private func applySupplierContact(_ contact: HomeContact) {
        let normalizedSupplier = contact.contactName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedSupplier.isEmpty, let supplierSelection else { return }

        supplierQuery = normalizedSupplier
        onSelectOrderItemStatus(
            supplierSelection.order,
            supplierSelection.itemID,
            supplierSelection.statusID,
            nil,
            nil,
            normalizedSupplier
        )
        dismissSupplierSelection()
    }

    private func handleSupplierQueryChange(_ query: String) {
        guard supplierSelection != nil else { return }

        isSearchingSuppliers = true
        let expectedQuery = query

        Task {
            let results = await onSearchSupplierContacts(expectedQuery)
            guard supplierSelection != nil, supplierQuery == expectedQuery else { return }
            supplierResults = results
            isSearchingSuppliers = false
        }
    }

    private func openWordSearch() {
        if !isWordSearchOpen {
            withAnimation(.easeOut(duration: 0.18)) {
                isWordSearchOpen = true
            }
        }
        // Поле появляется в этом же кадре, фокус ставим следом.
        DispatchQueue.main.async {
            searchFocus = .words
        }
    }

    private func closeWordSearch() {
        guard isWordSearchOpen else { return }
        searchFocus = nil
        wordMatchIndex = 0
        wordMatches = []
        withAnimation(.easeOut(duration: 0.18)) {
            isWordSearchOpen = false
        }
        wordQuery = ""
    }

    private func stepWordMatch(_ delta: Int) {
        guard !wordMatches.isEmpty else { return }
        let count = wordMatches.count
        wordMatchIndex = (wordMatchIndex + delta % count + count) % count
        wordScrollToken += 1
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func rebuildWordMatches(scrollToFirst: Bool) {
        guard isWordSearchOpen else {
            wordMatches = []
            wordMatchIndex = 0
            return
        }
        let built = CRMWordFind.matches(
            section: selectedSection,
            orders: displayedOrders,
            products: productEntries,
            methods: referenceData.orderMethods,
            itemStatuses: orderItemStatuses,
            currency: currencyTitle(for:),
            query: wordQuery
        )
        wordMatches = built
        guard !built.isEmpty else {
            wordMatchIndex = 0
            return
        }
        if scrollToFirst || wordMatchIndex >= built.count {
            wordMatchIndex = min(wordMatchIndex, built.count - 1)
            if scrollToFirst {
                wordMatchIndex = 0
            }
            wordScrollToken += 1
        }
    }

    private func revealWordMatch(_ match: CRMWordMatch, proxy: ScrollViewProxy) {
        if let rowID = match.productRowID {
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo(rowID, anchor: .center)
            }
            return
        }
        guard let orderID = match.orderID else { return }
        let scrollToWord = {
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo(match.markID, anchor: .center)
            }
        }
        if loadedOrderIDs.contains(orderID) {
            scrollToWord()
            return
        }
        proxy.scrollTo(CRMWordFind.cardID(orderID), anchor: .top)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            scrollToWord()
        }
    }
}

private enum CRMListSearchFocus: Hashable {
    case list
    case words
}
