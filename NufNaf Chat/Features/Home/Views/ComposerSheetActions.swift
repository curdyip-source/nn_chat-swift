// Действия окна создания: вставка списка, карточки позиций и отправка.

import CryptoKit
import SwiftUI
import UIKit

extension ComposerSheetView {
    func pastedListParseButton(isPrimary: Bool) -> some View {
        Button {
            Task {
                await applyPastedList()
            }
        } label: {
            HStack(spacing: 10) {
                if isApplyingPastedList {
                    ProgressView()
                        .tint(isPrimary ? .white : Color(uiColor: .label))
                }

                Text(pastedListDrafts.isEmpty ? "Разобрать список" : "Разобрать и дописать")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
            }
            .foregroundStyle(isPrimary ? Color.white : secondaryButtonText)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(isPrimary ? Color.black : secondaryButtonBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(StaticPressButtonStyle())
        .disabled(isPastedListParseDisabled)
        .opacity(isPastedListParseDisabled ? 0.45 : 1)
    }

    /// Мини-корзина: разобранное проверяем и правим здесь, в основную корзину
    /// позиции уезжают одной кнопкой.
    @ViewBuilder
    var pastedListBasketSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Разобрано: \(pastedListDrafts.count)")
                .font(.system(size: 15, weight: .bold, design: .rounded))

            Spacer(minLength: 12)

            Button(isPastedListEditorExpanded ? "Свернуть поле" : "Вставить ещё") {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isPastedListEditorExpanded.toggle()
                }
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
        }

        if !pastedListTotals.isEmpty {
            Text("Итого: \(pastedListTotals.joined(separator: " · "))")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
        }

        // Обычный VStack — по той же причине, что в корзине заказа.
        VStack(alignment: .leading, spacing: 8) {
            ForEach($pastedListDrafts) { $draft in
                let draftID = draft.id
                compactSelectedItemCard(
                    $draft,
                    isNewProduct: pastedListNewProductIDs.contains(draftID)
                ) {
                    pastedListDrafts.removeAll { $0.id == draftID }
                    pastedListNewProductIDs.remove(draftID)
                }
            }
        }

        Button("Очистить список") {
            focusedField = nil
            pastedListDrafts = []
            pastedListNewProductIDs = []
            pastedListUnmatched = []
            isPastedListEditorExpanded = true
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .foregroundStyle(.red)
    }

    /// Суммы мини-корзины по валютам («1 234.00 $ · 5 600.00 ₽»).
    var pastedListTotals: [String] {
        Dictionary(grouping: pastedListDrafts, by: { $0.currencyID })
            .map { currencyID, drafts in
                let sum = drafts.reduce(Decimal(0)) { partial, draft in
                    let normalized = draft.price.replacingOccurrences(of: ",", with: ".")
                    return partial + (Decimal(string: normalized) ?? 0) * Decimal(draft.quantity)
                }
                let currency = availableCurrencies.first { $0.id == currencyID }
                let suffix = currency?.currencySign ?? currency?.currencyName ?? ""
                return "\(AppAmount.grouped(sum))\(suffix.isEmpty ? "" : " \(suffix)")"
            }
            .sorted()
    }

    /// Ненайденные позиции уедут в корзину новыми товарами — предупреждаем и даём
    /// список, чтобы лишнее можно было убрать до добавления.
    var pastedListUnmatchedNote: some View {
        let shown = pastedListUnmatched.prefix(6)
        let rest = pastedListUnmatched.count - shown.count

        return VStack(alignment: .leading, spacing: 4) {
            Text("Не нашли в номенклатуре — уйдут новыми товарами:")
                .font(.system(size: 12, weight: .semibold, design: .rounded))

            ForEach(Array(shown), id: \.self) { name in
                Text("• \(name)")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if rest > 0 {
                Text("и ещё \(rest)")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    var isPastedListParseDisabled: Bool {
        isApplyingPastedList || pastedListText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var overlayGrabber: some View {
        Capsule()
            .fill(Color.black.opacity(0.14))
            .frame(width: 42, height: 5)
            .frame(maxWidth: .infinity)
    }

    enum ChoiceGroupLayout {
        case equalWidthRow
        case threeColumnGrid
    }

    var secondaryButtonBackground: Color {
        Color(uiColor: .secondarySystemFill)
    }

    var secondaryButtonText: Color {
        Color(uiColor: .label)
    }

    var selectedButtonBackground: Color {
        Color(red: 0.96, green: 0.44, blue: 0.27)
    }

    struct StaticPressButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .opacity(configuration.isPressed ? 0.82 : 1)
        }
    }

    func sectionToggleButton(_ section: ComposerSection) -> some View {
        let isSelected = selectedSection == section

        return Button {
            selectedSection = section
        } label: {
            Text(section.rawValue)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.82))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(StaticPressButtonStyle())
    }

    func presentSearchOverlay() {
        isSearchOverlayPresented = true
        if normalizedSearchQuery.count >= 2 {
            handleSearchQueryChange(searchQuery)
        }
    }

    func presentCounterpartyOverlay() {
        isCounterpartyOverlayPresented = true
        if normalizedCounterpartyQuery.count >= 2 {
            handleCounterpartyQueryChange(counterpartyName)
        }
    }

    func dismissProductOverlays(clearSearch: Bool) {
        isCreateProductOverlayPresented = false
        isPastedListOverlayPresented = false
        productSearchTask?.cancel()
        isSearchingProducts = false
        productFormErrorMessage = nil
        dismissKeyboard()

        if clearSearch {
            isSearchOverlayPresented = false
            searchQuery = ""
            searchResults = []
        }
    }

    func dismissCounterpartySearch(clearResults: Bool) {
        isCounterpartyOverlayPresented = false
        contactSearchTask?.cancel()
        isSearchingContacts = false
        if clearResults {
            counterpartyResults = []
        }
    }

    func openCreateProductOverlay() {
        isSearchOverlayPresented = false
        isCreateProductOverlayPresented = true
        productFormErrorMessage = nil

        if customArticle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !normalizedSearchQuery.contains(" ") {
            customArticle = normalizedSearchQuery
        }
        if customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            customName = normalizedSearchQuery
        }
    }

    func handleSearchQueryChange(_ query: String) {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard isSearchOverlayPresented || focusedField == .search else {
            return
        }

        guard normalizedQuery.count >= 2 else {
            productSearchTask?.cancel()
            searchResults = []
            isSearchingProducts = false
            hasCompletedProductSearch = false
            isSearchOverlayPresented = true
            return
        }

        isSearchingProducts = true
        let expectedQuery = query

        productSearchTask?.cancel()
        productSearchTask = Task {
            // Запрос уходит на паузе в наборе, а не на каждый символ.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, searchQuery == expectedQuery else { return }
            let results = await store.searchProducts(accessToken: session.currentAccessToken, query: expectedQuery)
            guard !Task.isCancelled, searchQuery == expectedQuery else { return }
            searchResults = results
            hasCompletedProductSearch = true
            isSearchingProducts = false
        }
    }

    func handleCounterpartyQueryChange(_ query: String) {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard (isCounterpartyOverlayPresented || focusedField == .counterparty),
              let currentContactType else {
            return
        }

        guard normalizedQuery.count >= 2 else {
            contactSearchTask?.cancel()
            counterpartyResults = []
            isSearchingContacts = false
            hasCompletedContactSearch = false
            isCounterpartyOverlayPresented = true
            return
        }

        isSearchingContacts = true
        let expectedQuery = query

        contactSearchTask?.cancel()
        contactSearchTask = Task {
            // Запрос уходит на паузе в наборе, а не на каждый символ.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, counterpartyName == expectedQuery else { return }
            let results = await store.searchContacts(accessToken: session.currentAccessToken, contactType: currentContactType, query: expectedQuery)
            guard !Task.isCancelled, counterpartyName == expectedQuery else { return }
            counterpartyResults = results
            hasCompletedContactSearch = true
            isSearchingContacts = false
        }
    }

    func clearSearchQuery() {
        productSearchTask?.cancel()
        searchQuery = ""
        searchResults = []
        isSearchingProducts = false
        hasCompletedProductSearch = false
        // Крестик только стирает: открытая клавиатура остаётся, закрытая не открывается.
        isSearchOverlayPresented = focusedField == .search
    }

    func clearCounterpartyQuery() {
        contactSearchTask?.cancel()
        // Крестик — явный сброс клиента: снимаем и привязку к покупателю.
        selectedContactID = nil
        counterpartyName = ""
        counterpartyResults = []
        isSearchingContacts = false
        hasCompletedContactSearch = false
        // Крестик только стирает: открытая клавиатура остаётся, закрытая не открывается.
        isCounterpartyOverlayPresented = focusedField == .counterparty
    }

    func applyContactSelection(_ contact: HomeContact) {
        if contact.contactType == "buyer" {
            selectedContactID = contact.id
        }
        counterpartyName = contact.contactName

        if contact.contactType == "buyer" {
            info = contact.contactInfo ?? ""
            if let contactEstablishmentID = contact.contactEstablishmentID {
                selectedEstablishmentID = contactEstablishmentID
            }
            if let contactOrderMethodID = contact.contactOrderMethodID {
                selectedOrderMethodID = contactOrderMethodID
            }
            selectedOrderSubMethod = contact.contactOrderSubMethod
            selectedOrderContactMethod = contact.contactContactMethod
            selectedSalesChannel = contact.contactSalesChannel
        }

        counterpartyResults = []
        isCounterpartyOverlayPresented = false
        focusedField = nil
    }

    func appendProductToBasket(_ product: HomeProduct) {
        appendProductToBasket(product, price: "")
    }

    func appendProductToBasket(_ product: HomeProduct, price: String) {
        var draft = HomeComposerItemDraft(
            productID: product.id,
            article: product.productArticle,
            name: product.productName,
            quantity: 1,
            price: price,
            currencyID: defaultCurrencyID
        )
        // Вес из справочника — подставляем, его можно поправить в карточке позиции.
        draft.weight = HomeComposerItemDraft.plainDecimal(product.productWeight)
        selectedItems.append(draft)
    }

    func openPastedListOverlay() {
        dismissKeyboard()
        isSearchOverlayPresented = false
        isCreateProductOverlayPresented = false
        isPastedListOverlayPresented = true
        pastedListErrorMessage = nil
        if pastedListCurrencyID == nil {
            pastedListCurrencyID = defaultCurrencyID
        }
    }

    /// Разбираем вставленный список и сопоставляем строки с номенклатурой. Позиции
    /// складываем в мини-корзину окна — в основную корзину они уедут отдельной
    /// кнопкой, когда список проверят.
    func applyPastedList() async {
        pastedListErrorMessage = nil

        let parsedItems = ComposerPastedItemsParser.parse(pastedListText)
        guard !parsedItems.isEmpty else {
            pastedListErrorMessage = "В списке не нашлось ни одной позиции. Строка должна быть вида «1. Gucci: Flora 100ml 1 x 5619₽ = 5619₽» или «2 шт ⇥ Creed Aventus EDP 100 ml ⇥ 287»."
            return
        }

        isApplyingPastedList = true
        defer { isApplyingPastedList = false }

        do {
            let matches = try await store.matchProductsByName(
                accessToken: session.currentAccessToken,
                names: parsedItems.map(\.name)
            )
            let productByName = Dictionary(
                matches.compactMap { match in match.matched.map { (match.query, $0) } },
                uniquingKeysWith: { first, _ in first }
            )

            var drafts: [HomeComposerItemDraft] = []
            var newProductIDs: Set<UUID> = []
            var unmatched: [String] = []

            for item in parsedItems {
                let product = productByName[item.name]
                var draft = HomeComposerItemDraft(
                    productID: product?.id,
                    article: product?.productArticle ?? Self.pastedItemArticle(for: item.name),
                    name: product?.productName ?? item.name,
                    quantity: item.quantity,
                    price: item.price ?? "",
                    // Знак валюты в строке важнее выбора в окне: он относится
                    // к конкретной позиции, а выбор — ко всему списку.
                    currencyID: currencyID(forCode: item.currencyCode) ?? pastedListCurrencyID ?? defaultCurrencyID
                )
                draft.weight = HomeComposerItemDraft.plainDecimal(product?.productWeight)
                if product == nil {
                    unmatched.append(item.name)
                    newProductIDs.insert(draft.id)
                }
                drafts.append(draft)
            }

            pastedListDrafts.append(contentsOf: drafts)
            pastedListNewProductIDs.formUnion(newProductIDs)
            pastedListUnmatched.append(contentsOf: unmatched)
            pastedListText = ""
            isPastedListEditorExpanded = false
            dismissKeyboard()
        } catch {
            pastedListErrorMessage = resolveActionError(error)
        }
    }

    /// Проверенная мини-корзина уезжает в корзину заказа.
    func commitPastedList() {
        dismissKeyboard()
        selectedItems.append(contentsOf: pastedListDrafts)
        pastedListDrafts = []
        pastedListNewProductIDs = []
        pastedListUnmatched = []
        pastedListText = ""
        pastedListErrorMessage = nil
        isPastedListEditorExpanded = true
        isPastedListOverlayPresented = false
    }

    /// Артикул позиции, которой нет в каталоге. Хеш от наименования — тот же
    /// алгоритм, что у приёма заказов с сайта (`SITE-XXXXXXXX`): повторная вставка
    /// того же товара подцепится к уже созданной карточке, а не размножит дубли.
    static func pastedItemArticle(for name: String) -> String {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let digest = Insecure.MD5.hash(data: Data(normalized.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined().prefix(8)
        return "SITE-\(hex.uppercased())"
    }

    func currencyID(forCode code: String?) -> Int? {
        guard let code else { return nil }
        return availableCurrencies.first { $0.currencyName.caseInsensitiveCompare(code) == .orderedSame }?.id
    }

    func clearCustomProductForm() {
        customArticle = ""
        customName = ""
        customPrice = "0.00"
        productFormErrorMessage = nil
    }

    func createCustomProduct() async {
        let article = customArticle.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        let price = customPrice.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !article.isEmpty, !name.isEmpty, !price.isEmpty else {
            productFormErrorMessage = "Заполните артикул, название и цену"
            return
        }

        isCreatingProduct = true
        defer { isCreatingProduct = false }

        do {
            let createdProduct = try await store.createProduct(accessToken: session.currentAccessToken, article: article, name: name, costUSD: price)
            appendProductToBasket(createdProduct, price: price)
            clearCustomProductForm()
            dismissProductOverlays(clearSearch: true)
        } catch {
            productFormErrorMessage = resolveActionError(error)
        }
    }

    /// Стоимость доставки приёмки с валютой. Необязательна; заполнена — вес нужен у всех позиций.
    var shippingField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Стоимость доставки")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField("100", text: $shippingCost)
                    .focused($focusedField, equals: .shippingCost)
                    .environment(\.colorScheme, .light)
                    .keyboardType(.numbersAndPunctuation)
                    .submitLabel(.done)
                    .onChange(of: shippingCost) { _, newValue in
                        let filtered = newValue.filter { $0.isNumber || $0 == "." || $0 == "," }
                        if filtered != newValue {
                            shippingCost = filtered
                        }
                    }
                    .textFieldStyle(.plain)
                    .foregroundStyle(.primary)
                    .padding(14)
                    .background(inputFieldBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(inputFieldBorder, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                if !availableCurrencies.isEmpty {
                    Menu {
                        ForEach(availableCurrencies) { currency in
                            Button {
                                shippingCurrencyID = currency.id
                            } label: {
                                Text(currencyMenuTitle(for: currency))
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(currencyButtonTitle(for: shippingCurrencyID ?? defaultCurrencyID))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(.primary)
                        .frame(width: 78, height: 48)
                        .background(inputFieldBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(inputFieldBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
    }

    /// Доставка из поля в формате API; пусто или ноль — nil (доставки нет).
    var normalizedShippingCost: String? {
        let trimmed = shippingCost.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let value = normalizedPrice(trimmed)
        guard let decimal = Decimal(string: value), decimal > 0 else { return nil }
        var rounded = Decimal()
        var source = decimal
        NSDecimalRound(&rounded, &source, 2, .plain)
        return NSDecimalNumber(decimal: rounded).stringValue
    }

    /// Доставка указана, а вес не у всех — распределить нельзя: подсвечиваем сразу,
    /// иначе позиции без веса молча остались бы без доставки в себестоимости.
    func validateWeightsBeforeSubmit() -> Bool {
        guard kind == .productRegistration, normalizedShippingCost != nil else { return true }
        guard let item = selectedItems.first(where: { HomeComposerItemDraft.apiWeight($0.weight) == nil }) else {
            return true
        }
        submitErrorMessage = "Укажите вес у всех позиций — по нему распределяется доставка"
        selectedSection = .products
        focusedField = .itemWeight(item.id)
        return false
    }
}
