// Поля, карточки позиций и отправка окна создания.

import CryptoKit
import SwiftUI
import UIKit

extension ComposerSheetView {
    func composerField(title: String, text: Binding<String>, placeholder: String, keyboard: UIKeyboardType = .default, focus: FocusField? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)

            Group {
                if let focus {
                    TextField(placeholder, text: text)
                        .focused($focusedField, equals: focus)
                } else {
                    TextField(placeholder, text: text)
                }
            }
            // Светлая схема прямо на поле: окружение с уровня оверлея не всегда доходит
            // через кастомный пейджер. На цвет клавиатуры это надёжно не влияет.
            .environment(\.colorScheme, .light)
            .keyboardType(keyboard)
            .textFieldStyle(.plain)
            .foregroundStyle(.primary)
            .padding(14)
            .background(inputFieldBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(inputFieldBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    func compactSelectedItemCard(
        _ item: Binding<HomeComposerItemDraft>,
        isNewProduct: Bool = false,
        onRemove: @escaping () -> Void
    ) -> some View {
        let itemValue = item.wrappedValue

        return AnyView(VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    // Как в СРМ: тап — статус этой позиции, удержание — статус всех.
                    // «Перемещение» и «Заказ поставщику» только по одной: им нужно своё окно.
                    if editingOrder != nil {
                        HStack(alignment: .top, spacing: 8) {
                            let status = composerItemStatusPresentation(for: itemValue)
                            CRMOrderItemStatusControl(
                                title: status.title,
                                color: status.color,
                                statuses: orderProductStatuses,
                                bulkStatuses: CRMOrderItemStatusControl.bulkOptions(from: orderProductStatuses),
                                selectedStatusID: itemValue.statusID,
                                isDisabled: orderProductStatuses.isEmpty,
                                onSelect: { statusID in
                                    selectComposerItemStatus(itemID: itemValue.id, statusID: statusID)
                                },
                                onRequestBulkStatus: { statusID in
                                    dismissKeyboard()
                                    pendingBulkItemStatusID = statusID
                                }
                            )

                            Text(itemValue.name)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        Text(itemValue.name)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if isNewProduct {
                        Text("новый товар")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.orange)
                    }
                }

                Button(role: .destructive) {
                    focusedField = nil
                    onRemove()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.red)
                        .frame(width: 30, height: 30)
                        .background(Color.red.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                CompactQuantityControl(
                    quantity: item.quantity,
                    background: inputFieldBackground,
                    border: inputFieldBorder,
                    focus: $focusedField,
                    itemID: itemValue.id
                )

                TextField("Цена", text: item.price)
                    .focused($focusedField, equals: .itemPrice(itemValue.id))
                    .environment(\.colorScheme, .light)
                    // Раскладка с Enter (у цифровых блоков его нет): Enter фиксирует значение
                    // и убирает клавиатуру. Та же раскладка у количества.
                    .keyboardType(.numbersAndPunctuation)
                    .submitLabel(.done)
                    // В раскладке есть и буквы — в цену пропускаем только цифры и разделители.
                    .onChange(of: item.wrappedValue.price) { _, newValue in
                        let filtered = newValue.filter { $0.isNumber || $0 == "." || $0 == "," }
                        if filtered != newValue {
                            item.wrappedValue.price = filtered
                        }
                    }
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .padding(.horizontal, 10)
                    .background(inputFieldBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(inputFieldBorder, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if !availableCurrencies.isEmpty {
                    Menu {
                        ForEach(availableCurrencies) { currency in
                            Button {
                                item.wrappedValue.currencyID = currency.id
                            } label: {
                                Text(currencyMenuTitle(for: currency))
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(currencyButtonTitle(for: itemValue.currencyID))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(.primary)
                        .frame(width: 78, height: 36)
                        .background(inputFieldBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(inputFieldBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }

            // Вес штуки — только в приёмке: по нему делится доставка.
            if kind == .productRegistration {
                HStack(spacing: 8) {
                    Text("Вес 1 шт, кг")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)

                    TextField("0.5", text: item.weight)
                        .focused($focusedField, equals: .itemWeight(itemValue.id))
                        .environment(\.colorScheme, .light)
                        .keyboardType(.numbersAndPunctuation)
                        .submitLabel(.done)
                        .onChange(of: item.wrappedValue.weight) { _, newValue in
                            let filtered = newValue.filter { $0.isNumber || $0 == "." || $0 == "," }
                            if filtered != newValue {
                                item.wrappedValue.weight = filtered
                            }
                        }
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .padding(.horizontal, 10)
                        .background(inputFieldBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(inputFieldBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)))
    }


    var orderProductStatuses: [HomeStatus] {
        store.referenceData.statuses.filter { $0.statusType == "order_products" }
    }

    func composerItemStatusPresentation(for item: HomeComposerItemDraft) -> (title: String, color: Color) {
        if let status = orderProductStatuses.first(where: { $0.id == item.statusID }) {
            return (status.statusStatus, BusinessDocumentColors.statusColor(status.statusColor))
        }
        return ("Статус", Color(uiColor: .secondaryLabel))
    }

    func currencyButtonTitle(for currencyID: Int?) -> String {
        guard let currency = availableCurrencies.first(where: { $0.id == currencyID }) else {
            return "Валюта"
        }
        if let currencySign = currency.currencySign, !currencySign.isEmpty {
            return currencySign
        }
        return currency.currencyName
    }

    func currencyMenuTitle(for currency: HomeCurrency) -> String {
        if let currencySign = currency.currencySign, !currencySign.isEmpty {
            return "\(currency.currencyName) (\(currencySign))"
        }
        return currency.currencyName
    }

    func applyDefaultCurrencyToItems() {
        guard let defaultCurrencyID else { return }
        selectedItems = selectedItems.map { item in
            guard item.currencyID == nil else { return item }
            var updatedItem = item
            updatedItem.currencyID = defaultCurrencyID
            return updatedItem
        }
    }

    func dismissKeyboard() {
        focusedField = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    var inputFieldBackground: Color {
        Color(uiColor: .secondarySystemBackground)
    }

    var inputFieldBorder: Color {
        Color(uiColor: .separator).opacity(0.35)
    }

    var composerDivider: some View {
        Rectangle()
            .fill(Color.black.opacity(0.08))
            .frame(height: 1)
            .padding(.vertical, 2)
    }

    func composerSubMethodGroup(title: String?, options: [String], selectedValue: String?, onSelect: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                ForEach(options, id: \.self) { option in
                    let isSelected = selectedValue == option

                    Button {
                        dismissKeyboard()
                        onSelect(option)
                    } label: {
                        Text(option)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(isSelected ? Color.white : secondaryButtonText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(isSelected ? selectedButtonBackground : secondaryButtonBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(StaticPressButtonStyle())
                }
            }
        }
    }

    func composerChoiceGroup<Item: Identifiable>(items: [Item], selectedID: Int?, title: String?, layout: ChoiceGroupLayout, value: @escaping (Item) -> String, onSelect: @escaping (Item) -> Void) -> some View where Item.ID == Int {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            switch layout {
            case .equalWidthRow:
                HStack(spacing: 8) {
                    ForEach(items) { item in
                        let isSelected = item.id == selectedID

                        Button {
                            dismissKeyboard()
                            onSelect(item)
                        } label: {
                            Text(value(item))
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(isSelected ? Color.white : secondaryButtonText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(isSelected ? selectedButtonBackground : secondaryButtonBackground)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(StaticPressButtonStyle())
                    }
                }

            case .threeColumnGrid:
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(items) { item in
                        let isSelected = item.id == selectedID

                        Button {
                            dismissKeyboard()
                            onSelect(item)
                        } label: {
                            Text(value(item))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(isSelected ? Color.white : secondaryButtonText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(isSelected ? selectedButtonBackground : secondaryButtonBackground)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(StaticPressButtonStyle())
                    }
                }
            }
        }
    }

    func submit() async {
        guard let selectedEstablishmentID else { return }

        guard validatePricesBeforeSubmit() else { return }
        submitErrorMessage = nil
        guard validateWeightsBeforeSubmit() else { return }

        isSubmitting = true
        defer { isSubmitting = false }

        if let editingOrder {
            do {
                let updatedOrder = try await store.updateOrder(
                    accessToken: session.currentAccessToken,
                    orderID: editingOrder.id,
                    request: HomeOrderUpdateRequest(
                        orderEstablishmentID: selectedEstablishmentID,
                        orderMethodID: selectedOrderMethodID ?? editingOrder.orderMethodID,
                        orderSubMethod: selectedOrderSubMethod,
                        orderContactMethod: selectedOrderContactMethod,
                        orderSalesChannel: selectedSalesChannel,
                        orderCustomer: normalized(counterpartyName) ?? "",
                        orderInfo: normalized(info) ?? "",
                        orderStatusID: editingOrder.orderStatusID,
                        items: selectedItems.map {
                            let existingItem = resolveEditingOrderItem(for: $0)
                            let checkpoints = checkpointsForSubmit(item: $0, existing: existingItem)
                            return HomeOrderItemCreateRequest(
                                productID: $0.productID,
                                productArticle: $0.productID == nil ? normalized($0.article) : nil,
                                productName: $0.productID == nil ? (normalized($0.name) ?? "Позиция") : nil,
                                orderItemQuantity: max($0.quantity, 1),
                                orderItemPrice: normalizedPrice($0.price),
                                orderItemStatusID: $0.statusID,
                                orderItemSupplier: $0.supplier,
                                orderItemNote: existingItem?.orderItemNote,
                                orderItemSourceEstablishmentID: $0.sourceEstablishmentID,
                                orderItemDestinationEstablishmentID: $0.destinationEstablishmentID,
                                orderItemCurrencyID: $0.currencyID,
                                orderItemCheckpointStarted: checkpoints.started,
                                orderItemCheckpointCompleted: checkpoints.completed
                            )
                        },
                        orderContact: kind == .order ? .set(selectedContactID) : .keep
                    )
                )
                dismissProductOverlays(clearSearch: true)
                onOrderUpdated?(updatedOrder)
                onClose()
            } catch {
                submitErrorMessage = orderChangeError(error)
            }
            return
        }

        if let editingInventory {
            do {
                let updated = try await store.updateInventory(
                    accessToken: session.currentAccessToken,
                    inventoryID: editingInventory.id,
                    request: HomeInventoryUpdateRequest(
                        inventoryEstablishmentID: selectedEstablishmentID,
                        // Поля поставщика в форме инвентаризации нет — сохраняем как был.
                        inventorySupplier: normalized(editingInventory.inventorySupplier ?? ""),
                        inventoryStatusID: editingInventory.inventoryStatusID,
                        items: selectedItems.map {
                            HomeInventoryItemCreateRequest(
                                productID: $0.productID,
                                productArticle: $0.productID == nil ? normalized($0.article) : nil,
                                productName: $0.productID == nil ? (normalized($0.name) ?? "Позиция") : nil,
                                inventoryItemQuantity: max($0.quantity, 1),
                                inventoryItemCost: normalizedPrice($0.price),
                                inventoryItemCurrencyID: $0.currencyID
                            )
                        }
                    )
                )
                dismissProductOverlays(clearSearch: true)
                onInventoryUpdated?(updated)
                onClose()
            } catch {
                submitErrorMessage = resolveActionError(error)
            }
            return
        }

        if let editingProductRegistration {
            do {
                let updated = try await store.updateProductRegistration(
                    accessToken: session.currentAccessToken,
                    productRegistrationID: editingProductRegistration.id,
                    request: HomeProductRegistrationUpdateRequest(
                        productRegistrationEstablishmentID: selectedEstablishmentID,
                        productRegistrationSupplier: normalized(counterpartyName) ?? "",
                        productRegistrationStatusID: editingProductRegistration.productRegistrationStatusID,
                        productRegistrationShippingCost: normalizedShippingCost,
                        productRegistrationShippingCurrencyID: normalizedShippingCost == nil ? nil : (shippingCurrencyID ?? defaultCurrencyID),
                        items: selectedItems.map {
                            HomeProductRegistrationItemCreateRequest(
                                productID: $0.productID,
                                productArticle: $0.productID == nil ? normalized($0.article) : nil,
                                productName: $0.productID == nil ? (normalized($0.name) ?? "Позиция") : nil,
                                productRegistrationItemQuantity: max($0.quantity, 1),
                                productRegistrationItemCost: normalizedPrice($0.price),
                                productRegistrationItemCurrencyID: $0.currencyID,
                                productRegistrationItemWeight: HomeComposerItemDraft.apiWeight($0.weight)
                            )
                        }
                    )
                )
                dismissProductOverlays(clearSearch: true)
                onProductRegistrationUpdated?(updated)
                onClose()
            } catch {
                submitErrorMessage = resolveActionError(error)
            }
            return
        }

        await store.submitComposer(
            kind: kind,
            accessToken: session.currentAccessToken,
            currentUser: userForSubmission,
            establishmentID: selectedEstablishmentID,
            orderMethodID: selectedOrderMethodID,
            orderSubMethod: selectedOrderSubMethod,
            orderContactMethod: selectedOrderContactMethod,
            orderSalesChannel: selectedSalesChannel,
            counterpartyName: counterpartyName.trimmingCharacters(in: .whitespacesAndNewlines),
            info: info.trimmingCharacters(in: .whitespacesAndNewlines),
            saveContact: shouldSaveContact,
            contactID: kind == .order ? selectedContactID : nil,
            orderStatusID: shouldMarkItemsInStock ? orderAssemblyStatusID : nil,
            defaultOrderItemStatusID: shouldMarkItemsInStock ? inStockOrderItemStatusID : nil,
            cdek: cdekRequestForComposer(),
            shippingCost: kind == .productRegistration ? normalizedShippingCost : nil,
            shippingCurrencyID: kind == .productRegistration && normalizedShippingCost != nil ? (shippingCurrencyID ?? defaultCurrencyID) : nil,
            items: selectedItems
        )
        dismissProductOverlays(clearSearch: true)
        onClose()
    }

    func normalized(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var priceValidationAlertBinding: Binding<Bool> {
        Binding(
            get: { priceValidationAlertItemID != nil },
            set: { isPresented in
                if !isPresented {
                    priceValidationAlertItemID = nil
                }
            }
        )
    }

    func validatePricesBeforeSubmit() -> Bool {
        guard let item = selectedItems.first(where: { $0.price.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return true
        }

        priceValidationAlertItemID = item.id
        selectedSection = .products
        focusPriceFieldForValidation()
        return false
    }

    func focusPriceFieldForValidation() {
        guard let priceValidationAlertItemID else { return }
        selectedSection = .products
        focusedField = .itemPrice(priceValidationAlertItemID)
    }

    func normalizedPrice(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "0.00" : trimmed.replacingOccurrences(of: ",", with: ".")
    }

    var userForSubmission: AuthUser {
        session.currentUser ?? AuthUser(
            userID: 0,
            userLogin: "",
            userAdmin: false,
            userActive: true,
            userFirstName: "",
            userSecondName: "",
            userProfilePhoto: nil,
            userAge: 0,
            userAddress: "",
            userVerifiedUserID: nil,
            userCreatedAt: nil,
            userEstablishmentRoles: nil,
            userSections: nil,
            userPushPreferences: nil,
            userScreenPreferences: nil
        )
    }

    /// Чек-лист позиции сбрасывается так же, как при смене статуса в карточке заказа:
    /// вход в «Заказ поставщику»/«Перемещение» или смена поставщика.
    func checkpointsForSubmit(item: HomeComposerItemDraft, existing: HomeOrderItem?) -> (started: Bool, completed: Bool) {
        let started = existing?.orderItemCheckpointStarted ?? false
        let completed = existing?.orderItemCheckpointCompleted ?? false
        guard let existing else { return (started, completed) }
        let statusChanged = existing.orderItemStatusID != item.statusID
        let supplierChanged = normalizedSupplier(existing.orderItemSupplier) != normalizedSupplier(item.supplier)
        let reset = supplierChanged || (statusChanged && resetsChecklist(item.statusID))
        return reset ? (false, false) : (started, completed)
    }

    func resetsChecklist(_ statusID: Int?) -> Bool {
        guard let status = orderProductStatuses.first(where: { $0.id == statusID }) else { return false }
        return status.statusStatus == "Заказ поставщику" || status.statusStatus == "Перемещение"
    }

    func normalizedSupplier(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    func selectComposerItemStatus(itemID: UUID, statusID: Int) {
        guard let index = selectedItems.firstIndex(where: { $0.id == itemID }) else { return }
        guard selectedItems[index].statusID != statusID else { return }
        guard let status = orderProductStatuses.first(where: { $0.id == statusID }) else { return }
        dismissKeyboard()

        if status.statusStatus == "Перемещение" {
            movementPrompt = ComposerItemStatusPrompt(itemID: itemID, statusID: statusID)
            return
        }
        if status.statusStatus == "Заказ поставщику" {
            beginSupplierPrompt(itemID: itemID, statusID: statusID, currentSupplier: selectedItems[index].supplier)
            return
        }
        selectedItems[index].statusID = statusID
    }

    /// Удержание на бабле: тот же статус всем позициям списка. «Заказ поставщику»
    /// и «Перемещение» в этот список не входят — их выбирают по одной.
    func applyComposerBulkStatus(_ statusID: Int) {
        for index in selectedItems.indices where selectedItems[index].statusID != statusID {
            selectedItems[index].statusID = statusID
        }
    }

    func beginSupplierPrompt(itemID: UUID, statusID: Int, currentSupplier: String?) {
        supplierPrompt = ComposerItemStatusPrompt(itemID: itemID, statusID: statusID)
        supplierQuery = currentSupplier ?? ""
        supplierResults = []
        isSearchingSuppliers = true
        searchComposerSuppliers(supplierQuery)
    }

    func searchComposerSuppliers(_ query: String) {
        guard supplierPrompt != nil else { return }
        isSearchingSuppliers = true
        let expectedQuery = query
        Task {
            let results = await store.searchContacts(accessToken: session.currentAccessToken, contactType: "supplier", query: expectedQuery)
            guard supplierPrompt != nil, supplierQuery == expectedQuery else { return }
            supplierResults = results
            isSearchingSuppliers = false
        }
    }

    func dismissSupplierPrompt() {
        supplierPrompt = nil
        supplierResults = []
        isSearchingSuppliers = false
    }

    func applyComposerSupplier(_ raw: String?) {
        guard let prompt = supplierPrompt, let index = selectedItems.firstIndex(where: { $0.id == prompt.itemID }) else {
            dismissSupplierPrompt()
            return
        }
        selectedItems[index].statusID = prompt.statusID
        if let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            selectedItems[index].supplier = trimmed
        }
        dismissSupplierPrompt()
    }

    func applyComposerMovement(sourceID: Int, destinationID: Int) {
        guard let prompt = movementPrompt, let index = selectedItems.firstIndex(where: { $0.id == prompt.itemID }) else {
            movementPrompt = nil
            return
        }
        selectedItems[index].statusID = prompt.statusID
        selectedItems[index].sourceEstablishmentID = sourceID
        selectedItems[index].destinationEstablishmentID = destinationID
        movementPrompt = nil
    }

    @ViewBuilder
    var composerItemStatusOverlay: some View {
        if let statusID = pendingBulkItemStatusID, let orderID = editingOrder?.id {
            let statusTitle = orderProductStatuses.first(where: { $0.id == statusID })?.statusStatus ?? "Статус"
            AppConfirmCard(
                title: "Изменить статус всех товаров?",
                message: "Текущее действие изменит статус всех товаров заказа №\(orderID) на «\(statusTitle)».",
                buttons: [
                    AppConfirmButton(label: "Изменить", style: .primary) {
                        pendingBulkItemStatusID = nil
                        applyComposerBulkStatus(statusID)
                    },
                    AppConfirmButton(label: "Отмена", style: .cancel) {
                        pendingBulkItemStatusID = nil
                    },
                ]
            )
            .transition(.opacity)
        } else if movementPrompt != nil || supplierPrompt != nil {
            ZStack {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        movementPrompt = nil
                        dismissSupplierPrompt()
                    }

                if let movementPrompt, let item = selectedItems.first(where: { $0.id == movementPrompt.itemID }) {
                    OrderItemMovementRouteSheet(
                        establishments: store.referenceData.establishments,
                        initialSourceEstablishmentID: item.sourceEstablishmentID,
                        initialDestinationEstablishmentID: item.destinationEstablishmentID,
                        onClose: { self.movementPrompt = nil },
                        onConfirm: { sourceID, destinationID in
                            applyComposerMovement(sourceID: sourceID, destinationID: destinationID)
                        }
                    )
                    .padding(.horizontal, 12)
                }

                if supplierPrompt != nil {
                    CRMSupplierSelectionSheet(
                        query: $supplierQuery,
                        results: supplierResults,
                        isSearching: isSearchingSuppliers,
                        onQueryChange: searchComposerSuppliers,
                        onClose: { dismissSupplierPrompt() },
                        onClear: {
                            supplierQuery = ""
                            searchComposerSuppliers("")
                        },
                        onSelectContact: { contact in
                            applyComposerSupplier(contact.contactName)
                        },
                        onCreateContact: {
                            applyComposerSupplier(supplierQuery)
                        },
                        onConfirm: {
                            applyComposerSupplier(supplierQuery)
                        },
                        onSkip: {
                            applyComposerSupplier(nil)
                        }
                    )
                    .padding(.horizontal, 12)
                }
            }
            .environment(\.colorScheme, .dark)
        }
    }

    func resolveEditingOrderItem(for item: HomeComposerItemDraft) -> HomeOrderItem? {
        guard let editingOrder, let sourceOrderItemID = item.sourceOrderItemID else {
            return nil
        }

        return editingOrder.items.first(where: { $0.id == sourceOrderItemID })
    }

    func syncSelectedOrderSubMethod() {
        let subMethods = availableOrderSubMethods
        guard !subMethods.isEmpty else {
            selectedOrderSubMethod = nil
            return
        }
        if let selectedOrderSubMethod, subMethods.contains(selectedOrderSubMethod) {
            return
        }
        selectedOrderSubMethod = nil
    }
}
