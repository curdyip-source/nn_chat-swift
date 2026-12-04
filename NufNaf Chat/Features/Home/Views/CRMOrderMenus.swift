// Статусы, оплата и меню карточек СРМ.

import SwiftUI
import UIKit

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
