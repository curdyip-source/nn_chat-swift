// Лента, карточка и листы экрана задач.

import SwiftUI
import UIKit

// MARK: - Лента разделов

struct TodoSectionChipBar: View {
    @Binding var selection: TodoSection
    @Binding var isScrolling: Bool
    let lists: [TodoListItem]
    let openCount: (TodoSection) -> Int
    let onAddList: () -> Void
    let onRenameList: (TodoListItem) -> Void
    let onDeleteList: (TodoListItem) -> Void

    var body: some View {
        HStack(spacing: 8) {
            // «Заказы» закреплены слева и не уезжают: общая работа команды всегда
            // на виду, скроллится только личная часть ленты.
            chip(
                title: TodoSmartList.orders.title,
                icon: TodoSmartList.orders.icon,
                count: openCount(.smart(.orders)),
                isSelected: selection == .smart(.orders),
                accent: TodoPalette.order
            ) {
                selection = .smart(.orders)
            }

            scrollableChips
        }
        .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
    }

    private var scrollableChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(TodoSmartList.allCases.filter { $0 != .orders }) { smart in
                    chip(
                        title: smart.title,
                        icon: smart.icon,
                        count: openCount(.smart(smart)),
                        isSelected: selection == .smart(smart)
                    ) {
                        selection = .smart(smart)
                    }
                }

                ForEach(lists) { list in
                    chip(
                        title: list.name,
                        icon: "list.bullet",
                        count: openCount(.list(list.id)),
                        isSelected: selection == .list(list.id)
                    ) {
                        selection = .list(list.id)
                    }
                    .contextMenu {
                        Button {
                            onRenameList(list)
                        } label: {
                            Label("Переименовать", systemImage: "pencil")
                        }

                        Button(role: .destructive) {
                            if selection == .list(list.id) { selection = .smart(.inbox) }
                            onDeleteList(list)
                        } label: {
                            Label("Удалить список", systemImage: "trash")
                        }
                    }
                }

                Button(action: onAddList) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppTheme.secondaryButtonText)
                        .frame(width: 38, height: 34)
                        .background(AppTheme.secondaryButtonBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Новый список")
            }
            // Лента всегда пружинит по горизонтали: упёршись в край, она сама
            // отрабатывает жест и не отдаёт его пейджеру экранов.
            .background(TodoChipScrollPagerGuard())
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.always, axes: .horizontal)
        // Сам скролл и сообщает, когда он в работе: флаг снимается самой лентой,
        // застрять во включённом состоянии он не может.
        .onScrollPhaseChange { _, phase in
            isScrolling = phase != .idle
        }
    }

    private func chip(
        title: String,
        icon: String,
        count: Int,
        isSelected: Bool,
        accent: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))

                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(1)

                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(foreground(isSelected: isSelected, accent: accent).opacity(0.6))
                }
            }
            .foregroundStyle(foreground(isSelected: isSelected, accent: accent))
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(
                background(isSelected: isSelected, accent: accent),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    /// Акцентный чипс («Заказы») выделен и в невыбранном состоянии — своим цветом,
    /// а не общим серым.
    private func background(isSelected: Bool, accent: Color?) -> Color {
        guard let accent else {
            return isSelected ? AppTheme.primaryButtonBackground : AppTheme.secondaryButtonBackground
        }
        return isSelected ? accent : accent.opacity(0.24)
    }

    private func foreground(isSelected: Bool, accent: Color?) -> Color {
        guard accent != nil else {
            return isSelected ? AppTheme.primaryButtonText : AppTheme.secondaryButtonText
        }
        return .white
    }
}

// MARK: - Свёрнутая строка задачи

struct TodoTaskRow: View {
    let item: TodoItem
    let listName: String?
    let showsListName: Bool
    var showsOrder: Bool = false
    let isDragging: Bool
    let onToggleCompleted: () -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TodoCheckbox(isOn: item.completed, action: onToggleCompleted)

            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(item.completed ? Color.secondary : Color.primary)
                    .strikethrough(item.completed, color: Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !metaChips.isEmpty || !item.tags.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(metaChips) { chip in
                            HStack(spacing: 4) {
                                Image(systemName: chip.icon)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(chip.tint)
                                if let text = chip.text {
                                    Text(text)
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundStyle(chip.tint)
                                }
                            }
                        }

                        ForEach(item.tags, id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.07), in: Capsule())
                        }

                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(isDragging ? 0.5 : 0.28), lineWidth: 1)
        )
        .scaleEffect(isDragging ? 1.02 : 1)
        .shadow(color: Color.black.opacity(isDragging ? 0.45 : 0), radius: 16, y: 8)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture(perform: onOpen)
    }

    private struct MetaChip: Identifiable {
        let id: String
        let icon: String
        let text: String?
        let tint: Color
    }

    private var metaChips: [MetaChip] {
        var chips: [MetaChip] = []

        if item.isToday {
            // Жёлтая звёздочка — «сегодня». Оттенок притемнён: чистый yellow на светлой
            // карточке почти не читается.
            chips.append(MetaChip(id: "today", icon: "star.fill", text: nil, tint: TodoPalette.today))
        } else if let doDay = item.doMoment {
            chips.append(MetaChip(id: "do", icon: "calendar", text: TodoDay.shortTitle(for: doDay), tint: Color.secondary))
        }

        if let deadline = item.deadlineMoment {
            chips.append(
                MetaChip(
                    id: "deadline",
                    icon: "flag.fill",
                    text: TodoDay.shortTitle(for: deadline),
                    tint: item.isDeadlineOverdue ? Color.red : Color.secondary
                )
            )
        }

        if !item.subtasks.isEmpty {
            chips.append(
                MetaChip(
                    id: "subtasks",
                    icon: "checklist",
                    text: "\(item.doneSubtaskCount)/\(item.subtasks.count)",
                    tint: Color.secondary
                )
            )
        }

        if item.hasNote {
            chips.append(MetaChip(id: "note", icon: "text.alignleft", text: nil, tint: Color.secondary))
        }

        if showsListName, let listName {
            chips.append(MetaChip(id: "list", icon: "list.bullet", text: listName, tint: Color.secondary))
        }

        if showsOrder, let orderID = item.orderID {
            chips.append(MetaChip(id: "order", icon: "shippingbox", text: "№\(orderID)", tint: TodoPalette.order))
        }

        for assignee in item.assignees {
            chips.append(MetaChip(id: "assignee-\(assignee.id)", icon: "person", text: assignee.shortName, tint: Color.secondary))
        }

        return chips
    }
}

/// Акценты светлых карточек задач.
enum TodoPalette {
    static let today = Color(red: 0.85, green: 0.62, blue: 0.05)
    static let checked = Color(red: 0.96, green: 0.44, blue: 0.27)
    // Заказ — нейтральный тёмный, в монохромном стиле приложения.
    static let order = Color(red: 0.16, green: 0.17, blue: 0.20)
}

struct TodoCheckbox: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(isOn ? 0 : 0.32), lineWidth: 1.6)
                    .frame(width: 22, height: 22)

                if isOn {
                    Circle()
                        .fill(TodoPalette.checked)
                        .frame(width: 22, height: 22)

                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
