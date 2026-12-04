// Список позиций на экране заказа.

import SwiftUI
import UIKit

struct OrderDocumentItemsSection: View {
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
