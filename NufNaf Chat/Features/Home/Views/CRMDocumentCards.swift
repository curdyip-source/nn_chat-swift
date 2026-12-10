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
    @Environment(\.crmWordFind) private var wordFind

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
                    CRMWordFind.marked(
                        entry.item.orderItemName,
                        markID: CRMWordFind.productNameID(entry.id),
                        context: wordFind,
                        base: .primary
                    )
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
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
                            CRMWordFind.marked(
                                statusSecondaryLine,
                                markID: CRMWordFind.productStatusID(entry.id),
                                context: wordFind,
                                base: .secondary
                            )
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 120, alignment: .trailing)
                        }
                    }
                }

                // Подпись заказа — отдельной строкой на всю ширину, чтобы цену не
                // ужимал блок статуса справа (иначе она обрезалась «Це…»).
                CRMWordFind.productMetaText(
                    entry: entry,
                    currency: currencyTitleProvider(entry.item.orderItemCurrencyID),
                    context: wordFind
                )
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
                .background(noteFieldFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
        CRMWordFind.itemStatusTitle(entry.item, statuses: itemStatuses)
    }

    private var statusSecondaryLine: String? {
        CRMWordFind.productStatusLine(item: entry.item, statuses: itemStatuses)
    }

    /// Заметка не рисуется по кускам: если в ней есть слово, желтеет всё поле.
    private var noteFieldFill: Color {
        guard wordFind.isSearching, CRMWordFind.contains(noteText, query: wordFind.query) else {
            return Color(uiColor: .tertiarySystemFill)
        }
        if wordFind.activeMarkID == CRMWordFind.productNoteID(entry.id) {
            return CRMWordFind.currentMark
        }
        return CRMWordFind.mark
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

    @Environment(\.crmWordFind) private var wordFind

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Подзаголовок вынесен под всю строку шапки: иначе бабл статуса
            // съедает ширину и «Канал * Склад * ...» переносится раньше времени.
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 12) {
                    HStack(spacing: 6) {
                        CRMWordFind.marked(
                            "Заказ №\(order.id)",
                            markID: CRMWordFind.titleID(order.id),
                            context: wordFind,
                            base: .primary
                        )
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .id(CRMWordFind.titleID(order.id))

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

                        // Дни с создания — надстрочно, после баблов сообщений и задач.
                        // В «Выполнен» и «Отменен» число больше не растёт.
                        if let age = order.ageDayLabel {
                            Text(age)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .offset(y: -7)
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

                orderSubtitleText
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(CRMWordFind.subtitleID(order.id))
            }

            if !normalizedComment.isEmpty {
                CRMWordFind.marked(
                    normalizedComment,
                    markID: CRMWordFind.commentID(order.id),
                    context: wordFind,
                    base: .primary
                )
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .id(CRMWordFind.commentID(order.id))
            }

            Rectangle()
                .fill(Color.white.opacity(0.34))
                .frame(height: 1)

            // Закреплённые сообщения чата заказа — отдельной полосой между шапкой и
            // товарами. Только текст: автор и вложения в карточке не нужны.
            if !pinnedComments.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(pinnedComments.enumerated()), id: \.offset) { index, text in
                        let arrow = Text("-> ")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(.black)
                        let message = CRMWordFind.marked(
                            text,
                            markID: CRMWordFind.pinID(order.id, index),
                            context: wordFind,
                            base: .primary
                        )
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        Text("\(arrow)\(message)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(CRMWordFind.pinID(order.id, index))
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
                                CRMWordFind.marked(
                                    item.orderItemName,
                                    markID: CRMWordFind.itemNameID(order.id, item.id),
                                    context: wordFind,
                                    base: .primary
                                )
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(CRMWordFind.itemNameID(order.id, item.id))

                                CRMWordFind.itemPriceText(
                                    item: item,
                                    currency: currencyTitleProvider(item.orderItemCurrencyID),
                                    markID: CRMWordFind.itemPriceID(order.id, item.id),
                                    context: wordFind
                                )
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(CRMWordFind.itemPriceID(order.id, item.id))
                            }
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Spacer()

                // Итог и оплата — на пункт крупнее остальной мелочи в карточке:
                // это то, ради чего строку и просматривают.
                CRMWordFind.marked(
                    orderTotalLine,
                    markID: CRMWordFind.totalID(order.id),
                    context: wordFind,
                    base: .primary
                )
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .id(CRMWordFind.totalID(order.id))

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

    private var orderSubtitleText: Text {
        // Порядок: канал * склад * метод * клиент * способ связи.
        // Чёрным только слова «Опт» и «Розница». Нет канала — вся строка серая,
        // в том числе название точки.
        CRMWordFind.subtitleText(order: order, methods: orderMethods, context: wordFind)
    }

    private var normalizedComment: String {
        order.orderInfo.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var pinnedComments: [String] {
        order.pinnedCommentTexts
    }

    private var orderTotalLine: String {
        CRMWordFind.totalLine(order: order, currency: currencyTitleProvider)
    }

    // В отгрузке отменённые позиции («Отменен»/«Не будет») не показываем и не учитываем
    // в готовности к завершению (в карточке заказа они остаются — не удаляются).
    private var visibleItems: [HomeOrderItem] {
        CRMWordFind.visibleItems(order: order, shipment: isShipmentMode, statuses: itemStatuses)
    }

    private func isCancelledItem(_ item: HomeOrderItem) -> Bool {
        CRMWordFind.isCancelled(item, statuses: itemStatuses)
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
        CRMWordFind.itemStatusTitle(item, statuses: itemStatuses)
    }

    private var bulkItemStatusOptions: [HomeStatus] {
        CRMOrderItemStatusControl.bulkOptions(from: itemStatuses)
    }
}

