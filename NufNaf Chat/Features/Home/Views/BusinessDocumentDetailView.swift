import SwiftUI
import UIKit

struct InventoryDetailView: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject var store: HomeStore

    let inventoryID: Int
    let onClose: () -> Void

    init(store: HomeStore, inventoryID: Int, onClose: @escaping () -> Void) {
        _store = ObservedObject(wrappedValue: store)
        self.inventoryID = inventoryID
        self.onClose = onClose
        // Как у заказа: берём документ из ленты, чтобы он был на экране уже во время
        // анимации открытия; loadInventory() затем тихо его обновит.
        _inventory = State(initialValue: store.cachedInventory(inventoryID: inventoryID))
    }

    @State private var inventory: HomeInventory?
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var isEditSheetPresented = false
    @State private var history = DocumentHistoryState()
    @State private var isDeleteConfirmPresented = false
    @State private var isDeleting = false

    var body: some View {
        BusinessDocumentDetailContainer(
            title: "Инвентаризация #\(inventoryID)",
            isLoading: isLoading,
            isSaving: isSaving,
            errorMessage: errorMessage,
            onClose: onClose,
            headerActionSystemImage: inventory == nil ? nil : "pencil",
            onHeaderAction: inventory == nil ? nil : { isEditSheetPresented = true },
            onHeaderActionLongPress: inventory == nil ? nil : { isDeleteConfirmPresented = true },
            headerSecondaryActionSystemImage: inventory == nil ? nil : "clock.arrow.circlepath",
            onHeaderSecondaryAction: inventory == nil ? nil : { openHistory() },
            ignoresKeyboardScroll: isEditSheetPresented || history.isPresented,
            headerContent: {
                if let inventory {
                    BusinessDocumentStatusButtons(
                        statuses: store.referenceData.statuses.filter { $0.statusType == "inventory" },
                        selectedStatusID: inventory.inventoryStatusID,
                        isSaving: isSaving,
                        onSelect: updateStatus
                    )
                }
            },
            content: {
                if let inventory {
                    VStack(spacing: 16) {
                        BusinessDocumentInfoSection(
                            title: "Параметры",
                            rows: inventoryInfoRows(for: inventory)
                        )
                        BusinessDocumentItemsSection(
                            title: "Позиции",
                            items: inventory.items.map {
                                BusinessDocumentItemViewModel(
                                    id: $0.id,
                                    name: $0.inventoryItemName,
                                    article: $0.inventoryItemArticle,
                                    quantity: $0.inventoryItemQuantity,
                                    cost: $0.inventoryItemCost,
                                    currencyTitle: currencyTitle(for: $0.inventoryItemCurrencyID)
                                )
                            }
                        )
                    }
                }
            }
        )
        .overlay {
            if let inventory, isEditSheetPresented {
                DocumentEditOverlay(onDismiss: { isEditSheetPresented = false }) {
                    ComposerSheetView(
                        kind: .inventory,
                        editingInventory: inventory,
                        store: store,
                        onClose: { isEditSheetPresented = false },
                        onInventoryUpdated: { self.inventory = $0 }
                    )
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: isEditSheetPresented)
        .overlay {
            if history.isPresented {
                DocumentHistoryOverlay(
                    title: "История инвентаризации",
                    entries: history.entries,
                    isLoading: history.isLoading,
                    errorMessage: history.errorMessage,
                    onClose: { history.isPresented = false }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: history.isPresented)
        .overlay {
            if isDeleteConfirmPresented {
                DocumentDeleteConfirmOverlay(
                    title: "Удалить инвентаризацию",
                    message: "Точно удалить инвентаризацию №\(inventoryID) вместе со всеми позициями и карточкой в чате? Действие необратимо.",
                    isDeleting: isDeleting,
                    onConfirm: deleteInventory,
                    onCancel: { isDeleteConfirmPresented = false }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: isDeleteConfirmPresented)
        .task(id: inventoryID) {
            await loadInventory()
        }
    }

    private func deleteInventory() {
        guard !isDeleting else { return }
        isDeleting = true
        Task {
            defer { isDeleting = false }
            do {
                try await store.deleteInventory(accessToken: session.currentAccessToken, inventoryID: inventoryID)
                isDeleteConfirmPresented = false
                onClose()
            } catch {
                isDeleteConfirmPresented = false
                errorMessage = resolveActionError(error)
            }
        }
    }

    private func loadInventory() async {
        // Документ уже на экране из кэша — обновляем тихо, без мигания спиннером.
        let showSpinner = inventory == nil
        if showSpinner { isLoading = true }
        errorMessage = nil
        defer { if showSpinner { isLoading = false } }

        do {
            inventory = try await store.fetchInventory(accessToken: session.currentAccessToken, inventoryID: inventoryID)
        } catch {
            errorMessage = quietViewError(error)
        }
    }

    private func openHistory() {
        history.open()
        Task {
            do {
                history.entries = try await store.fetchInventoryHistory(accessToken: session.currentAccessToken, inventoryID: inventoryID)
            } catch {
                history.errorMessage = quietViewError(error)
            }
            history.isLoading = false
        }
    }

    private func updateStatus(_ statusID: Int) {
        guard inventory?.inventoryStatusID != statusID else { return }

        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }

            do {
                inventory = try await store.updateInventoryStatus(accessToken: session.currentAccessToken, inventoryID: inventoryID, statusID: statusID)
            } catch {
                errorMessage = resolveActionError(error)
            }
        }
    }

    private func inventoryInfoRows(for inventory: HomeInventory) -> [BusinessDocumentInfoRowModel] {
        var rows = [
            BusinessDocumentInfoRowModel(title: "Точка", value: inventory.inventoryEstablishmentName ?? "Точка"),
            BusinessDocumentInfoRowModel(title: "Создана", value: formattedDate(inventory.inventoryCreatedAt))
        ]

        if let supplier = inventory.inventorySupplier, !supplier.isEmpty {
            rows.insert(BusinessDocumentInfoRowModel(title: "Поставщик", value: supplier), at: 1)
        }
        if let owner = inventory.inventoryOwnerDisplayName {
            rows.append(BusinessDocumentInfoRowModel(title: "Кем создана", value: owner))
        }

        return rows
    }

    private func currencyTitle(for currencyID: Int?) -> String {
        guard let currency = store.referenceData.currencies.first(where: { $0.id == currencyID }) else {
            return "USD"
        }
        if let sign = currency.currencySign, !sign.isEmpty {
            return sign
        }
        return currency.currencyName
    }

    private func formattedDate(_ rawValue: String?) -> String {
        guard let date = HomeMessageDateParser.parse(rawValue) else {
            return rawValue ?? "-"
        }
        return BusinessDocumentFormatters.dateTime.string(from: date)
    }
}

struct ProductRegistrationDetailView: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject var store: HomeStore

    let productRegistrationID: Int
    let onClose: () -> Void

    init(store: HomeStore, productRegistrationID: Int, onClose: @escaping () -> Void) {
        _store = ObservedObject(wrappedValue: store)
        self.productRegistrationID = productRegistrationID
        self.onClose = onClose
        // Как у заказа: сразу с содержимым из ленты, затем тихое обновление.
        _registration = State(initialValue: store.cachedProductRegistration(productRegistrationID: productRegistrationID))
    }

    @State private var registration: HomeProductRegistration?
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var isEditSheetPresented = false
    @State private var history = DocumentHistoryState()
    @State private var isDeleteConfirmPresented = false
    @State private var isDeleting = false

    var body: some View {
        BusinessDocumentDetailContainer(
            title: "Приемка #\(productRegistrationID)",
            isLoading: isLoading,
            isSaving: isSaving,
            errorMessage: errorMessage,
            onClose: onClose,
            headerActionSystemImage: registration == nil ? nil : "pencil",
            onHeaderAction: registration == nil ? nil : { isEditSheetPresented = true },
            onHeaderActionLongPress: registration == nil ? nil : { isDeleteConfirmPresented = true },
            headerSecondaryActionSystemImage: registration == nil ? nil : "clock.arrow.circlepath",
            onHeaderSecondaryAction: registration == nil ? nil : { openHistory() },
            ignoresKeyboardScroll: isEditSheetPresented || history.isPresented,
            headerContent: {
                if let registration {
                    BusinessDocumentStatusButtons(
                        statuses: store.referenceData.statuses.filter { $0.statusType == "product_registration" },
                        selectedStatusID: registration.productRegistrationStatusID,
                        isSaving: isSaving,
                        onSelect: updateStatus
                    )
                }
            },
            content: {
                if let registration {
                    VStack(spacing: 16) {
                        BusinessDocumentInfoSection(
                            title: "Параметры",
                            rows: registrationInfoRows(for: registration)
                        )
                        BusinessDocumentItemsSection(
                            title: "Позиции",
                            showsSignedPrice: true,
                            shippingTotal: registration.productRegistrationShippingCost.flatMap(parseOrderItemPrice).map {
                                (amount: $0, currency: currencyTitle(for: registration.productRegistrationShippingCurrencyID))
                            },
                            items: registration.items.map {
                                BusinessDocumentItemViewModel(
                                    id: $0.id,
                                    name: $0.productRegistrationItemName,
                                    article: $0.productRegistrationItemArticle,
                                    quantity: $0.productRegistrationItemQuantity,
                                    cost: $0.productRegistrationItemCost,
                                    currencyTitle: currencyTitle(for: $0.productRegistrationItemCurrencyID),
                                    shipping: registration.productRegistrationShippingCost == nil && $0.productRegistrationItemWeight == nil ? nil : BusinessDocumentItemShipping(
                                        weight: $0.productRegistrationItemWeight,
                                        perUnit: $0.productRegistrationItemShippingPerUnit,
                                        costPerUnit: $0.productRegistrationItemCostPerUnit,
                                        lineTotal: $0.productRegistrationItemLineTotal,
                                        shippingCurrencyTitle: currencyTitle(for: registration.productRegistrationShippingCurrencyID)
                                    )
                                )
                            }
                        )
                    }
                }
            }
        )
        .overlay {
            if let registration, isEditSheetPresented {
                DocumentEditOverlay(onDismiss: { isEditSheetPresented = false }) {
                    ComposerSheetView(
                        kind: .productRegistration,
                        editingProductRegistration: registration,
                        store: store,
                        onClose: { isEditSheetPresented = false },
                        onProductRegistrationUpdated: { self.registration = $0 }
                    )
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: isEditSheetPresented)
        .overlay {
            if history.isPresented {
                DocumentHistoryOverlay(
                    title: "История приемки",
                    entries: history.entries,
                    isLoading: history.isLoading,
                    errorMessage: history.errorMessage,
                    onClose: { history.isPresented = false }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: history.isPresented)
        .overlay {
            if isDeleteConfirmPresented {
                DocumentDeleteConfirmOverlay(
                    title: "Удалить приемку",
                    message: "Точно удалить приемку №\(productRegistrationID) вместе со всеми позициями и карточкой в чате? Действие необратимо.",
                    isDeleting: isDeleting,
                    onConfirm: deleteRegistration,
                    onCancel: { isDeleteConfirmPresented = false }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: isDeleteConfirmPresented)
        .task(id: productRegistrationID) {
            await loadRegistration()
        }
    }

    private func deleteRegistration() {
        guard !isDeleting else { return }
        isDeleting = true
        Task {
            defer { isDeleting = false }
            do {
                try await store.deleteProductRegistration(accessToken: session.currentAccessToken, productRegistrationID: productRegistrationID)
                isDeleteConfirmPresented = false
                onClose()
            } catch {
                isDeleteConfirmPresented = false
                errorMessage = resolveActionError(error)
            }
        }
    }

    private func registrationInfoRows(for registration: HomeProductRegistration) -> [BusinessDocumentInfoRowModel] {
        var rows = [
            BusinessDocumentInfoRowModel(title: "Точка", value: registration.productRegistrationEstablishmentName ?? "Точка"),
            BusinessDocumentInfoRowModel(title: "Поставщик", value: registration.productRegistrationSupplier ?? "-"),
            BusinessDocumentInfoRowModel(title: "Создана", value: formattedDate(registration.productRegistrationCreatedAt))
        ]
        if let shipping = registration.productRegistrationShippingCost {
            rows.append(BusinessDocumentInfoRowModel(
                title: "Доставка",
                value: "\(AppAmount.grouped(shipping)) \(currencyTitle(for: registration.productRegistrationShippingCurrencyID))"
            ))
        }
        if let owner = registration.productRegistrationOwnerDisplayName {
            rows.append(BusinessDocumentInfoRowModel(title: "Кем создана", value: owner))
        }
        return rows
    }

    private func loadRegistration() async {
        // Документ уже на экране из кэша — обновляем тихо, без мигания спиннером.
        let showSpinner = registration == nil
        if showSpinner { isLoading = true }
        errorMessage = nil
        defer { if showSpinner { isLoading = false } }

        do {
            registration = try await store.fetchProductRegistration(accessToken: session.currentAccessToken, productRegistrationID: productRegistrationID)
        } catch {
            errorMessage = quietViewError(error)
        }
    }

    private func openHistory() {
        history.open()
        Task {
            do {
                history.entries = try await store.fetchProductRegistrationHistory(accessToken: session.currentAccessToken, productRegistrationID: productRegistrationID)
            } catch {
                history.errorMessage = quietViewError(error)
            }
            history.isLoading = false
        }
    }

    private func updateStatus(_ statusID: Int) {
        guard registration?.productRegistrationStatusID != statusID else { return }

        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }

            do {
                registration = try await store.updateProductRegistrationStatus(accessToken: session.currentAccessToken, productRegistrationID: productRegistrationID, statusID: statusID)
            } catch {
                errorMessage = resolveActionError(error)
            }
        }
    }

    private func currencyTitle(for currencyID: Int?) -> String {
        guard let currency = store.referenceData.currencies.first(where: { $0.id == currencyID }) else {
            return "USD"
        }
        if let sign = currency.currencySign, !sign.isEmpty {
            return sign
        }
        return currency.currencyName
    }

    private func formattedDate(_ rawValue: String?) -> String {
        guard let date = HomeMessageDateParser.parse(rawValue) else {
            return rawValue ?? "-"
        }
        return BusinessDocumentFormatters.dateTime.string(from: date)
    }
}
