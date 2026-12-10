// Поиск по словам внутри уже открытого списка СРМ.
// Основной поиск сужает заказы, а этот — как «Найти» в Telegram: подсвечивает
// вхождения и переключает их стрелками, не фильтруя список заново.

import SwiftUI

struct CRMWordFindContext: Equatable {
    var query: String = ""
    var activeMarkID: String?
    var activeOccurrence: Int = 0

    var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

private struct CRMWordFindContextKey: EnvironmentKey {
    static let defaultValue = CRMWordFindContext()
}

extension EnvironmentValues {
    var crmWordFind: CRMWordFindContext {
        get { self[CRMWordFindContextKey.self] }
        set { self[CRMWordFindContextKey.self] = newValue }
    }
}

struct CRMWordMatch: Equatable {
    let markID: String
    let occurrence: Int
    /// Карточка заказа, которую надо доскроллить, если она ещё не построена.
    let orderID: Int?
    /// Строка раздела «Товары»: короткая, скроллим всю строку.
    let productRowID: String?
}

enum CRMWordFind {
    /// Остальные вхождения — жёлтый маркер, текущее — чуть теплее, чтобы было видно,
    /// на каком именно слове стоят стрелки.
    static let mark = Color(red: 1, green: 0.92, blue: 0.23)
    static let currentMark = Color(red: 1, green: 0.72, blue: 0.0)

    static func cardID(_ orderID: Int) -> String { "crm-card-\(orderID)" }
    static func titleID(_ orderID: Int) -> String { "crm-o\(orderID)-title" }
    static func subtitleID(_ orderID: Int) -> String { "crm-o\(orderID)-sub" }
    static func commentID(_ orderID: Int) -> String { "crm-o\(orderID)-comment" }
    static func pinID(_ orderID: Int, _ index: Int) -> String { "crm-o\(orderID)-pin-\(index)" }
    static func itemNameID(_ orderID: Int, _ itemID: Int) -> String { "crm-o\(orderID)-i\(itemID)-name" }
    static func itemPriceID(_ orderID: Int, _ itemID: Int) -> String { "crm-o\(orderID)-i\(itemID)-price" }
    static func totalID(_ orderID: Int) -> String { "crm-o\(orderID)-total" }
    static func productNameID(_ entryID: String) -> String { "crm-p\(entryID)-name" }
    static func productMetaID(_ entryID: String) -> String { "crm-p\(entryID)-meta" }
    static func productStatusID(_ entryID: String) -> String { "crm-p\(entryID)-status" }
    static func productNoteID(_ entryID: String) -> String { "crm-p\(entryID)-note" }

    static func ranges(in text: String, query: String) -> [Range<String.Index>] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, !text.isEmpty else { return [] }
        var found: [Range<String.Index>] = []
        var start = text.startIndex
        while start < text.endIndex,
              let range = text.range(of: needle, options: [.caseInsensitive], range: start..<text.endIndex) {
            found.append(range)
            if range.upperBound <= start { break }
            start = range.upperBound
        }
        return found
    }

    static func contains(_ text: String, query: String) -> Bool {
        !ranges(in: text, query: query).isEmpty
    }

    static func marked(_ string: String, markID: String, context: CRMWordFindContext, base: Color) -> Text {
        guard context.isSearching else {
            return Text(string).foregroundColor(base)
        }
        var attributed = AttributedString(string)
        attributed.foregroundColor = base
        paint(plain: string, into: &attributed, markID: markID, context: context)
        return Text(attributed)
    }

    static func matches(
        section: CRMSection,
        orders: [HomeOrder],
        products: [CRMOrderProductEntry],
        methods: [HomeOrderMethod],
        itemStatuses: [HomeStatus],
        currency: (Int?) -> String,
        query: String
    ) -> [CRMWordMatch] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var result: [CRMWordMatch] = []
        if section == .products {
            for entry in products {
                let rowID = entry.id
                append(productName(entry), markID: productNameID(rowID), orderID: nil, productRowID: rowID, query: query, into: &result)
                append(productMeta(entry, currency: currency(entry.item.orderItemCurrencyID)), markID: productMetaID(rowID), orderID: nil, productRowID: rowID, query: query, into: &result)
                if let status = productStatusLine(item: entry.item, statuses: itemStatuses) {
                    append(status, markID: productStatusID(rowID), orderID: nil, productRowID: rowID, query: query, into: &result)
                }
                if let note = entry.item.orderItemNote,
                   !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    append(note, markID: productNoteID(rowID), orderID: nil, productRowID: rowID, query: query, into: &result)
                }
            }
            return result
        }

        let shipment = section == .shipments
        for order in orders {
            append(orderTitle(order), markID: titleID(order.id), orderID: order.id, productRowID: nil, query: query, into: &result)
            let subtitle = subtitlePlain(order: order, methods: methods)
            if !subtitle.isEmpty {
                append(subtitle, markID: subtitleID(order.id), orderID: order.id, productRowID: nil, query: query, into: &result)
            }
            let comment = order.orderInfo.trimmingCharacters(in: .whitespacesAndNewlines)
            if !comment.isEmpty {
                append(comment, markID: commentID(order.id), orderID: order.id, productRowID: nil, query: query, into: &result)
            }
            for (index, pin) in order.pinnedCommentTexts.enumerated() {
                append(pin, markID: pinID(order.id, index), orderID: order.id, productRowID: nil, query: query, into: &result)
            }
            for item in visibleItems(order: order, shipment: shipment, statuses: itemStatuses) {
                append(item.orderItemName, markID: itemNameID(order.id, item.id), orderID: order.id, productRowID: nil, query: query, into: &result)
                append(itemPricePlain(item, currency: currency(item.orderItemCurrencyID)), markID: itemPriceID(order.id, item.id), orderID: order.id, productRowID: nil, query: query, into: &result)
            }
            append(totalLine(order: order, currency: currency), markID: totalID(order.id), orderID: order.id, productRowID: nil, query: query, into: &result)
        }
        return result
    }

    static func itemStatusTitle(_ item: HomeOrderItem, statuses: [HomeStatus]) -> String {
        if let status = item.orderItemStatus, !status.isEmpty {
            return status
        }
        return statuses.first(where: { $0.id == item.orderItemStatusID })?.statusStatus ?? "Статус"
    }

    static func isCancelled(_ item: HomeOrderItem, statuses: [HomeStatus]) -> Bool {
        ["Отменен", "Не будет"].contains(itemStatusTitle(item, statuses: statuses))
    }

    static func visibleItems(order: HomeOrder, shipment: Bool, statuses: [HomeStatus]) -> [HomeOrderItem] {
        guard shipment else { return order.items }
        return order.items.filter { !isCancelled($0, statuses: statuses) }
    }

    static func subtitleText(order: HomeOrder, methods: [HomeOrderMethod], context: CRMWordFindContext) -> Text {
        let runs = subtitleRuns(order: order, methods: methods)
        let plain = runs.map(\.text).joined()
        var attributed = AttributedString(plain)
        apply(runs.map { ($0.text, $0.color, nil as Font?) }, plain: plain, to: &attributed)
        if context.isSearching {
            paint(plain: plain, into: &attributed, markID: subtitleID(order.id), context: context)
        }
        return Text(attributed)
    }

    static func itemPriceText(item: HomeOrderItem, currency: String, markID: String, context: CRMWordFindContext) -> Text {
        let quantity = itemQuantity(item)
        let tail = itemPriceTail(item, currency: currency)
        let plain = quantity + tail
        var line = AttributedString(plain)
        let quantityFont = Font.system(size: 13, weight: .bold, design: .rounded)
        let tailFont = Font.system(size: 13, weight: .medium, design: .rounded)
        apply([
            (quantity, .primary, quantityFont),
            (tail, .secondary, tailFont),
        ], plain: plain, to: &line)
        if context.isSearching {
            paint(plain: plain, into: &line, markID: markID, context: context)
        }
        return Text(line)
    }

    static func productMetaText(entry: CRMOrderProductEntry, currency: String, context: CRMWordFindContext) -> Text {
        let head = productMetaHead(entry)
        let quantity = itemQuantity(entry.item)
        let tail = productMetaTail(entry.item, currency: currency)
        let plain = head + quantity + tail
        var line = AttributedString(plain)
        let bodyFont = Font.system(size: 12, weight: .medium, design: .rounded)
        let quantityFont = Font.system(size: 12, weight: .bold, design: .rounded)
        apply([
            (head, .secondary, bodyFont),
            (quantity, .primary, quantityFont),
            (tail, .secondary, bodyFont),
        ], plain: plain, to: &line)
        if context.isSearching {
            paint(plain: plain, into: &line, markID: productMetaID(entry.id), context: context)
        }
        return Text(line)
    }

    static func productStatusLine(item: HomeOrderItem, statuses: [HomeStatus]) -> String? {
        if let supplier = item.orderItemSupplier?.trimmingCharacters(in: .whitespacesAndNewlines), !supplier.isEmpty {
            return supplier
        }
        let sourceName = item.orderItemSourceEstablishmentName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let destinationName = item.orderItemDestinationEstablishmentName?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let sourceName, !sourceName.isEmpty,
              let destinationName, !destinationName.isEmpty,
              itemStatusTitle(item, statuses: statuses) == "Перемещение" else {
            return nil
        }
        return "\(sourceName) -> \(destinationName)"
    }

    static func totalLine(order: HomeOrder, currency: (Int?) -> String) -> String {
        let totals = summarizedTotal(
            entries: order.items.map {
                (price: $0.orderItemPrice, quantity: $0.orderItemQuantity, currency: currency($0.orderItemCurrencyID))
            }
        )
        return totals.isEmpty ? "Итого: \(order.items.count) поз." : "Итого: \(totals)"
    }

    private static func append(
        _ text: String,
        markID: String,
        orderID: Int?,
        productRowID: String?,
        query: String,
        into result: inout [CRMWordMatch]
    ) {
        let count = ranges(in: text, query: query).count
        for occurrence in 0..<count {
            result.append(CRMWordMatch(
                markID: markID,
                occurrence: occurrence,
                orderID: orderID,
                productRowID: productRowID
            ))
        }
    }

    /// Стили кусков накладываются на одну строку, чтобы индексы совпали с подсветкой.
    private static func apply(_ runs: [(text: String, color: Color, font: Font?)], plain: String, to attributed: inout AttributedString) {
        var cursor = plain.startIndex
        for run in runs {
            guard !run.text.isEmpty else { continue }
            let end = plain.index(cursor, offsetBy: run.text.count)
            if let start = AttributedString.Index(cursor, within: attributed),
               let attrEnd = AttributedString.Index(end, within: attributed) {
                attributed[start..<attrEnd].foregroundColor = run.color
                if let font = run.font {
                    attributed[start..<attrEnd].font = font
                }
            }
            cursor = end
        }
    }

    private static func paint(plain: String, into attributed: inout AttributedString, markID: String, context: CRMWordFindContext) {
        for (occurrence, range) in ranges(in: plain, query: context.query).enumerated() {
            guard let start = AttributedString.Index(range.lowerBound, within: attributed),
                  let end = AttributedString.Index(range.upperBound, within: attributed) else { continue }
            let isCurrent = context.activeMarkID == markID && context.activeOccurrence == occurrence
            attributed[start..<end].backgroundColor = isCurrent ? currentMark : mark
            attributed[start..<end].foregroundColor = .black
        }
    }

    private static func orderTitle(_ order: HomeOrder) -> String {
        "Заказ №\(order.id)"
    }

    private static func productName(_ entry: CRMOrderProductEntry) -> String {
        entry.item.orderItemName
    }

    private static func subtitlePlain(order: HomeOrder, methods: [HomeOrderMethod]) -> String {
        subtitleRuns(order: order, methods: methods).map(\.text).joined()
    }

    private struct SubtitleRun {
        let text: String
        let color: Color
    }

    /// Тот же порядок и те же цвета, что у строки «Опт * Окто * СДЭК * Имя»:
    /// чёрным только канал «Опт» или «Розница».
    private static func subtitleRuns(order: HomeOrder, methods: [HomeOrderMethod]) -> [SubtitleRun] {
        let channel = trimmed(order.orderSalesChannel)
        let prominent = (channel == "Опт" || channel == "Розница") ? channel : nil
        let grayParts = [
            prominent == nil ? channel : nil,
            trimmed(order.orderEstablishmentName),
            trimmed(methodTitle(order: order, methods: methods)),
            trimmed(order.orderCustomer),
            trimmed(order.orderContactMethod),
        ].compactMap { $0 }

        var runs: [SubtitleRun] = []
        if let prominent, !prominent.isEmpty {
            runs.append(SubtitleRun(text: prominent, color: .black))
        }
        for (index, part) in grayParts.enumerated() {
            let prefix = (prominent != nil || index > 0) ? " * " : ""
            runs.append(SubtitleRun(text: prefix + part, color: .secondary))
        }
        return runs
    }

    private static func methodTitle(order: HomeOrder, methods: [HomeOrderMethod]) -> String? {
        let title = order.orderMethodName ?? methods.first(where: { $0.id == order.orderMethodID })?.orderMethodName
        guard let title, !title.isEmpty else { return nil }
        guard let orderSubMethod = order.orderSubMethod, !orderSubMethod.isEmpty else {
            return title
        }
        return "\(title) * \(orderSubMethod)"
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func itemQuantity(_ item: HomeOrderItem) -> String {
        "\(item.orderItemQuantity) шт."
    }

    private static func itemPriceTail(_ item: HomeOrderItem, currency: String) -> String {
        " * \(AppAmount.grouped(item.orderItemPrice))\(currency)"
    }

    private static func itemPricePlain(_ item: HomeOrderItem, currency: String) -> String {
        itemQuantity(item) + itemPriceTail(item, currency: currency)
    }

    private static func productMeta(_ entry: CRMOrderProductEntry, currency: String) -> String {
        productMetaHead(entry) + itemQuantity(entry.item) + productMetaTail(entry.item, currency: currency)
    }

    private static func productMetaHead(_ entry: CRMOrderProductEntry) -> String {
        let channel = trimmed(entry.order.orderSalesChannel).map { "\($0) * " } ?? ""
        let establishment = trimmed(entry.order.orderEstablishmentName) ?? "Без точки"
        return "Заказ №\(entry.order.id) * \(channel)\(establishment) * "
    }

    private static func productMetaTail(_ item: HomeOrderItem, currency: String) -> String {
        " * \(AppAmount.grouped(item.orderItemPrice))\(currency)"
    }
}
