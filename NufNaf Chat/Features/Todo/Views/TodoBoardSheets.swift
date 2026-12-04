// Списки задач и выбор заказа.

import SwiftUI
import UIKit

// MARK: - Списки: добавление и переименование

struct TodoListEditor: Identifiable {
    enum Mode {
        case create
        case rename(TodoListItem)
    }

    let id = UUID()
    let mode: Mode

    var title: String {
        switch mode {
        case .create: return "Новый список"
        case .rename: return "Переименовать список"
        }
    }

    var initialName: String {
        switch mode {
        case .create: return ""
        case let .rename(list): return list.name
        }
    }
}

struct TodoListEditorSheet: View {
    let editor: TodoListEditor
    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(editor.title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            TextField("", text: $name, prompt: Text("Название").foregroundStyle(Color.white.opacity(0.4)))
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .tint(.white)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit(submit)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Button(action: submit) {
                Text("Сохранить")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppTheme.primaryButtonText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(AppTheme.primaryButtonBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black.ignoresSafeArea())
        .presentationDetents([.height(230)])
        .presentationBackground(Color.black)
        .onAppear {
            name = editor.initialName
            isFocused = true
        }
    }

    private func submit() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSubmit(trimmed)
        dismiss()
    }
}

// MARK: - Вспомогательное

/// Лента разделов — горизонтальный скролл внутри горизонтального пейджера экранов.
/// По умолчанию UIKit на краю ленты передаёт жест пейджеру, и экран дёргается в
/// сторону соседней страницы. Находим оба скролла (ближайший вверх — лента,
/// следующий — пейджер) и требуем от пейджера дождаться отказа ленты: жест,
/// начатый на ленте, страницу больше не листает. Свайп с любого другого места
/// экрана работает как раньше — зависимость действует только на те касания,
/// которые получила лента.
struct TodoChipScrollPagerGuard: UIViewRepresentable {
    final class Coordinator {
        var applied = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        DispatchQueue.main.async { Self.apply(from: view, coordinator: context.coordinator) }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard !context.coordinator.applied else { return }
        DispatchQueue.main.async { Self.apply(from: uiView, coordinator: context.coordinator) }
    }

    private static func apply(from view: UIView, coordinator: Coordinator) {
        guard !coordinator.applied else { return }

        var scrollViews: [UIScrollView] = []
        var candidate = view.superview
        while let current = candidate, scrollViews.count < 2 {
            if let scrollView = current as? UIScrollView {
                scrollViews.append(scrollView)
            }
            candidate = current.superview
        }
        guard scrollViews.count == 2 else { return }

        let chipScroll = scrollViews[0]
        let pager = scrollViews[1]
        // Лента должна пружинить, а не упираться: пружина = жест обработан ею самой.
        chipScroll.bounces = true
        chipScroll.alwaysBounceHorizontal = true
        pager.panGestureRecognizer.require(toFail: chipScroll.panGestureRecognizer)
        coordinator.applied = true
    }
}

struct TodoRowHeightKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]

    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Метки переносятся на следующую строку, когда не помещаются в ширину карточки.
struct TodoFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth > 0, rowWidth + spacing + size.width > maxWidth {
                totalHeight += rowHeight + spacing
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth += rowWidth > 0 ? spacing + size.width : size.width
                rowHeight = max(rowHeight, size.height)
            }
        }

        return CGSize(width: maxWidth == .infinity ? rowWidth : maxWidth, height: totalHeight + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}


// MARK: - Выбор заказа для задачи

/// Окно выбора заказа: поиск по номеру (и по клиенту). Заказов тысячи, поэтому без
/// запроса показываем последние, а по номеру ищем по всем из ленты. Номер, которого
/// нет в ленте (старый заказ), всё равно можно привязать — доступ проверит сервер.
struct TodoOrderPickerSheet: View {
    private static let sheetBackground = Color(red: 0.95, green: 0.95, blue: 0.97)

    let orders: [HomeOrder]
    let selectedOrderID: Int?
    let onSelect: (Int?) -> Void
    let onClose: () -> Void

    @State private var query = ""
    @FocusState private var isSearchFocused: Bool

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "№", with: "")
    }

    private var results: [HomeOrder] {
        let sorted = orders.sorted { $0.id > $1.id }
        let q = trimmedQuery
        guard !q.isEmpty else { return Array(sorted.prefix(50)) }
        if q.allSatisfy(\.isNumber) {
            // Точное совпадение номера — первым, дальше номера, начинающиеся с запроса.
            let exact = sorted.filter { String($0.id) == q }
            let prefixed = sorted.filter { String($0.id) != q && String($0.id).hasPrefix(q) }
            return Array((exact + prefixed).prefix(100))
        }
        let lowered = q.lowercased()
        return Array(sorted.filter { $0.orderCustomer.lowercased().contains(lowered) }.prefix(100))
    }

    /// Введён номер, которого нет в ленте — предлагаем привязать его напрямую.
    private var manualOrderID: Int? {
        let q = trimmedQuery
        guard !q.isEmpty, q.allSatisfy(\.isNumber), let id = Int(q), id > 0 else { return nil }
        return orders.contains(where: { $0.id == id }) ? nil : id
    }

    var body: some View {
        VStack(spacing: 0) {
            // Шапка со своим полем поиска. Системный .searchable при фокусе
            // перестраивает навбар с анимацией, и в тёмном приложении на миг
            // проступал чёрный фон — обычное поле так не делает.
            VStack(spacing: 10) {
                HStack {
                    Text("Заказ")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                    Spacer()
                    Button("Отмена", action: onClose)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(TodoPalette.order)
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField("", text: $query, prompt: Text("Номер заказа или клиент").foregroundStyle(Color.secondary))
                        .keyboardType(.numbersAndPunctuation)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($isSearchFocused)
                        .submitLabel(.done)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 10)

            List {
                if let manualOrderID {
                    Section {
                        Button {
                            onSelect(manualOrderID)
                        } label: {
                            Label("Привязать заказ №\(manualOrderID)", systemImage: "link")
                                .foregroundStyle(Color.black)
                        }
                    } footer: {
                        Text("Заказа нет в загруженной ленте — привязать по номеру.")
                    }
                }

                Section {
                    if trimmedQuery.isEmpty {
                        Button {
                            onSelect(nil)
                        } label: {
                            row(title: "Без заказа", subtitle: nil, isSelected: selectedOrderID == nil)
                        }
                    }
                    ForEach(results) { order in
                        Button {
                            onSelect(order.id)
                        } label: {
                            row(
                                title: "№\(order.id)",
                                subtitle: order.orderCustomer.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
                                isSelected: selectedOrderID == order.id
                            )
                        }
                    }
                } header: {
                    if trimmedQuery.isEmpty {
                        Text("Последние заказы")
                    }
                }

                if !trimmedQuery.isEmpty, results.isEmpty, manualOrderID == nil {
                    Text("Ничего не найдено")
                        .foregroundStyle(.secondary)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            // Кнопки в списке иначе красятся акцентом (синим).
            .tint(Color.black)
        }
        .background(Self.sheetBackground)
        // Светлое окно в тёмном приложении — как форма задачи и создания заказа.
        // Фон — фиксированный цвет: системный подстроился бы под тёмную тему.
        .environment(\.colorScheme, .light)
        .onAppear { isSearchFocused = true }
    }

    private func row(title: String, subtitle: String?, isSelected: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.black)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.black)
                        .lineLimit(1)
                }
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundStyle(TodoPalette.order)
            }
        }
        .contentShape(Rectangle())
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
