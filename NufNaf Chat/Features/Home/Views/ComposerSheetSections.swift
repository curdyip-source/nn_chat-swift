// Нижняя панель, поиск и списки окна создания.

import CryptoKit
import SwiftUI
import UIKit

extension ComposerSheetView {
    var composerFooter: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.black.opacity(0.06))
                .frame(height: 1)

            VStack(spacing: 0) {
                Button {
                    Task {
                        await submit()
                    }
                } label: {
                    HStack(spacing: 10) {
                        if isSubmitting {
                            ProgressView()
                                .tint(.white)
                        }

                        Text(actionButtonTitle)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(StaticPressButtonStyle())
                .disabled(isSubmitDisabled)
                .opacity(isSubmitDisabled ? 0.45 : 1)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 18)
            .background(Color(UIColor.systemBackground))
        }
    }

    var sheetHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(sheetTitle)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer(minLength: 12)

                Button("Закрыть", action: onClose)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.white)
                    .clipShape(Capsule())
            }

            composerSectionPicker
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Color(UIColor.systemBackground))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.black.opacity(0.06))
                .frame(height: 1)
        }
    }

    var selectedOrderMethod: HomeOrderMethod? {
        store.referenceData.orderMethods.first(where: { $0.id == selectedOrderMethodID })
    }

    var availableOrderSubMethods: [String] {
        selectedOrderMethod?.orderMethodSubMethods ?? []
    }

    var isSubmitDisabled: Bool {
        isSubmitting || selectedItems.isEmpty || selectedEstablishmentID == nil || !hasRequiredFields || (kind == .order && selectedOrderMethodID == nil)
    }

    var hasRequiredFields: Bool {
        switch kind {
        case .order:
            return !counterpartyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .inventory:
            return true
        case .productRegistration:
            return !counterpartyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var showsCounterpartyField: Bool {
        kind != .inventory
    }

    var counterpartyTitle: String {
        kind == .order ? "Клиент" : "Поставщик"
    }

    var counterpartyPlaceholder: String {
        kind == .order ? "Марина" : "ООО Восток"
    }

    var isEditing: Bool {
        editingOrder != nil || editingInventory != nil || editingProductRegistration != nil
    }

    var shouldShowSaveContactToggle: Bool {
        !isEditing
    }

    var shouldShowItemsInStockToggle: Bool {
        kind == .order && editingOrder == nil
    }

    var orderAssemblyStatusID: Int? {
        store.referenceData.statuses.first(where: {
            $0.statusType == "orders" && $0.statusStatus == "На сборку"
        })?.id
    }

    var inStockOrderItemStatusID: Int? {
        store.referenceData.statuses.first(where: {
            $0.statusType == "order_products" && $0.statusStatus == "В наличии"
        })?.id
    }

    var actionButtonTitle: String {
        if editingOrder != nil {
            return "Сохранить заказ"
        }
        if editingInventory != nil {
            return "Сохранить инвентаризацию"
        }
        if editingProductRegistration != nil {
            return "Сохранить приемку"
        }

        switch kind {
        case .order:
            return "Создать заказ"
        case .inventory:
            return "Создать инвентаризацию"
        case .productRegistration:
            return "Создать приемку"
        }
    }

    var sheetTitle: String {
        if let editingOrder {
            return "Ред. заказа №\(editingOrder.id)"
        }
        if let editingInventory {
            return "Ред. инвентаризации №\(editingInventory.id)"
        }
        if let editingProductRegistration {
            return "Ред. приемки №\(editingProductRegistration.id)"
        }
        return kind.title
    }

    var normalizedSearchQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var normalizedCounterpartyQuery: String {
        counterpartyName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var currentContactType: String? {
        guard showsCounterpartyField else { return nil }
        return kind == .order ? "buyer" : "supplier"
    }

    var counterpartySearchPrompt: String {
        kind == .order ? "Начните вводить имя клиента." : "Начните вводить имя поставщика."
    }

    var counterpartyEmptyStateTitle: String {
        kind == .order ? "Клиент не найден" : "Поставщик не найден"
    }

    var availableCurrencies: [HomeCurrency] {
        store.referenceData.currencies
    }

    var defaultCurrencyID: Int? {
        availableCurrencies.first?.id
    }

    var isCreateProductDisabled: Bool {
        isCreatingProduct
            || customArticle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || customPrice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var composerSectionPicker: some View {
        GeometryReader { proxy in
            let controlWidth = max(proxy.size.width - 4, 0)
            let knobWidth = controlWidth / 2

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                    )

                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .systemGray4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white.opacity(0.18), lineWidth: 1)
                    )
                    .frame(width: knobWidth)
                    .padding(2)
                    .offset(x: selectedSection == .info ? 0 : knobWidth)

                HStack(spacing: 0) {
                    sectionToggleButton(.info)
                    sectionToggleButton(.products)
                }
            }
        }
        .frame(height: 32)
    }

    var productSearchField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Поиск товара")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField("Артикул или название", text: $searchQuery)
                    .focused($focusedField, equals: .search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .foregroundStyle(.primary)

                if isSearchingProducts {
                    ProgressView()
                        .controlSize(.small)
                }

                if !searchQuery.isEmpty {
                    Button {
                        clearSearchQuery()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                // Вставка списка позиций целиком — по образцу заказа с сайта
                // («1. Gucci: Flora 100ml 1 x 5619₽ = 5619₽»), чтобы не искать
                // каждую строку руками.
                Button {
                    openPastedListOverlay()
                } label: {
                    Image(systemName: "list.bullet.rectangle.portrait")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .background(inputFieldBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(inputFieldBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture {
                presentSearchOverlay()
            }
        }
        .onChange(of: focusedField) { _, newValue in
            if newValue == .search {
                presentSearchOverlay()
            }
        }
        .onChange(of: searchQuery) { _, newValue in
            handleSearchQueryChange(newValue)
        }
    }

    var counterpartySearchField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                Text(counterpartyTitle)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 12)

                if shouldShowSaveContactToggle {
                    HStack(spacing: 8) {
                        Text("добавить контакт")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)

                        Toggle("", isOn: $shouldSaveContact)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .scaleEffect(0.82)
                    }
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField(counterpartyPlaceholder, text: $counterpartyName)
                    .focused($focusedField, equals: .counterparty)
                    .submitLabel(.search)
                    .foregroundStyle(.primary)
                    .environment(\.colorScheme, .light)   // светлая схема поля

                if isSearchingContacts {
                    ProgressView()
                        .controlSize(.small)
                }

                if !counterpartyName.isEmpty {
                    Button {
                        clearCounterpartyQuery()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(inputFieldBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(inputFieldBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture {
                presentCounterpartyOverlay()
            }
        }
        .onChange(of: focusedField) { _, newValue in
            if newValue == .counterparty {
                presentCounterpartyOverlay()
            } else if newValue != .search {
                dismissCounterpartySearch(clearResults: false)
            }
        }
        .onChange(of: counterpartyName) { _, newValue in
            handleCounterpartyQueryChange(newValue)
        }
    }

    var counterpartyResultsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if normalizedCounterpartyQuery.count < 2 {
                Text(counterpartySearchPrompt)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if counterpartyResults.isEmpty {
                // Пока идёт новый запрос, панель показывает прошлый ответ, а не
                // подменяется «Ищем…» — иначе она мигает на каждый символ.
                Text(hasCompletedContactSearch ? counterpartyEmptyStateTitle : "Ищем контакты…")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(counterpartyResults) { contact in
                            Button {
                                applyContactSelection(contact)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(contact.contactName)
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.primary)
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                    if let contactInfo = contact.contactInfo, !contactInfo.isEmpty {
                                        Text(contactInfo)
                                            .font(.system(size: 12, weight: .medium, design: .rounded))
                                            .foregroundStyle(.secondary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                                .padding(12)
                                .background(Color.black.opacity(0.04))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .tertiarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(inputFieldBorder, lineWidth: 1)
                )
        )
    }

    var searchResultsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if normalizedSearchQuery.count < 2 {
                Text("Начните вводить артикул или название товара.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if searchResults.isEmpty && !hasCompletedProductSearch {
                Text("Ищем товары…")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if searchResults.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Товар не найден")
                        .font(.system(size: 16, weight: .bold, design: .rounded))

                    Text("Можно создать новый товар и сразу добавить его в корзину.")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)

                    Button("Создать новый товар") {
                        openCreateProductOverlay()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(searchResults, id: \.id) { product in
                            HStack(spacing: 8) {
                                Button {
                                    appendProductToBasket(product)
                                    dismissProductOverlays(clearSearch: true)
                                } label: {
                                    Text(product.productName)
                                        .font(.system(size: 14, weight: .medium, design: .rounded))
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)

                                // Подставить полное наименование в поиск — чтобы доредактировать
                                // (дописать «10 мл») и создать вариант, не перепечатывая всё.
                                Button {
                                    searchQuery = product.productName
                                    focusedField = .search
                                } label: {
                                    Image(systemName: "square.and.pencil")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 36, height: 36)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(12)
                            .background(Color.black.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .tertiarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(inputFieldBorder, lineWidth: 1)
                )
        )
    }

    var createProductOverlay: some View {
        VStack(alignment: .leading, spacing: 12) {
            overlayGrabber

            HStack {
                Text("Новый товар")
                    .font(.system(size: 18, weight: .bold, design: .rounded))

                Spacer(minLength: 12)

                Button("Назад") {
                    isCreateProductOverlayPresented = false
                    isSearchOverlayPresented = true
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white)
                .clipShape(Capsule())
            }

            composerField(title: "Артикул", text: $customArticle, placeholder: "000010", focus: .customArticle)
            composerField(title: "Название", text: $customName, placeholder: "Название товара", focus: .customName)
            composerField(title: "Цена", text: $customPrice, placeholder: "0.00", keyboard: .numbersAndPunctuation, focus: .customPrice)

            if let productFormErrorMessage, !productFormErrorMessage.isEmpty {
                Text(productFormErrorMessage)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.red)
            }

            Button {
                Task {
                    await createCustomProduct()
                }
            } label: {
                HStack(spacing: 10) {
                    if isCreatingProduct {
                        ProgressView()
                            .tint(.white)
                    }

                    Text("Сохранить и добавить в корзину")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(StaticPressButtonStyle())
            .disabled(isCreateProductDisabled)
            .opacity(isCreateProductDisabled ? 0.45 : 1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(UIColor.systemBackground))
                .shadow(color: Color.black.opacity(0.14), radius: 22, x: 0, y: 10)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    var pastedListOverlay: some View {
        VStack(alignment: .leading, spacing: 12) {
            overlayGrabber

            HStack {
                Text("Список товаров")
                    .font(.system(size: 18, weight: .bold, design: .rounded))

                Spacer(minLength: 12)

                Button("Закрыть") {
                    dismissKeyboard()
                    isPastedListOverlayPresented = false
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white)
                .clipShape(Capsule())
            }

            // Всё содержимое — один скролл: с разобранным списком и развёрнутым
            // полем вставки окно иначе не влезает в экран.
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if showsPastedListEditor {
                        pastedListEditorSection
                    }

                    if let pastedListErrorMessage, !pastedListErrorMessage.isEmpty {
                        Text(pastedListErrorMessage)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !pastedListUnmatched.isEmpty {
                        pastedListUnmatchedNote
                    }

                    if !pastedListDrafts.isEmpty {
                        pastedListBasketSection
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
                // Жест на фоне, а не на самом содержимом: так тап по полю списка
                // ставит курсор, а тап по пустому месту убирает клавиатуру.
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            dismissKeyboard()
                        }
                }
            }
            .frame(maxHeight: 420)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            VStack(spacing: 8) {
                if showsPastedListEditor {
                    pastedListParseButton(isPrimary: pastedListDrafts.isEmpty)
                }

                if !pastedListDrafts.isEmpty {
                    Button {
                        commitPastedList()
                    } label: {
                        Text("Добавить в корзину (\(pastedListDrafts.count))")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(Color.black)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(StaticPressButtonStyle())
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(UIColor.systemBackground))
                .shadow(color: Color.black.opacity(0.14), radius: 22, x: 0, y: 10)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    /// Пока в мини-корзине пусто, окно — это поле вставки. С разобранными
    /// позициями поле сворачивается: место нужно списку.
    var showsPastedListEditor: Bool {
        pastedListDrafts.isEmpty || isPastedListEditorExpanded
    }

    @ViewBuilder
    var pastedListEditorSection: some View {
        Text("Примеры списков:\n1. Kajal: Dahab 100ml 1 x 8224₽ = 8224₽\n1 шт Kajal: Dahab 100ml 64\n1 шт. * Kajal: Dahab 100ml * 8224 ₽")
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

        TextEditor(text: $pastedListText)
            .focused($focusedField, equals: .pastedList)
            .environment(\.colorScheme, .light)
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .scrollContentBackground(.hidden)
            .frame(height: pastedListDrafts.isEmpty ? 132 : 88)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(inputFieldBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(inputFieldBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

        if !availableCurrencies.isEmpty {
            HStack(spacing: 10) {
                Text("Валюта списка")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 12)

                Menu {
                    ForEach(availableCurrencies) { currency in
                        Button {
                            pastedListCurrencyID = currency.id
                        } label: {
                            Text(currencyMenuTitle(for: currency))
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(currencyButtonTitle(for: pastedListCurrencyID ?? defaultCurrencyID))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(.primary)
                    .frame(width: 96, height: 36)
                    .background(inputFieldBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(inputFieldBorder, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }

        HStack(spacing: 10) {
            // Системная кнопка вставки: буфер читается без «Разрешить вставку?».
            PasteButton(payloadType: String.self) { strings in
                let text = strings.joined(separator: "\n")
                guard !text.isEmpty else { return }
                pastedListText = text
            }
            .labelStyle(.titleAndIcon)
            .buttonBorderShape(.capsule)

            Spacer(minLength: 0)

            if !pastedListText.isEmpty {
                Button("Очистить") {
                    pastedListText = ""
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
            }
        }

    }
}
