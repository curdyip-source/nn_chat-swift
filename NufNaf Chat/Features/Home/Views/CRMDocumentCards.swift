// Карточки, меню и листы СРМ, вынесенные из списка документов.

import SwiftUI
import UIKit

enum CRMSection: String, CaseIterable, Identifiable {
    // Порядок кейсов = порядок вкладок в нижнем меню СРМ.
    case orders = "Все заказы"
    case finance = "Финансы"
    case products = "Товары"
    case shipments = "Отгрузки"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .orders:
            return "list.bullet.clipboard"
        case .products:
            return "shippingbox"
        case .shipments:
            return "truck.box"
        case .finance:
            return "rublesign.circle"
        }
    }

    var accessibilityTitle: String {
        switch self {
        case .orders:
            return "Все заказы"
        case .products:
            return "Товары"
        case .shipments:
            return "Отгрузки"
        case .finance:
            return "Финансы"
        }
    }

    /// Ключ раздела в `user_sections` для гейтинга доступа (свой набор для приложения,
    /// не пересекается с веб-разделами orders/products).
    var sectionKey: String {
        switch self {
        case .orders:
            return "app_orders"
        case .products:
            return "app_products"
        case .shipments:
            return "app_shipments"
        case .finance:
            return "app_finance"
        }
    }
}

struct CRMMovementSelection: Identifiable {
    let order: HomeOrder
    let itemID: Int
    let statusID: Int
    let sourceEstablishmentID: Int?
    let destinationEstablishmentID: Int?

    var id: String {
        "\(order.id)-\(itemID)-\(statusID)"
    }
}

struct CRMSupplierSelection: Identifiable {
    let order: HomeOrder
    let itemID: Int
    let statusID: Int

    var id: String {
        "supplier-\(order.id)-\(itemID)-\(statusID)"
    }
}

struct CRMOrderProductEntry: Identifiable, Hashable {
    let order: HomeOrder
    let item: HomeOrderItem

    var id: String {
        "\(order.id)-\(item.id)"
    }
}

struct CRMOrderProductRow: View {
    let entry: CRMOrderProductEntry
    let itemStatuses: [HomeStatus]
    let currencyTitleProvider: (Int?) -> String
    let isSaving: Bool
    let onOpen: () -> Void
    let onSelectStatus: (Int) -> Void
    let onUpdateNote: (String?) -> Void
    let onLongPress: () -> Void

    @State private var noteText: String
    @State private var syncedNoteText: String
    @State private var suppressOpen = false
    @FocusState private var isNoteFocused: Bool

    init(
        entry: CRMOrderProductEntry,
        itemStatuses: [HomeStatus],
        currencyTitleProvider: @escaping (Int?) -> String,
        isSaving: Bool,
        onOpen: @escaping () -> Void,
        onSelectStatus: @escaping (Int) -> Void,
        onUpdateNote: @escaping (String?) -> Void,
        onLongPress: @escaping () -> Void
    ) {
        self.entry = entry
        self.itemStatuses = itemStatuses
        self.currencyTitleProvider = currencyTitleProvider
        self.isSaving = isSaving
        self.onOpen = onOpen
        self.onSelectStatus = onSelectStatus
        self.onUpdateNote = onUpdateNote
        self.onLongPress = onLongPress

        let initialNote = entry.item.orderItemNote ?? ""
        _noteText = State(initialValue: initialNote)
        _syncedNoteText = State(initialValue: initialNote)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    Text(entry.item.orderItemName)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .trailing, spacing: 4) {
                        CRMStatusMenu(
                            title: itemStatusTitle,
                            color: BusinessDocumentColors.statusColor(entry.item.orderItemStatusColor),
                            statuses: itemStatuses,
                            selectedStatusID: entry.item.orderItemStatusID,
                            size: .compact,
                            isDisabled: isSaving,
                            onSelect: onSelectStatus
                        )

                        if let statusSecondaryLine {
                            Text(statusSecondaryLine)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 120, alignment: .trailing)
                        }
                    }
                }

                // Подпись заказа — отдельной строкой на всю ширину, чтобы цену не
                // ужимал блок статуса справа (иначе она обрезалась «Це…»).
                Text("Заказ №\(entry.order.id) * \(salesChannelSegment)\(orderEstablishmentTitle) * \(Text("\(entry.item.orderItemQuantity) шт.").fontWeight(.bold).foregroundColor(.primary)) * \(AppAmount.grouped(entry.item.orderItemPrice))\(currencyTitleProvider(entry.item.orderItemCurrencyID))")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard !suppressOpen else {
                    suppressOpen = false
                    return
                }
                onOpen()
            }
            // Секунда — чтобы обычный тап по-прежнему открывал заказ.
            // Отпускание после удержания не должно открывать карточку.
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 1)
                    .onEnded { _ in
                        guard !isSaving, entry.item.orderItemQuantity > 0 else { return }
                        suppressOpen = true
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onLongPress()
                    }
                    .sequenced(before: DragGesture(minimumDistance: 0).onEnded { _ in
                        DispatchQueue.main.async { suppressOpen = false }
                    })
            )

            TextField("Заметка", text: $noteText, axis: .horizontal)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .textFieldStyle(.plain)
                .focused($isNoteFocused)
                .lineLimit(1)
                .submitLabel(.done)
                .padding(.horizontal, 12)
                .frame(height: 25)
                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                // Save only when the user finishes editing (Done) or leaves the field — never on every
                // keystroke. A per-keystroke save reloads the list, recreates this row and drops focus,
                // which closes the keyboard mid-word.
                .onSubmit { saveNoteIfNeeded() }
                .onChange(of: isNoteFocused) { _, focused in
                    if !focused { saveNoteIfNeeded() }
                }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
        )
        .onChange(of: entry.item.orderItemNote ?? "") { oldValue, newValue in
            syncedNoteText = newValue
            if !isNoteFocused || noteText == oldValue {
                noteText = newValue
            }
        }
        .onDisappear {
            saveNoteIfNeeded()
        }
    }

    private var itemStatusTitle: String {
        if let title = entry.item.orderItemStatus, !title.isEmpty {
            return title
        }
        return itemStatuses.first(where: { $0.id == entry.item.orderItemStatusID })?.statusStatus ?? "Статус"
    }

    private var orderEstablishmentTitle: String {
        let trimmedTitle = entry.order.orderEstablishmentName?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmedTitle, !trimmedTitle.isEmpty {
            return trimmedTitle
        }
        return "Без точки"
    }

    // «Канал * » для подписи Отгрузок; пусто, если канал не задан.
    private var salesChannelSegment: String {
        let trimmed = entry.order.orderSalesChannel?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return "" }
        return "\(trimmed) * "
    }

    private var statusSecondaryLine: String? {
        if let supplier = entry.item.orderItemSupplier?.trimmingCharacters(in: .whitespacesAndNewlines), !supplier.isEmpty {
            return supplier
        }

        let sourceName = entry.item.orderItemSourceEstablishmentName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let destinationName = entry.item.orderItemDestinationEstablishmentName?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let sourceName, !sourceName.isEmpty,
              let destinationName, !destinationName.isEmpty,
              itemStatusTitle == "Перемещение" else {
            return nil
        }
        return "\(sourceName) -> \(destinationName)"
    }

    private func saveNoteIfNeeded() {
        let normalizedValue = normalizedNote(noteText)
        guard normalizedValue != normalizedNote(syncedNoteText) else { return }

        syncedNoteText = normalizedValue
        onUpdateNote(normalizedValue.isEmpty ? nil : normalizedValue)
    }

    private func normalizedNote(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Цвета баблов у номера заказа: те же, что у бабла сообщений на карточке в чате.
enum CRMBadgeColors {
    static let unread = Color(red: 0.86, green: 0.18, blue: 0.18)
    static let muted = Color(red: 0.45, green: 0.47, blue: 0.52)
    static let todo = Color(red: 0.15, green: 0.45, blue: 0.90)
}

/// Круглый счётчик у номера заказа: сообщения и задачи.
struct CRMOrderCountBadge: View {
    let count: Int
    let color: Color

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 20)
            .background(color, in: Capsule())
    }
}

struct CRMOrderCardView: View {
    let order: HomeOrder
    let isShipmentMode: Bool
    var unreadCommentsCount: Int = 0
    var commentReadRevision: Int = 0
    /// Задачи — отдельный раздел приложения: без доступа к нему бабл не показываем.
    var showsTodoBadge: Bool = true
    let orderMethods: [HomeOrderMethod]
    let itemStatuses: [HomeStatus]
    let statuses: [HomeStatus]
    let currencyTitleProvider: (Int?) -> String
    let isSaving: Bool
    let onOpen: () -> Void
    let onSelectStatus: (Int) -> Void
    let onSelectItemStatus: (Int, Int) -> Void
    let onCollectShipmentItem: (Int) -> Void
    var onCollectAllShipmentItems: () -> Void = {}
    /// Удержание на бабле статуса товара в «Все заказы» — статус для выбора из
    /// удержания, применится сразу ко всем товарам заказа (после подтверждения).
    var onRequestBulkItemStatus: (Int) -> Void = { _ in }
    /// Право закрыть заказ из «Все заказы» (по доступу к разделу «Отгрузки»).
    var canCompleteOrder: Bool = true
    /// Финал заказа: статус «Выполнен» + все неотменённые товары «Отгружено».
    /// Один и тот же итог для кнопки в «Отгрузках» и действия в «Все заказы».
    let onCompleteOrder: () -> Void
    let onTogglePayment: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Подзаголовок вынесен под всю строку шапки: иначе бабл статуса
            // съедает ширину и «Канал * Склад * ...» переносится раньше времени.
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 12) {
                    HStack(spacing: 6) {
                        Text("Заказ №\(order.id)")
                            .font(.system(size: 18, weight: .bold, design: .rounded))

                        // Бабл сообщений: как в чате — число всех сообщений, красный
                        // пока есть непрочитанные, иначе серый.
                        if !order.comments.isEmpty {
                            CRMOrderCountBadge(
                                count: order.comments.count,
                                color: unreadCommentsCount > 0 ? CRMBadgeColors.unread : CRMBadgeColors.muted
                            )
                            .id(commentReadRevision)
                        }

                        // Бабл задач: число всех задач заказа, синий пока есть открытые.
                        if showsTodoBadge, !order.todos.isEmpty {
                            CRMOrderCountBadge(
                                count: order.todos.count,
                                color: order.openTodoCount > 0 ? CRMBadgeColors.todo : CRMBadgeColors.muted
                            )
                        }
                    }

                    Spacer()

                    if isShipmentMode {
                        CRMShipmentOrderCompleteButton(
                            isDisabled: isSaving || !isReadyForShipmentCompletion,
                            action: onCompleteOrder
                        )
                    } else {
                        CRMStatusMenu(
                            title: order.orderStatus ?? "Статус",
                            color: BusinessDocumentColors.statusColor(order.orderStatusColor),
                            statuses: statuses,
                            selectedStatusID: order.orderStatusID,
                            isDisabled: isSaving,
                            onSelect: onSelectStatus,
                            // «Выполнен» из ручного селекта убран — заказ закрывает флоу
                            // отгрузки. Для мелких заказов («отдал из рук в руки») тот же
                            // финал доступен отсюда, отдельным действием с подтверждением.
                            extraAction: showsCompleteOrderAction
                                ? CRMStatusMenu.ExtraAction(
                                    title: "Выполнить заказ",
                                    systemImage: "checkmark.seal",
                                    perform: onCompleteOrder
                                )
                                : nil
                        )
                    }
                }

                Text(orderSubtitle)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !normalizedComment.isEmpty {
                Text(normalizedComment)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
            }

            Rectangle()
                .fill(Color.white.opacity(0.34))
                .frame(height: 1)

            // Закреплённые сообщения чата заказа — отдельной полосой между шапкой и
            // товарами. Только текст: автор и вложения в карточке не нужны.
            if !pinnedComments.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(pinnedComments.enumerated()), id: \.offset) { _, text in
                        Text(text)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Rectangle()
                    .fill(Color.white.opacity(0.34))
                    .frame(height: 1)
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(visibleItems) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 10) {
                            if isShipmentMode {
                                CRMShipmentCollectButton(
                                    isPacked: itemStatusTitle(for: item) == "Упаковано",
                                    isDisabled: isSaving,
                                    action: {
                                        onCollectShipmentItem(item.id)
                                    },
                                    onPackAll: onCollectAllShipmentItems
                                )
                            } else {
                                // Menu сама перехватывает и тап, и удержание одним и тем же
                                // открытием списка — отдельный .contextMenu на ней не успевает
                                // сработать. Поэтому тут обычная кнопка (как в CRMShipmentCollectButton):
                                // тап — статус этой позиции (свой попап в нативном стиле меню),
                                // удержание (с той же вибрацией, как в «Отгрузках») — системный
                                // .contextMenu «Статус всех товаров» + подтверждение выше по дереву.
                                CRMOrderItemStatusControl(
                                    title: itemStatusTitle(for: item),
                                    color: BusinessDocumentColors.statusColor(item.orderItemStatusColor),
                                    statuses: itemStatuses,
                                    bulkStatuses: bulkItemStatusOptions,
                                    selectedStatusID: item.orderItemStatusID,
                                    isDisabled: isSaving,
                                    onSelect: { statusID in
                                        onSelectItemStatus(item.id, statusID)
                                    },
                                    onRequestBulkStatus: onRequestBulkItemStatus
                                )
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.orderItemName)
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                Text("\(Text("\(item.orderItemQuantity) шт.").fontWeight(.bold).foregroundColor(.primary)) * \(AppAmount.grouped(item.orderItemPrice))\(currencyTitleProvider(item.orderItemCurrencyID))")
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Spacer()

                // Итог и оплата — на пункт крупнее остальной мелочи в карточке:
                // это то, ради чего строку и просматривают.
                Text(orderTotalLine)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                CRMOrderPaymentButton(
                    isPaid: order.isPaid,
                    isDisabled: isSaving,
                    action: onTogglePayment
                )
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture(perform: onOpen)
    }

    private var orderSubtitle: String {
        // Порядок: канал * склад * метод * клиент * способ связи.
        [order.orderSalesChannel, order.orderEstablishmentName, methodTitle, order.orderCustomer, order.orderContactMethod]
            .compactMap { value in
                guard let value, !value.isEmpty else { return nil }
                return value
            }
            .joined(separator: " * ")
    }

    private var methodTitle: String? {
        let title = order.orderMethodName ?? orderMethods.first(where: { $0.id == order.orderMethodID })?.orderMethodName
        guard let title, !title.isEmpty else { return nil }
        guard let orderSubMethod = order.orderSubMethod, !orderSubMethod.isEmpty else {
            return title
        }
        return "\(title) * \(orderSubMethod)"
    }

    private var normalizedComment: String {
        order.orderInfo.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var pinnedComments: [String] {
        order.pinnedCommentTexts
    }

    private var orderTotalLine: String {
        let totals = summarizedTotal(
            entries: order.items.map { (price: $0.orderItemPrice, quantity: $0.orderItemQuantity, currency: currencyTitleProvider($0.orderItemCurrencyID)) }
        )
        return totals.isEmpty ? "Итого: \(order.items.count) поз." : "Итого: \(totals)"
    }

    // В отгрузке отменённые позиции («Отменен»/«Не будет») не показываем и не учитываем
    // в готовности к завершению (в карточке заказа они остаются — не удаляются).
    private var visibleItems: [HomeOrderItem] {
        isShipmentMode ? order.items.filter { !isCancelledItem($0) } : order.items
    }

    private func isCancelledItem(_ item: HomeOrderItem) -> Bool {
        ["Отменен", "Не будет"].contains(itemStatusTitle(for: item))
    }

    /// В «Отгрузках» финал закрывает своя кнопка; уже выполненному заказу
    /// действие бессмысленно; без права на отгрузки — не показываем вовсе.
    private var showsCompleteOrderAction: Bool {
        canCompleteOrder && !isShipmentMode && (order.orderStatus ?? "") != "Выполнен"
    }

    private var isReadyForShipmentCompletion: Bool {
        guard (order.orderStatus ?? "") != "Выполнен" else { return false }
        let activeItems = order.items.filter { !isCancelledItem($0) }
        guard !activeItems.isEmpty else { return false }
        return activeItems.allSatisfy { itemStatusTitle(for: $0) == "Упаковано" }
    }

    private func itemStatusTitle(for item: HomeOrderItem) -> String {
        if let status = item.orderItemStatus, !status.isEmpty {
            return status
        }
        return itemStatuses.first(where: { $0.id == item.orderItemStatusID })?.statusStatus ?? "Статус"
    }

    private var bulkItemStatusOptions: [HomeStatus] {
        CRMOrderItemStatusControl.bulkOptions(from: itemStatuses)
    }
}

/// Статус товара в «Все заказы»: тап — статус этой позиции, удержание — статус
/// всех товаров разом (с подтверждением выше по дереву). Оба — свой попап в
/// одном визуальном стиле (тёмная карточка меню), различаются заголовком/иконкой.
///
/// Почему не Menu: у Menu тап и удержание — ОДНО и то же действие (открыть её
/// список), она не различает жест и начинает открываться на любое касание —
/// навешенный поверх .highPriorityGesture перехватывал слишком поздно, отсюда
/// была вспышка системной анимации перед тем, как открывался кастомный попап.
/// Button так себя не ведёт — тап и удержание различает штатно.
///
/// Общий и для карточки в «Все заказы», и для раздела «Позиции» внутри заказа.
struct CRMOrderItemStatusControl: View {
    let title: String
    let color: Color
    let statuses: [HomeStatus]
    let bulkStatuses: [HomeStatus]
    let selectedStatusID: Int?
    let isDisabled: Bool
    let onSelect: (Int) -> Void
    let onRequestBulkStatus: (Int) -> Void

    @State private var isShowingStatusPicker = false
    @State private var isShowingBulkPicker = false

    /// Статусы, доступные для массового применения ко всем товарам заказа разом.
    /// «Заказ поставщику»/«Перемещение» требуют доп. данных на каждую позицию
    /// (поставщик / маршрут склад-склад) — их по-прежнему выбирают по одной позиции.
    static func bulkOptions(from statuses: [HomeStatus]) -> [HomeStatus] {
        statuses.filter { !["Заказ поставщику", "Перемещение"].contains($0.statusStatus) }
    }

    var body: some View {
        Button {
            isShowingStatusPicker = true
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color.opacity(0.14), in: Capsule())
            .overlay(
                Capsule()
                    .stroke((selectedStatusID == nil ? Color.clear : color).opacity(0.26), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || statuses.isEmpty)
        .highPriorityGesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in
                    guard !isDisabled, !bulkStatuses.isEmpty else { return }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    isShowingBulkPicker = true
                }
        )
        .popover(isPresented: $isShowingStatusPicker, arrowEdge: .leading) {
            CRMMenuStylePopover(title: "Статус товара", icon: "tag.fill", statuses: statuses) { status in
                isShowingStatusPicker = false
                onSelect(status.id)
            }
            .presentationCompactAdaptation(.popover)
        }
        .popover(isPresented: $isShowingBulkPicker, arrowEdge: .leading) {
            CRMMenuStylePopover(title: "Статус всех товаров", icon: "square.stack.3d.up.fill", statuses: bulkStatuses) { status in
                isShowingBulkPicker = false
                onRequestBulkStatus(status.id)
            }
            .presentationCompactAdaptation(.popover)
        }
    }
}

/// Список статусов в стиле системного меню (тёмная карточка, заголовок, иконка +
/// текст, разделители). Открывается сбоку от бабла (arrowEdge .leading) и обычно
/// весь список помещается сразу. Но у бабла близко к краю экрана места бывает
/// меньше (особенно для одной позиции — там на два статуса больше, чем в массовом),
/// система ужимает попап, и без скролла содержимое обрезалось сверху вместе с
/// заголовком. Поэтому заголовок закреплён, а список — в ScrollView с идеальной
/// высотой по содержимому: хватает места — без скролла, не хватает — скроллится.
struct CRMMenuStylePopover: View {
    let title: String
    let icon: String
    let statuses: [HomeStatus]
    let onSelect: (HomeStatus) -> Void

    @State private var listHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)

            Divider().overlay(Color.white.opacity(0.16))

            ScrollView {
                statusList
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(idealHeight: listHeight > 0 ? listHeight : nil)
        }
        .frame(minWidth: 250)
        .background(Color(red: 0.14, green: 0.15, blue: 0.18))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
    }

    private var statusList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(statuses) { status in
                Button {
                    onSelect(status)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: icon)
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 18)
                        Text(status.statusStatus)
                            .font(.system(size: 16, weight: .regular, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if status.id != statuses.last?.id {
                    Divider()
                        .overlay(Color.white.opacity(0.14))
                        .padding(.leading, 16)
                }
            }
        }
        .padding(.bottom, 8)
    }
}

/// Кнопка сборки в «Отгрузках»: «Упаковать» активна для товара «В наличии» и
/// «Собрано», нажатие переводит его в «Упаковано» — тогда кнопка становится
/// нажатой (серой). Вернуть товар в работу можно сменой статуса в «Все заказы».
struct CRMShipmentCollectButton: View {
    let isPacked: Bool
    let isDisabled: Bool
    let action: () -> Void
    /// Удержание на активной кнопке — «Упаковать все»: сборщику не приходится тыкать
    /// каждую позицию заказа по очереди.
    var onPackAll: () -> Void = {}

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(isPacked ? "Упаковано" : "Упаковать")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(backgroundColor, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(borderColor, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isPacked)
        .opacity(isDisabled && !isPacked ? 0.6 : 1)
        .contextMenu {
            if !isPacked && !isDisabled {
                Button {
                    onPackAll()
                } label: {
                    Label("Упаковать все", systemImage: "shippingbox.fill")
                }
            }
        }
    }

    // «Упаковать» — фиолетовый активный. «Упаковано» — серый нажатый (как неактивная
    // «Выполнить»), чтобы зелёный не создавал ложного ощущения, что надо нажать.
    private var accentColor: Color { Color(red: 0.39, green: 0.40, blue: 0.95) }

    private var foregroundColor: Color {
        isPacked ? Color(uiColor: .systemGray) : accentColor
    }

    private var backgroundColor: Color {
        isPacked ? Color(uiColor: .systemGray5) : accentColor.opacity(0.14)
    }

    private var borderColor: Color {
        isPacked ? Color(uiColor: .systemGray3) : accentColor.opacity(0.26)
    }
}

struct CRMShipmentOrderCompleteButton: View {
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text("Выполнить")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(backgroundColor, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(borderColor, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }

    private var foregroundColor: Color {
        isDisabled ? Color(uiColor: .systemGray) : Color(red: 0.09, green: 0.64, blue: 0.35)
    }

    private var backgroundColor: Color {
        isDisabled ? Color(uiColor: .systemGray5) : Color(red: 0.09, green: 0.64, blue: 0.35).opacity(0.14)
    }

    private var borderColor: Color {
        isDisabled ? Color(uiColor: .systemGray3) : Color(red: 0.09, green: 0.64, blue: 0.35).opacity(0.26)
    }
}

struct CRMShipmentOrderCompletionConfirmation: Identifiable {
    let order: HomeOrder

    var id: Int { order.id }
}

/// Подтверждение выполнения заказа из «Все заказы» (мимо сборки и отгрузки).
struct CRMOrderCompletionConfirmation: Identifiable {
    let order: HomeOrder

    var id: Int { order.id }
}

/// Оплата у строки «Итого»: «(Не оплачено!)» → после подтверждения «(Оплачено)».
/// Повторное нажатие по «(Оплачено)» предлагает отменить оплату.
///
/// Намеренно без «бабла»: в карточке уже есть баблы статуса заказа и статусов
/// товаров — ещё один спорил бы с ними. Обычный текст в скобках, цветом.
struct CRMOrderPaymentButton: View {
    let isPaid: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .lineLimit(1)
                // Небольшой запас по краям — чтобы в надпись было легко попасть пальцем.
                .padding(.vertical, 4)
                .padding(.horizontal, 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.6 : 1)
    }

    // «Оплачено» — зелёным (деньги пришли, видно с одного взгляда по списку).
    // «Не оплачено» — приглушённый красный, чтобы не спорить с баблами статусов,
    // и восклицательный знак ярче: цепляет взгляд при беглом просмотре списка.
    private var label: Text {
        guard !isPaid else {
            return Text("(Оплачено)").foregroundColor(paidColor)
        }
        let body = Text("(Не оплачено").foregroundColor(unpaidColor)
        let mark = Text("!").foregroundColor(unpaidAccentColor)
        let tail = Text(")").foregroundColor(unpaidColor)
        return Text("\(body)\(mark)\(tail)")
    }

    private var paidColor: Color { Color(red: 0.09, green: 0.64, blue: 0.35) }
    private var unpaidColor: Color { Color(red: 0.78, green: 0.36, blue: 0.34) }
    private var unpaidAccentColor: Color { CRMBadgeColors.unread }
}

struct CRMOrderPaymentConfirmation: Identifiable {
    let order: HomeOrder

    var id: Int { order.id }
    var isPaid: Bool { order.isPaid }
}

/// Подтверждение массовой смены статуса всех товаров заказа (удержание на бабле
/// статуса товара в «Все заказы»).
struct CRMBulkItemStatusConfirmation: Identifiable {
    let order: HomeOrder
    let statusID: Int
    let statusTitle: String

    var id: String { "\(order.id)-\(statusID)" }
}

struct CRMFlatDocumentCard: View {
    let title: String
    let subtitle: String
    let comment: String?
    let statusTitle: String
    let statusColor: Color
    let statuses: [HomeStatus]
    let selectedStatusID: Int
    let items: [String]
    let totalLine: String
    let isSaving: Bool
    let onOpen: () -> Void
    let onSelectStatus: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                CRMStatusMenu(
                    title: statusTitle,
                    color: statusColor,
                    statuses: statuses,
                    selectedStatusID: selectedStatusID,
                    isDisabled: isSaving,
                    onSelect: onSelectStatus
                )
            }

            if let comment, !comment.isEmpty {
                Text(comment)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
            }

            Rectangle()
                .fill(Color.white.opacity(0.34))
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(items, id: \.self) { line in
                    Text(line)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary)
                }
            }

            HStack {
                Spacer()

                Text(totalLine.isEmpty ? "Итого: \(items.count) поз." : "Итого: \(totalLine)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture(perform: onOpen)
    }
}

struct CRMStatusMenu: View {
    enum Size {
        case regular
        case compact

        var titleFontSize: CGFloat {
            switch self {
            case .regular:
                return 11
            case .compact:
                return 10
            }
        }

        var chevronFontSize: CGFloat {
            switch self {
            case .regular:
                return 9
            case .compact:
                return 8
            }
        }

        var horizontalPadding: CGFloat {
            switch self {
            case .regular:
                return 10
            case .compact:
                return 9
            }
        }

        var verticalPadding: CGFloat {
            switch self {
            case .regular:
                return 7
            case .compact:
                return 5
            }
        }
    }

    /// Действие под списком статусов — отдельной секцией, красным.
    /// Не смена статуса, а операция над документом («Выполнить заказ»).
    struct ExtraAction {
        let title: String
        let systemImage: String
        let perform: () -> Void
    }

    let title: String
    let color: Color
    let statuses: [HomeStatus]
    let selectedStatusID: Int?
    let size: Size
    let isDisabled: Bool
    let onSelect: (Int) -> Void
    let extraAction: ExtraAction?

    init(
        title: String,
        color: Color,
        statuses: [HomeStatus],
        selectedStatusID: Int?,
        size: Size = .regular,
        isDisabled: Bool,
        onSelect: @escaping (Int) -> Void,
        extraAction: ExtraAction? = nil
    ) {
        self.title = title
        self.color = color
        self.statuses = statuses
        self.selectedStatusID = selectedStatusID
        self.size = size
        self.isDisabled = isDisabled
        self.onSelect = onSelect
        self.extraAction = extraAction
    }

    var body: some View {
        Menu {
            ForEach(statuses) { status in
                Button {
                    onSelect(status.id)
                } label: {
                    Text(status.statusStatus)
                }
            }

            if let extraAction {
                Section {
                    Button(role: .destructive, action: extraAction.perform) {
                        Label(extraAction.title, systemImage: extraAction.systemImage)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: size.titleFontSize, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down")
                    .font(.system(size: size.chevronFontSize, weight: .bold))
            }
            .foregroundStyle(color)
            .padding(.horizontal, size.horizontalPadding)
            .padding(.vertical, size.verticalPadding)
            .background(color.opacity(0.14), in: Capsule())
            .overlay(
                Capsule()
                    .stroke((selectedStatusID == nil ? Color.clear : color).opacity(0.26), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || (statuses.isEmpty && extraAction == nil))
    }
}

struct CRMSupplierSelectionSheet: View {
    @Binding var query: String
    let results: [HomeContact]
    let isSearching: Bool
    let onQueryChange: (String) -> Void
    let onClose: () -> Void
    let onClear: () -> Void
    let onSelectContact: (HomeContact) -> Void
    let onCreateContact: () -> Void
    let onConfirm: () -> Void
    let onSkip: () -> Void

    private var normalizedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Поставщик")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Можно выбрать поставщика из базы или ввести нового. Тап по существующему поставщику сразу сохранит его для товара.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.white.opacity(0.68))

                TextField("ИП Воробьев", text: $query)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .foregroundStyle(.white)

                if !query.isEmpty {
                    Button(action: onClear) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
            .onChange(of: query) { _, newValue in
                onQueryChange(newValue)
            }

            supplierResultsPanel

            HStack(spacing: 10) {
                Button(action: onSkip) {
                    Text("Пропустить")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(action: onConfirm) {
                    Text("Сохранить")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color(red: 0.48, green: 0.84, blue: 0.60), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Button(action: onClose) {
                Text("Отмена")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color(red: 0.78, green: 0.25, blue: 0.29), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.14, green: 0.15, blue: 0.18))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 10)
        )
    }

    @ViewBuilder
    private var supplierResultsPanel: some View {
        if isSearching {
            VStack(spacing: 12) {
                ProgressView()
                    .tint(.white)
                Text(normalizedQuery.isEmpty ? "Загружаем поставщиков..." : "Ищем поставщиков...")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 120)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if results.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(normalizedQuery.isEmpty ? "Поставщики не найдены" : "Поставщик не найден")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text(normalizedQuery.isEmpty
                     ? "В базе пока нет поставщиков. Можно ввести нового вручную и сохранить его."
                     : "Можно добавить нового поставщика в базу и сразу выбрать его для товара.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))

                if !normalizedQuery.isEmpty {
                    Button(action: onCreateContact) {
                        Text("Добавить в базу и выбрать")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(results) { contact in
                        Button {
                            onSelectContact(contact)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(contact.contactName)
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                if let contactInfo = contact.contactInfo, !contactInfo.isEmpty {
                                    Text(contactInfo)
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.68))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(12)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 220)
        }
    }
}

struct CRMMovementRouteSheet: View {
    let establishments: [HomeEstablishment]
    let initialSourceEstablishmentID: Int?
    let initialDestinationEstablishmentID: Int?
    let onClose: () -> Void
    let onConfirm: (Int, Int) -> Void

    @State private var sourceEstablishmentID: Int?
    @State private var destinationEstablishmentID: Int?

    init(
        establishments: [HomeEstablishment],
        initialSourceEstablishmentID: Int?,
        initialDestinationEstablishmentID: Int?,
        onClose: @escaping () -> Void,
        onConfirm: @escaping (Int, Int) -> Void
    ) {
        self.establishments = establishments
        self.initialSourceEstablishmentID = initialSourceEstablishmentID
        self.initialDestinationEstablishmentID = initialDestinationEstablishmentID
        self.onClose = onClose
        self.onConfirm = onConfirm
        _sourceEstablishmentID = State(initialValue: initialSourceEstablishmentID)
        _destinationEstablishmentID = State(initialValue: initialDestinationEstablishmentID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Перемещение")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Выбери точки Откуда и Куда")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))

            routeSelector(title: "Откуда", selection: $sourceEstablishmentID)
            routeSelector(title: "Куда", selection: $destinationEstablishmentID)

            HStack(spacing: 10) {
                Button(action: onClose) {
                    Text("Отмена")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color(red: 0.78, green: 0.25, blue: 0.29), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    guard let sourceEstablishmentID, let destinationEstablishmentID else { return }
                    onConfirm(sourceEstablishmentID, destinationEstablishmentID)
                } label: {
                    Text("Сохранить")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color(red: 0.48, green: 0.84, blue: 0.60), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(sourceEstablishmentID == nil || destinationEstablishmentID == nil || sourceEstablishmentID == destinationEstablishmentID)
                .opacity(sourceEstablishmentID == nil || destinationEstablishmentID == nil || sourceEstablishmentID == destinationEstablishmentID ? 0.55 : 1)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(red: 0.14, green: 0.15, blue: 0.18))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: 1.2)
                )
        )
        .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 10)
    }

    private func routeSelector(title: String, selection: Binding<Int?>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.82))

            Menu {
                ForEach(establishments) { establishment in
                    Button {
                        selection.wrappedValue = establishment.id
                    } label: {
                        Text(establishment.establishmentName)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(establishmentTitle(for: selection.wrappedValue) ?? "Выбери точку")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func establishmentTitle(for id: Int?) -> String? {
        establishments.first(where: { $0.id == id })?.establishmentName
    }
}

struct CRMSectionBar: View {
    @Binding var selection: CRMSection
    let sections: [CRMSection]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(sections) { section in
                Button {
                    selection = section
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: section.iconName)
                            .font(.system(size: 17, weight: .bold))

                        Text(section.rawValue)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .foregroundStyle(selection == section ? AppTheme.primaryButtonText : AppTheme.secondaryButtonText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(
                        (selection == section ? AppTheme.primaryButtonBackground : AppTheme.secondaryButtonBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(section.accessibilityTitle)
            }
        }
    }
}

/// Кусок позиции после разложения по штукам. Одинаковые статус, поставщик и маршрут
/// уже склеены в одно количество.
struct CRMOrderItemSplitPiece: Equatable {
    let statusID: Int?
    let supplier: String?
    let sourceEstablishmentID: Int?
    let destinationEstablishmentID: Int?
    var quantity: Int
}

struct CRMProductSplitUnit: Identifiable {
    let id: Int
    var statusID: Int?
    var supplier: String?
    var sourceEstablishmentID: Int?
    var destinationEstablishmentID: Int?
}

/// Удержание товара в «Товарах»: фон как у сообщения в чате, снизу — по строке на каждую штуку.
struct CRMProductSplitOverlay: View {
    let entry: CRMOrderProductEntry
    let statuses: [HomeStatus]
    let establishments: [HomeEstablishment]
    let currencyTitle: (Int?) -> String
    let onSearchSuppliers: (String) async -> [HomeContact]
    let onCancel: () -> Void
    let onApply: ([CRMOrderItemSplitPiece]) -> Void

    @State private var units: [CRMProductSplitUnit]
    @State private var supplierUnitID: Int?
    @State private var supplierStatusID: Int?
    @State private var movementUnitID: Int?
    @State private var movementStatusID: Int?
    @State private var supplierQuery = ""
    @State private var supplierResults: [HomeContact] = []
    @State private var isSearchingSuppliers = false

    init(
        entry: CRMOrderProductEntry,
        statuses: [HomeStatus],
        establishments: [HomeEstablishment],
        currencyTitle: @escaping (Int?) -> String,
        onSearchSuppliers: @escaping (String) async -> [HomeContact],
        onCancel: @escaping () -> Void,
        onApply: @escaping ([CRMOrderItemSplitPiece]) -> Void
    ) {
        self.entry = entry
        self.statuses = statuses
        self.establishments = establishments
        self.currencyTitle = currencyTitle
        self.onSearchSuppliers = onSearchSuppliers
        self.onCancel = onCancel
        self.onApply = onApply
        let item = entry.item
        _units = State(initialValue: (0..<max(item.orderItemQuantity, 0)).map { index in
            CRMProductSplitUnit(
                id: index,
                statusID: item.orderItemStatusID,
                supplier: item.orderItemSupplier,
                sourceEstablishmentID: item.orderItemSourceEstablishmentID,
                destinationEstablishmentID: item.orderItemDestinationEstablishmentID
            )
        })
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.24))
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)

            VStack(alignment: .leading, spacing: 10) {
                previewCard
                    .environment(\.colorScheme, .light)

                unitsPanel
                    .environment(\.colorScheme, .light)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

            if let supplierUnitID, let supplierStatusID {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .onTapGesture { dismissSupplier() }
                CRMSupplierSelectionSheet(
                    query: $supplierQuery,
                    results: supplierResults,
                    isSearching: isSearchingSuppliers,
                    onQueryChange: searchSuppliers,
                    onClose: dismissSupplier,
                    onClear: {
                        supplierQuery = ""
                        searchSuppliers("")
                    },
                    onSelectContact: { contact in
                        applySupplier(contact.contactName, unitID: supplierUnitID, statusID: supplierStatusID)
                    },
                    onCreateContact: {
                        applySupplier(supplierQuery, unitID: supplierUnitID, statusID: supplierStatusID)
                    },
                    onConfirm: {
                        applySupplier(supplierQuery, unitID: supplierUnitID, statusID: supplierStatusID)
                    },
                    onSkip: {
                        applySupplier(nil, unitID: supplierUnitID, statusID: supplierStatusID)
                    }
                )
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

            if let movementUnitID, let movementStatusID, let unit = units.first(where: { $0.id == movementUnitID }) {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .onTapGesture { dismissMovement() }
                CRMMovementRouteSheet(
                    establishments: establishments,
                    initialSourceEstablishmentID: unit.sourceEstablishmentID,
                    initialDestinationEstablishmentID: unit.destinationEstablishmentID,
                    onClose: dismissMovement,
                    onConfirm: { sourceID, destinationID in
                        updateUnit(movementUnitID) {
                            $0.statusID = movementStatusID
                            $0.supplier = nil
                            $0.sourceEstablishmentID = sourceID
                            $0.destinationEstablishmentID = destinationID
                        }
                        dismissMovement()
                    }
                )
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.item.orderItemName)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Заказ №\(entry.order.id) * \(Text("\(entry.item.orderItemQuantity) шт.").fontWeight(.bold).foregroundColor(.primary)) * \(AppAmount.grouped(entry.item.orderItemPrice))\(currencyTitle(entry.item.orderItemCurrencyID))")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.18), radius: 18, x: 0, y: 8)
    }

    private var unitsPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Каждая штука отдельно. Одинаковые статус и поставщик сольются в одну позицию.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Color.black.opacity(0.55))
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(units) { unit in
                        unitRow(unit)
                        if unit.id != units.last?.id {
                            Rectangle()
                                .fill(Color.black.opacity(0.08))
                                .frame(height: 1)
                                .padding(.horizontal, 12)
                        }
                    }
                }
            }
            .frame(maxHeight: 360)

            Rectangle()
                .fill(Color.black.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 12)

            Button {
                onApply(groupedPieces())
            } label: {
                Text("Готово")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.plain)
        }
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
        )
    }

    private func unitRow(_ unit: CRMProductSplitUnit) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(unit.id + 1)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Color.black.opacity(0.45))
                .frame(width: 18, alignment: .leading)
                .padding(.top, 4)

            Text(entry.item.orderItemName)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.black)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 4) {
                CRMStatusMenu(
                    title: statusTitle(unit.statusID),
                    color: BusinessDocumentColors.statusColor(statuses.first { $0.id == unit.statusID }?.statusColor),
                    statuses: statuses,
                    selectedStatusID: unit.statusID,
                    size: .compact,
                    isDisabled: false,
                    onSelect: { selectStatus(unitID: unit.id, statusID: $0) }
                )
                if let line = secondaryLine(unit) {
                    Text(line)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.black.opacity(0.55))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 140, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func selectStatus(unitID: Int, statusID: Int) {
        guard let status = statuses.first(where: { $0.id == statusID }) else { return }
        if status.statusStatus == "Перемещение" {
            movementUnitID = unitID
            movementStatusID = statusID
            return
        }
        if status.statusStatus == "Заказ поставщику" {
            let current = units.first { $0.id == unitID }
            supplierUnitID = unitID
            supplierStatusID = statusID
            supplierQuery = current?.supplier ?? ""
            supplierResults = []
            isSearchingSuppliers = true
            searchSuppliers(supplierQuery)
            return
        }
        updateUnit(unitID) {
            $0.statusID = statusID
            if !keepsSupplier(status.statusStatus) {
                $0.supplier = nil
            }
            $0.sourceEstablishmentID = nil
            $0.destinationEstablishmentID = nil
        }
    }

    private func applySupplier(_ raw: String?, unitID: Int, statusID: Int) {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        updateUnit(unitID) {
            $0.statusID = statusID
            $0.supplier = (trimmed?.isEmpty == false) ? trimmed : nil
            $0.sourceEstablishmentID = nil
            $0.destinationEstablishmentID = nil
        }
        dismissSupplier()
    }

    private func updateUnit(_ id: Int, _ change: (inout CRMProductSplitUnit) -> Void) {
        guard let index = units.firstIndex(where: { $0.id == id }) else { return }
        change(&units[index])
    }

    private func dismissSupplier() {
        supplierUnitID = nil
        supplierStatusID = nil
        supplierResults = []
        isSearchingSuppliers = false
    }

    private func dismissMovement() {
        movementUnitID = nil
        movementStatusID = nil
    }

    private func searchSuppliers(_ query: String) {
        isSearchingSuppliers = true
        let expected = query
        Task {
            let results = await onSearchSuppliers(expected)
            guard supplierUnitID != nil, supplierQuery == expected else { return }
            supplierResults = results
            isSearchingSuppliers = false
        }
    }

    private func groupedPieces() -> [CRMOrderItemSplitPiece] {
        var pieces: [CRMOrderItemSplitPiece] = []
        for unit in units {
            let name = statusTitle(unit.statusID)
            let supplier = keepsSupplier(name) ? normalized(unit.supplier) : nil
            let source = name == "Перемещение" ? unit.sourceEstablishmentID : nil
            let destination = name == "Перемещение" ? unit.destinationEstablishmentID : nil
            if let index = pieces.firstIndex(where: {
                $0.statusID == unit.statusID
                    && normalized($0.supplier) == normalized(supplier)
                    && $0.sourceEstablishmentID == source
                    && $0.destinationEstablishmentID == destination
            }) {
                pieces[index].quantity += 1
            } else {
                pieces.append(CRMOrderItemSplitPiece(
                    statusID: unit.statusID,
                    supplier: supplier,
                    sourceEstablishmentID: source,
                    destinationEstablishmentID: destination,
                    quantity: 1
                ))
            }
        }
        return pieces
    }

    private func statusTitle(_ statusID: Int?) -> String {
        if let status = statuses.first(where: { $0.id == statusID })?.statusStatus, !status.isEmpty {
            return status
        }
        return entry.item.orderItemStatus ?? "Статус"
    }

    private func keepsSupplier(_ statusName: String) -> Bool {
        statusName == "Заказ поставщику" || statusName == "Заказано"
    }

    private func normalized(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func secondaryLine(_ unit: CRMProductSplitUnit) -> String? {
        let name = statusTitle(unit.statusID)
        if keepsSupplier(name), let supplier = normalized(unit.supplier).nilIfEmpty {
            return supplier
        }
        guard name == "Перемещение" else { return nil }
        let source = establishments.first { $0.id == unit.sourceEstablishmentID }?.establishmentName
        let destination = establishments.first { $0.id == unit.destinationEstablishmentID }?.establishmentName
        guard let source, let destination, !source.isEmpty, !destination.isEmpty else { return nil }
        return "\(source) -> \(destination)"
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

private func summarizedTotal(entries: [(price: String, quantity: Int, currency: String)]) -> String {
    guard !entries.isEmpty else { return "" }

    // Считаем сумму по каждой валюте отдельно и склеиваем через « + » (10₽ + 55$),
    // чтобы мультивалютный заказ читался как сумма, а не «или/или».
    var order: [String] = []
    var totals: [String: Decimal] = [:]
    for entry in entries {
        let normalized = entry.price
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Decimal(string: normalized) else {
            return "\(entries.count) поз."
        }
        if totals[entry.currency] == nil { order.append(entry.currency) }
        totals[entry.currency, default: .zero] += value * Decimal(entry.quantity)
    }

    return order.compactMap { currency -> String? in
        guard let sum = totals[currency] else { return nil }
        // Разряды тысяч через пробел: «17 308.00₽» (AppAmount — единый формат сумм).
        return "\(AppAmount.grouped(sum))\(currency)"
    }.joined(separator: " + ")
}
