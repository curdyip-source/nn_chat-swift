//
//  TodoBoardView.swift
//  NufNaf Chat
//
//  Экран «Задачи» — менеджер задач в духе Things, адаптированный под телефон:
//  боковая панель разделов превращена в горизонтальную ленту чипсов над списком
//  (смарт-списки, затем пользовательские), карточка задачи раскрывается прямо в
//  списке, порядок меняется удержанием и перетаскиванием.
//

import SwiftUI

struct TodoBoardView: View {
    /// Пока лента разделов едет, пейджер экранов выключается: иначе, упёршись в
    /// край, лента передаёт остаток жеста ему (scroll chaining) и экран дёргается
    /// в сторону соседней страницы.
    @Binding var isSectionBarScrolling: Bool
    /// Заказы, доступные пользователю (из ленты) — для привязки задачи к заказу.
    var orders: [HomeOrder] = []
    /// Кого можно назначить ответственным — участники чата, включая системных.
    var participants: [ChatParticipant] = []
    /// Тик изменений задач из карточки заказа: по нему доска перечитывается сразу,
    /// не дожидаясь перезахода в приложение.
    var externalTodoRevision: Int = 0
    /// Экран сейчас открыт (пейджер стоит на «Задачах») — на входе освежаем доску,
    /// чтобы увидеть задачи, заведённые с другого устройства.
    var isVisible: Bool = false
    /// Ревизия ленты чата: по ней видно, что с сервера что-то приехало. Пока экран
    /// открыт, доска подтягивается по этому сигналу — так задачи, заведённые
    /// коллегой, появляются без ухода с экрана.
    var feedRevision: Int = 0

    @EnvironmentObject private var session: AppSession
    @StateObject private var store = TodoStore()

    @State private var selectedSection: TodoSection = .smart(.today)
    /// Раскрытая задача и её редактируемая копия: правки применяются к копии и
    /// сохраняются при сворачивании карточки.
    @State private var draft: TodoItem?
    @State private var isQuickAddPresented = false
    @State private var isOrderPickerPresented = false
    @State private var quickAddTitle = ""
    @FocusState private var isQuickAddFocused: Bool
    @State private var listEditor: TodoListEditor?

    // Перетаскивание: порядок текущего раздела «на лету» + смещение поднятой строки.
    @State private var draggingID: Int?
    @State private var dragOrder: [Int] = []
    @State private var dragOffset: CGFloat = 0
    @State private var dragBaseline: CGFloat = 0
    @State private var rowHeights: [Int: CGFloat] = [:]
    /// Лента дёргает ревизию на каждой синхронизации — доску перечитываем не чаще
    /// раза в 10 секунд, чтобы не ходить в сеть впустую.
    @State private var lastFeedRefreshAt = Date.distantPast

    private let rowSpacing: CGFloat = 10

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 12) {
                TodoSectionChipBar(
                    selection: $selectedSection,
                    isScrolling: $isSectionBarScrolling,
                    lists: store.lists,
                    openCount: { store.openCount(in: $0) },
                    onAddList: { listEditor = TodoListEditor(mode: .create) },
                    onRenameList: { list in listEditor = TodoListEditor(mode: .rename(list)) },
                    onDeleteList: { list in
                        Task { await store.deleteList(accessToken: session.currentAccessToken, listID: list.id) }
                    }
                )
                taskList
            }
            .padding(.top, 12)

            if canQuickAdd {
                addButton
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if isQuickAddPresented {
                quickAddOverlay
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: isQuickAddPresented)
        // Выбор заказа для раскрытой задачи — как форма создания заказа: карточка
        // снизу с отступами, на 90% высоты, поверх затемнения.
        .overlay {
            if isOrderPickerPresented, draft != nil {
                GeometryReader { proxy in
                    ZStack(alignment: .bottom) {
                        Color.black.opacity(0.24)
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture { isOrderPickerPresented = false }

                        TodoOrderPickerSheet(
                            orders: orders,
                            selectedOrderID: draft?.orderID,
                            onSelect: { orderID in
                                draft?.orderID = orderID
                                isOrderPickerPresented = false
                            },
                            onClose: { isOrderPickerPresented = false }
                        )
                        .frame(maxWidth: .infinity)
                        .frame(maxHeight: proxy.size.height * 0.9)
                        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                        .shadow(color: .black.opacity(0.16), radius: 24, x: 0, y: -4)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: isOrderPickerPresented)
        .onChange(of: draft?.id) { _, _ in isOrderPickerPresented = false }
        .sheet(item: $listEditor) { editor in
            TodoListEditorSheet(editor: editor) { name in
                Task {
                    switch editor.mode {
                    case .create:
                        await store.addList(accessToken: session.currentAccessToken, name: name)
                    case let .rename(list):
                        await store.renameList(accessToken: session.currentAccessToken, listID: list.id, name: name)
                    }
                }
            }
        }
        .task {
            store.currentUserID = session.currentUser?.userID
            await store.loadIfNeeded(accessToken: session.currentAccessToken)
        }
        .onChange(of: session.currentUser?.userID) { _, userID in
            store.currentUserID = userID
        }
        .onChange(of: externalTodoRevision) { _, _ in
            Task { await store.refreshIfLoaded(accessToken: session.currentAccessToken) }
        }
        .onChange(of: isVisible) { _, visible in
            guard visible else { return }
            lastFeedRefreshAt = Date()
            Task { await store.refreshIfLoaded(accessToken: session.currentAccessToken) }
        }
        .onChange(of: feedRevision) { _, _ in
            guard isVisible, Date().timeIntervalSince(lastFeedRefreshAt) > 10 else { return }
            lastFeedRefreshAt = Date()
            Task { await store.refreshIfLoaded(accessToken: session.currentAccessToken) }
        }
        .onChange(of: selectedSection) { _, _ in
            dismissKeyboard()
            collapseCard()
        }
    }

    /// Поля живут внутри карточки и оверлея быстрого добавления, каждое со своим
    /// фокусом, поэтому снимаем первого ответчика глобально — как это делает
    /// HomeView на старте свайпа между экранами.
    private func dismissKeyboard() {
        isQuickAddFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: - Список задач

    private var taskList: some View {
        ScrollView {
            LazyVStack(spacing: rowSpacing) {
                if let errorMessage = store.errorMessage, !errorMessage.isEmpty {
                    Text(errorMessage)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppTheme.dangerText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if store.isLoading && store.items.isEmpty {
                    Text("Загружаем задачи...")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppTheme.mutedText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 12)
                } else if visibleItems.isEmpty {
                    Text(emptyStateTitle)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(AppTheme.mutedText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 12)
                } else {
                    ForEach(visibleItems) { item in
                        row(for: item)
                    }
                }
            }
            .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
            .padding(.top, 4)
            // Запас снизу, чтобы последняя задача не пряталась под круглой кнопкой.
            .padding(.bottom, 110)
            // Подложка под строками: тап мимо карточки сворачивает её и сохраняет правки.
            // Именно подложкой, а не жестом на всём списке — иначе тап по полю внутри
            // карточки закрывал бы её же.
            .background(
                Color.black.opacity(0.0001)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        dismissKeyboard()
                        collapseCard()
                    }
            )
            .animation(.easeOut(duration: 0.22), value: store.items)
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(draggingID != nil)
        // Свайп по списку убирает клавиатуру — как в чате и СРМ.
        .scrollDismissesKeyboard(.interactively)
        .coordinateSpace(name: "todoRows")
    }

    @ViewBuilder
    private func row(for item: TodoItem) -> some View {
        let isExpanded = draft?.id == item.id
        Group {
            if isExpanded, let binding = draftBinding {
                TodoTaskCard(
                    item: binding,
                    lists: store.lists,
                    orders: orders,
                    participants: participants,
                    // Как в чате: без прав СРМ карточку заказа не открываем.
                    onOpenOrder: session.hasSectionAccess("crm") ? { orderID in
                        // Сохраняем правки задачи и сворачиваем её — заказ открывается поверх.
                        collapseCard(save: true)
                        session.openDocument(kind: "order", id: orderID)
                    } : nil,
                    onPickOrder: { isOrderPickerPresented = true },
                    onToggleCompleted: { toggleCompleted(item) },
                    onDelete: {
                        collapseCard(save: false)
                        Task { await store.delete(accessToken: session.currentAccessToken, item: item) }
                    }
                )
            } else {
                TodoTaskRow(
                    item: item,
                    listName: item.listID.flatMap { store.listName(for: $0) },
                    showsListName: selectedSection.listID == nil,
                    showsOrder: true,
                    isDragging: draggingID == item.id,
                    onToggleCompleted: { toggleCompleted(item) },
                    onOpen: { expandCard(item) }
                )
                .gesture(dragGesture(for: item), isEnabled: isReorderable)
            }
        }
        // Карточки задач — светлые, как карточки заказов в СРМ: на чёрном фоне
        // страницы они так отделяются друг от друга.
        .environment(\.colorScheme, .light)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: TodoRowHeightKey.self, value: [item.id: proxy.size.height])
            }
        )
        .offset(y: draggingID == item.id ? dragOffset : 0)
        .zIndex(draggingID == item.id ? 1 : 0)
        .onPreferenceChange(TodoRowHeightKey.self) { heights in
            rowHeights.merge(heights) { _, new in new }
        }
    }

    private var draftBinding: Binding<TodoItem>? {
        guard draft != nil else { return nil }
        return Binding(
            get: { draft ?? TodoItem(id: 0, listID: nil, orderID: nil, ownerUserID: nil, assignees: [], title: "", note: nil, doAt: nil, deadlineAt: nil, someday: false, tags: [], completed: false, archived: false, position: 0, subtasks: []) },
            set: { draft = $0 }
        )
    }

    private var visibleItems: [TodoItem] {
        let items = store.items(in: selectedSection)
        guard draggingID != nil, !dragOrder.isEmpty else { return items }
        // Во время перетаскивания порядок берём из локальной копии.
        return dragOrder.compactMap { id in items.first(where: { $0.id == id }) }
    }

    private var emptyStateTitle: String {
        switch selectedSection {
        case .smart(.inbox): return "Во «Входящих» пусто — быстро добавьте задачу кнопкой «+»"
        case .smart(.today): return "На сегодня задач нет"
        case .smart(.planned): return "Ничего не запланировано"
        case .smart(.orders): return "К заказам пока не привязано ни одной задачи"
        case .smart(.someday): return "Список «Когда-нибудь» пуст"
        case .smart(.archive): return "Архив пуст"
        case .list: return "В этом списке пока нет задач"
        }
    }

    // MARK: - Карточка

    private func expandCard(_ item: TodoItem) {
        if let draft, draft.id != item.id {
            persist(draft)
        }
        withAnimation(.easeOut(duration: 0.18)) {
            draft = item
        }
    }

    private func collapseCard(save: Bool = true) {
        guard let current = draft else { return }
        if save { persist(current) }
        withAnimation(.easeOut(duration: 0.18)) {
            draft = nil
        }
    }

    private func persist(_ item: TodoItem) {
        let trimmed = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task { await store.save(accessToken: session.currentAccessToken, item: item) }
    }

    // MARK: - Выполнение

    private func toggleCompleted(_ item: TodoItem) {
        let completed = !item.completed
        if draft?.id == item.id {
            draft?.completed = completed
        }
        Task {
            await store.setCompleted(accessToken: session.currentAccessToken, item: item, completed: completed)
            guard completed else { return }
            // Пара секунд зачёркнутой задачи на месте — и она уезжает в архив.
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let fresh = store.items.first(where: { $0.id == item.id }), fresh.completed, !fresh.archived else { return }
            if draft?.id == item.id { collapseCard(save: false) }
            await store.archive(accessToken: session.currentAccessToken, item: fresh)
        }
    }

    // MARK: - Перетаскивание

    private func dragGesture(for item: TodoItem) -> some Gesture {
        LongPressGesture(minimumDuration: 0.32)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("todoRows")))
            .onChanged { value in
                switch value {
                case .first:
                    break
                case let .second(_, drag):
                    if draggingID == nil {
                        beginDrag(item)
                    }
                    guard let drag else { return }
                    updateDrag(translation: drag.translation.height)
                }
            }
            .onEnded { _ in endDrag() }
    }

    private func beginDrag(_ item: TodoItem) {
        dismissKeyboard()
        collapseCard()
        dragOrder = store.items(in: selectedSection).map(\.id)
        draggingID = item.id
        dragBaseline = 0
        dragOffset = 0
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func updateDrag(translation: CGFloat) {
        guard let draggingID, let index = dragOrder.firstIndex(of: draggingID) else { return }
        dragOffset = translation - dragBaseline

        // Пересекли половину соседней строки — меняемся с ней местами, а базовую
        // точку сдвигаем на её высоту, чтобы строка осталась «приклеена» к пальцу.
        if dragOffset > 0, index + 1 < dragOrder.count {
            let neighbour = dragOrder[index + 1]
            let step = (rowHeights[neighbour] ?? 64) + rowSpacing
            if dragOffset > step * 0.6 {
                withAnimation(.easeInOut(duration: 0.16)) {
                    dragOrder.swapAt(index, index + 1)
                }
                dragBaseline += step
                dragOffset = translation - dragBaseline
            }
        } else if dragOffset < 0, index > 0 {
            let neighbour = dragOrder[index - 1]
            let step = (rowHeights[neighbour] ?? 64) + rowSpacing
            if -dragOffset > step * 0.6 {
                withAnimation(.easeInOut(duration: 0.16)) {
                    dragOrder.swapAt(index, index - 1)
                }
                dragBaseline -= step
                dragOffset = translation - dragBaseline
            }
        }
    }

    private func endDrag() {
        guard draggingID != nil else { return }
        let order = dragOrder
        withAnimation(.easeOut(duration: 0.18)) {
            draggingID = nil
            dragOffset = 0
            dragBaseline = 0
        }
        Task { await store.applyReorder(accessToken: session.currentAccessToken, sectionOrder: order) }
    }

    // MARK: - Быстрое добавление

    /// В «Заказах» и «Архиве» быстрое добавление прячем: заведённая там задача не
    /// принадлежит ни одному заказу и тут же пропала бы с глаз.
    /// Ручной порядок есть везде, кроме «Заказов» — там сортировка по свежести.
    private var isReorderable: Bool {
        if case .smart(.orders) = selectedSection { return false }
        return true
    }

    private var canQuickAdd: Bool {
        switch selectedSection {
        case .smart(.orders), .smart(.archive): return false
        default: return true
        }
    }

    private var addButton: some View {
        Button {
            collapseCard()
            isQuickAddPresented = true
            isQuickAddFocused = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(AppTheme.primaryButtonText)
                .frame(width: 58, height: 58)
                .background(AppTheme.primaryButtonBackground, in: Circle())
                .shadow(color: Color.black.opacity(0.45), radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 22)
        .padding(.bottom, 28)
        .opacity(isQuickAddPresented ? 0 : 1)
    }

    private var quickAddOverlay: some View {
        VStack(spacing: 0) {
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture { closeQuickAdd() }

            HStack(spacing: 10) {
                Image(systemName: "circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.5))

                TextField(
                    "",
                    text: $quickAddTitle,
                    prompt: Text("Новая задача").foregroundStyle(Color.white.opacity(0.5))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .tint(.white)
                .focused($isQuickAddFocused)
                .submitLabel(.done)
                .onSubmit { submitQuickAdd() }

                Button {
                    closeQuickAdd()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color(red: 0.10, green: 0.10, blue: 0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            )
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
    }

    private func submitQuickAdd() {
        let title = quickAddTitle
        quickAddTitle = ""
        // Поле остаётся открытым: несколько задач подряд вводятся без лишних касаний.
        isQuickAddFocused = true
        Task { await store.createTask(accessToken: session.currentAccessToken, title: title, section: selectedSection) }
    }

    private func closeQuickAdd() {
        let leftover = quickAddTitle
        quickAddTitle = ""
        isQuickAddFocused = false
        isQuickAddPresented = false
        guard !leftover.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        Task { await store.createTask(accessToken: session.currentAccessToken, title: leftover, section: selectedSection) }
    }
}
