// Раскрытая карточка задачи.

import SwiftUI

// MARK: - Раскрытая карточка задачи

struct TodoTaskCard: View {
    @Binding var item: TodoItem
    let lists: [TodoListItem]
    var orders: [HomeOrder] = []
    var participants: [ChatParticipant] = []
    /// Перейти в привязанный заказ; nil — нет прав СРМ, кнопку не показываем.
    var onOpenOrder: ((Int) -> Void)? = nil
    /// Выбор заказа — окно рисует доска поверх всего экрана задач (карточка внутри
    /// списка его бы обрезала).
    var onPickOrder: () -> Void = {}
    let onToggleCompleted: () -> Void
    let onDelete: () -> Void

    @State private var newTagText = ""
    @State private var newSubtaskText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                TodoCheckbox(isOn: item.completed, action: onToggleCompleted)

                TextField("", text: $item.title, prompt: Text("Название").foregroundStyle(Color.secondary), axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary)
            }

            TextField("", text: noteBinding, prompt: Text("Заметка").foregroundStyle(Color.secondary), axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(Color.primary.opacity(0.86))
                .lineLimit(1...6)

            divider

            dateRow(
                title: "Когда",
                icon: "calendar",
                tint: item.isToday ? TodoPalette.today : Color.secondary,
                defaultHour: 9,
                date: doDateBinding
            )

            dateRow(
                title: "Дедлайн",
                icon: "flag.fill",
                tint: item.isDeadlineOverdue ? Color.red : Color.secondary,
                defaultHour: 18,
                date: deadlineBinding
            )

            HStack(spacing: 10) {
                Toggle(isOn: $item.someday) {
                    Label("Когда-нибудь", systemImage: "moon.zzz")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.primary.opacity(0.86))
                }
                .toggleStyle(.switch)
                .tint(TodoPalette.checked)
            }

            listPicker

            orderPicker

            assigneesPicker

            divider

            tagsEditor

            divider

            subtasksEditor

            Button(role: .destructive, action: onDelete) {
                Label("Удалить задачу", systemImage: "trash")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppTheme.dangerText)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.4), lineWidth: 1)
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(Color(uiColor: .separator).opacity(0.34))
            .frame(height: 1)
    }

    private var noteBinding: Binding<String> {
        Binding(
            get: { item.note ?? "" },
            set: { item.note = $0.isEmpty ? nil : $0 }
        )
    }

    private var doDateBinding: Binding<Date?> {
        Binding(
            get: { item.doMoment },
            set: { item.doAt = TodoDay.string(from: $0) }
        )
    }

    private var deadlineBinding: Binding<Date?> {
        Binding(
            get: { item.deadlineMoment },
            set: { item.deadlineAt = TodoDay.string(from: $0) }
        )
    }

    @ViewBuilder
    private func dateRow(title: String, icon: String, tint: Color, defaultHour: Int, date: Binding<Date?>) -> some View {
        HStack(spacing: 10) {
            Label {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.86))
            } icon: {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(tint)
            }

            Spacer(minLength: 0)

            if let value = date.wrappedValue {
                DatePicker(
                    "",
                    selection: Binding(get: { value }, set: { date.wrappedValue = $0 }),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.colorScheme, .light)

                Button {
                    date.wrappedValue = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    date.wrappedValue = TodoDay.defaultMoment(hour: defaultHour)
                } label: {
                    Text("Поставить")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.primary.opacity(0.86))
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var listPicker: some View {
        HStack(spacing: 10) {
            Label {
                Text("Список")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.86))
            } icon: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.secondary)
            }

            Spacer(minLength: 0)

            Menu {
                Button("Без списка") { item.listID = nil }
                ForEach(lists) { list in
                    Button(list.name) { item.listID = list.id }
                }
            } label: {
                Text(currentListName)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.86))
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Color.primary.opacity(0.07), in: Capsule())
            }
        }
    }

    /// Привязка к заказу: задача становится общей — её увидит любой, кому виден заказ.
    private var orderPicker: some View {
        HStack(spacing: 10) {
            Label {
                Text("Заказ")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.86))
            } icon: {
                Image(systemName: "shippingbox")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(item.orderID == nil ? Color.secondary : TodoPalette.order)
            }

            Spacer(minLength: 0)

            // «Открыть» — перед номером заказа.
            if let orderID = item.orderID, let onOpenOrder {
                Button {
                    onOpenOrder(orderID)
                } label: {
                    Label("Открыть", systemImage: "arrow.up.right")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(TodoPalette.order, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Открыть заказ №\(orderID)")
            }

            // Выбор — окном с поиском по номеру: заказов тысячи, меню их не вмещает.
            Button {
                onPickOrder()
            } label: {
                Text(currentOrderTitle)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.86))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Color.primary.opacity(0.07), in: Capsule())
            }
            .buttonStyle(.plain)

        }
    }

    private func orderTitle(_ order: HomeOrder) -> String {
        let customer = order.orderCustomer.trimmingCharacters(in: .whitespacesAndNewlines)
        return customer.isEmpty ? "№\(order.id)" : "№\(order.id) · \(customer)"
    }

    private var currentOrderTitle: String {
        guard let orderID = item.orderID else { return "Без заказа" }
        if let order = orders.first(where: { $0.id == orderID }) {
            return orderTitle(order)
        }
        return "№\(orderID)"
    }

    /// Ответственные: несколько человек, каждому при назначении уходит пуш.
    private var assigneesPicker: some View {
        HStack(alignment: .top, spacing: 10) {
            Label {
                Text("Ответственные")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.86))
            } icon: {
                Image(systemName: "person.2")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.secondary)
            }

            Spacer(minLength: 0)

            Menu {
                ForEach(participants) { participant in
                    Button {
                        toggleAssignee(participant)
                    } label: {
                        if item.assignees.contains(where: { $0.id == participant.id }) {
                            Label(participant.displayName, systemImage: "checkmark")
                        } else {
                            Text(participant.displayName)
                        }
                    }
                }
            } label: {
                Text(currentAssigneesTitle)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.86))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Color.primary.opacity(0.07), in: Capsule())
            }
        }
    }

    private var currentAssigneesTitle: String {
        guard !item.assignees.isEmpty else { return "Не назначены" }
        return item.assignees.map(\.shortName).joined(separator: ", ")
    }

    private func toggleAssignee(_ participant: ChatParticipant) {
        if let index = item.assignees.firstIndex(where: { $0.id == participant.id }) {
            item.assignees.remove(at: index)
        } else {
            item.assignees.append(
                TodoAssignee(
                    id: participant.id,
                    login: participant.userLogin,
                    firstName: participant.userFirstName,
                    secondName: participant.userSecondName
                )
            )
        }
    }

    private var currentListName: String {
        guard let listID = item.listID, let list = lists.first(where: { $0.id == listID }) else {
            return "Без списка"
        }
        return list.name
    }

    private var tagsEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Метки")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.secondary)

            if !item.tags.isEmpty {
                TodoFlowLayout(spacing: 6) {
                    ForEach(item.tags, id: \.self) { tag in
                        HStack(spacing: 4) {
                            Text(tag)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.primary.opacity(0.86))

                            Button {
                                item.tags.removeAll { $0 == tag }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Color.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                    }
                }
            }

            TextField("", text: $newTagText, prompt: Text("Добавить метку").foregroundStyle(Color.secondary.opacity(0.7)))
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Color.primary)
                .submitLabel(.done)
                .onSubmit {
                    let tag = newTagText.trimmingCharacters(in: .whitespacesAndNewlines)
                    newTagText = ""
                    guard !tag.isEmpty, !item.tags.contains(tag) else { return }
                    item.tags.append(tag)
                }
        }
    }

    private var subtasksEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Подзадачи")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.secondary)

            ForEach(Array(item.subtasks.enumerated()), id: \.offset) { index, subtask in
                HStack(spacing: 10) {
                    Button {
                        item.subtasks[index].done.toggle()
                    } label: {
                        Image(systemName: subtask.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(subtask.done ? TodoPalette.checked : Color.primary.opacity(0.3))
                    }
                    .buttonStyle(.plain)

                    TextField("", text: Binding(
                        get: { item.subtasks[index].title },
                        set: { item.subtasks[index].title = $0 }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(subtask.done ? Color.secondary : Color.primary)
                    .strikethrough(subtask.done, color: Color.secondary)

                    Button {
                        item.subtasks.remove(at: index)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.3))

                TextField("", text: $newSubtaskText, prompt: Text("Новая подзадача").foregroundStyle(Color.secondary.opacity(0.7)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.primary)
                    .submitLabel(.done)
                    .onSubmit {
                        let title = newSubtaskText.trimmingCharacters(in: .whitespacesAndNewlines)
                        newSubtaskText = ""
                        guard !title.isEmpty else { return }
                        // id локальной подзадачи не важен: бэкенд переписывает список целиком.
                        item.subtasks.append(TodoSubtask(id: -(item.subtasks.count + 1), title: title, done: false, position: item.subtasks.count))
                    }
            }
        }
    }
}
