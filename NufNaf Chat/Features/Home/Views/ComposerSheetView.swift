//
//  ComposerSheetView.swift
//  myclearprojectIOS
//
//  Created by GitHub Copilot on 24.03.2026.
//

import CryptoKit
import SwiftUI
import UIKit

struct ComposerSheetView: View {
    enum ComposerPagingConstants {
        static let animation = Animation.interactiveSpring(response: 0.32, dampingFraction: 0.86)
    }

    @EnvironmentObject var session: AppSession
    @State var selectedEstablishmentID: Int?
    @State var selectedOrderMethodID: Int?
    @State var selectedOrderSubMethod: String?
    @State var selectedOrderContactMethod: String?
    @State var selectedSalesChannel: String?
    @State var counterpartyName = ""
    /// Покупатель по ключу: ставится выбором из поиска контактов, меняется выбором
    /// другого, снимается только крестиком очистки поля. Правка имени ключ не трогает.
    /// По одному имени заказ не привязываем — тёзок много.
    @State var selectedContactID: Int?
    @State var info = ""
    @State var counterpartyResults: [HomeContact] = []
    @State var isSearchingContacts = false
    @State var contactSearchTask: Task<Void, Never>?
    /// Был ли уже ответ поиска по текущему вводу: до первого ответа пишем «Ищем…»,
    /// после — держим прошлый результат, пока не придёт новый (без мигания).
    @State var hasCompletedContactSearch = false
    @State var isCounterpartyOverlayPresented = false
    @State var shouldSaveContact = false
    @State var shouldMarkItemsInStock = false
    @State var searchQuery = ""
    @State var searchResults: [HomeProduct] = []
    @State var customArticle = ""
    @State var customName = ""
    @State var customPrice = "0.00"
    @State var selectedItems: [HomeComposerItemDraft] = []
    @State var isSubmitting = false
    @State var isSearchingProducts = false
    @State var productSearchTask: Task<Void, Never>?
    @State var hasCompletedProductSearch = false
    @State var isSearchOverlayPresented = false
    @State var isCreateProductOverlayPresented = false
    @State var isCreatingProduct = false
    @State var isPastedListOverlayPresented = false
    @State var pastedListText = ""
    @State var isApplyingPastedList = false
    @State var pastedListUnmatched: [String] = []
    @State var pastedListErrorMessage: String?
    @State var pastedListCurrencyID: Int?
    /// Мини-корзина окна вставки: разобранные позиции ждут проверки и уезжают в
    /// основную корзину только по кнопке «Добавить в корзину».
    @State var pastedListDrafts: [HomeComposerItemDraft] = []
    @State var pastedListNewProductIDs: Set<UUID> = []
    @State var isPastedListEditorExpanded = true
    @State var productFormErrorMessage: String?
    @State var submitErrorMessage: String?
    // Приёмка: доставка всей партии — делится по позициям пропорционально весу.
    @State var shippingCost = ""
    @State var shippingCurrencyID: Int?
    @State var priceValidationAlertItemID: UUID?
    /// Выбор «Перемещение» / «Заказ поставщику» и подтверждение смены статуса всех позиций.
    @State var pendingBulkItemStatusID: Int?
    @State var movementPrompt: ComposerItemStatusPrompt?
    @State var supplierPrompt: ComposerItemStatusPrompt?
    @State var supplierQuery = ""
    @State var supplierResults: [HomeContact] = []
    @State var isSearchingSuppliers = false
    @State var selectedSection: ComposerSection = .info
    @State var activeSection: ComposerSection?
    @State var pendingSection: ComposerSection?
    @FocusState var focusedField: FocusField?

    let orderContactMethods = ["WA", "TG", "AV", "IG", "SMS", "MX"]

    // Данные СДЭК (показываются, когда метод/подметод = СДЭК)
    @State var cdekName = ""
    @State var cdekPhone = ""
    @State var cdekCityQuery = ""
    @State var cdekCityCode: Int?
    @State var cdekCityResults: [CdekCity] = []
    @State var cdekMode = "pvz"
    @State var cdekPvzQuery = ""
    @State var cdekPvzCode: String?
    @State var cdekPvzResults: [CdekPvz] = []
    @State var cdekDeliveryAddress = ""
    @State var cdekPrefilledFor: Int?
    @State var suppressCdekCitySearch = false
    @State var suppressCdekPvzSearch = false

    let kind: HomeComposerKind
    let editingOrder: HomeOrder?
    /// Правка существующей инвентаризации/приёмки (кнопка-карандаш в документе) —
    /// та же форма, что и при создании, сохраняет через PUT документа.
    let editingInventory: HomeInventory?
    let editingProductRegistration: HomeProductRegistration?
    @ObservedObject var store: HomeStore
    let onClose: () -> Void
    let onOrderUpdated: ((HomeOrder) -> Void)?
    let onInventoryUpdated: ((HomeInventory) -> Void)?
    let onProductRegistrationUpdated: ((HomeProductRegistration) -> Void)?

    @MainActor
    init(
        kind: HomeComposerKind,
        editingOrder: HomeOrder? = nil,
        editingInventory: HomeInventory? = nil,
        editingProductRegistration: HomeProductRegistration? = nil,
        store: HomeStore,
        onClose: @escaping () -> Void,
        onOrderUpdated: ((HomeOrder) -> Void)? = nil,
        onInventoryUpdated: ((HomeInventory) -> Void)? = nil,
        onProductRegistrationUpdated: ((HomeProductRegistration) -> Void)? = nil
    ) {
        self.kind = kind
        self.editingOrder = editingOrder
        self.editingInventory = editingInventory
        self.editingProductRegistration = editingProductRegistration
        self.store = store
        self.onClose = onClose
        self.onOrderUpdated = onOrderUpdated
        self.onInventoryUpdated = onInventoryUpdated
        self.onProductRegistrationUpdated = onProductRegistrationUpdated

        if let editingInventory {
            _selectedEstablishmentID = State(initialValue: editingInventory.inventoryEstablishmentID)
            _counterpartyName = State(initialValue: editingInventory.inventorySupplier ?? "")
            _selectedItems = State(initialValue: editingInventory.items.map(HomeComposerItemDraft.init))
            return
        }
        if let editingProductRegistration {
            _selectedEstablishmentID = State(initialValue: editingProductRegistration.productRegistrationEstablishmentID)
            _counterpartyName = State(initialValue: editingProductRegistration.productRegistrationSupplier ?? "")
            _selectedItems = State(initialValue: editingProductRegistration.items.map(HomeComposerItemDraft.init))
            _shippingCost = State(initialValue: editingProductRegistration.productRegistrationShippingCost ?? "")
            _shippingCurrencyID = State(initialValue: editingProductRegistration.productRegistrationShippingCurrencyID)
            return
        }

        _selectedEstablishmentID = State(initialValue: editingOrder?.orderEstablishmentID)
        _selectedOrderMethodID = State(initialValue: editingOrder?.orderMethodID)
        _selectedOrderSubMethod = State(initialValue: editingOrder?.orderSubMethod)
        _selectedOrderContactMethod = State(initialValue: editingOrder?.orderContactMethod)
        _selectedSalesChannel = State(initialValue: editingOrder?.orderSalesChannel)
        _counterpartyName = State(initialValue: editingOrder?.orderCustomer ?? "")
        _selectedContactID = State(initialValue: editingOrder?.orderContactID)
        _info = State(initialValue: editingOrder?.orderInfo ?? "")
        _selectedItems = State(initialValue: editingOrder?.items.map(HomeComposerItemDraft.init) ?? [])
    }

    /// Позиция, для которой открыт лист маршрута или поставщика.
    struct ComposerItemStatusPrompt: Identifiable {
        let itemID: UUID
        let statusID: Int
        var id: UUID { itemID }
    }

    enum ComposerSection: String, CaseIterable, Identifiable {
        case info = "Информация"
        case products = "Список товаров"

        var id: String { rawValue }
    }

    enum FocusField: Hashable {
        case counterparty
        case info
        case search
        case customArticle
        case customName
        case customPrice
        case pastedList
        case itemPrice(UUID)
        case itemQuantity(UUID)
        case itemWeight(UUID)
        case shippingCost
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    sheetHeader

                    GeometryReader { proxy in
                        ComposerSectionPager(
                            selection: $selectedSection,
                            activeSection: $activeSection,
                            pendingSection: $pendingSection,
                            pageWidth: proxy.size.width,
                            infoPage: {
                                composerPage(minHeight: proxy.size.height - 12) {
                                    infoComposerContent
                                }
                            },
                            productsPage: {
                                composerPage(minHeight: proxy.size.height - 12) {
                                    productsComposerContent
                                }
                            }
                        )
                    }
                }

                if isCreateProductOverlayPresented || isPastedListOverlayPresented {
                    Color.black.opacity(0.16)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            dismissKeyboard()
                            // Окно вставки закрывается только «Закрыть»: тап мимо — это
                            // «убери клавиатуру», а не «выброси разобранный список».
                            guard !isPastedListOverlayPresented else { return }
                            dismissProductOverlays(clearSearch: false)
                        }
                }

                if isCreateProductOverlayPresented {
                    createProductOverlay
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if isPastedListOverlayPresented {
                    pastedListOverlay
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                composerFooter
            }
            .background(Color(UIColor.systemBackground))
            .onAppear {
                syncSelectedOrderSubMethod()
                applyDefaultCurrencyToItems()
            }
            .onChange(of: selectedOrderMethodID) { _, _ in
                syncSelectedOrderSubMethod()
            }
            .onChange(of: store.referenceData.currencies) { _, _ in
                applyDefaultCurrencyToItems()
            }
            // Тап по цене товара очищает старое значение — сразу вводим новое,
            // не стирая вручную. Срабатывает при получении фокуса полем цены позиции.
            .onChange(of: focusedField) { _, newValue in
                guard case let .itemPrice(itemID) = newValue else { return }
                if let index = selectedItems.firstIndex(where: { $0.id == itemID }) {
                    selectedItems[index].price = ""
                } else if let index = pastedListDrafts.firstIndex(where: { $0.id == itemID }) {
                    pastedListDrafts[index].price = ""
                }
            }
            .onChange(of: selectedSection) { _, newValue in
                pendingSection = newValue
                if activeSection != newValue {
                    withAnimation(ComposerPagingConstants.animation) {
                        activeSection = newValue
                    }
                }
                if newValue != .products {
                    dismissProductOverlays(clearSearch: false)
                }
                if newValue != .info {
                    dismissCounterpartySearch(clearResults: false)
                }
            }
            .transaction { transaction in
                transaction.animation = nil
            }
            .animation(.easeInOut(duration: 0.18), value: isCreateProductOverlayPresented || isSearchOverlayPresented || isPastedListOverlayPresented)
            .alert("Заполните цену", isPresented: priceValidationAlertBinding) {
                Button("Ок") {
                    focusPriceFieldForValidation()
                }
            } message: {
                Text("Укажите цену у выбранного товара перед созданием заказа.")
            }
            .onAppear {
                activeSection = selectedSection
                pendingSection = selectedSection
            }
        }
        .overlay {
            composerItemStatusOverlay
        }
    }

    @ViewBuilder
    var infoComposerContent: some View {
        if showsCounterpartyField {
            counterpartySearchField

            if isCounterpartyOverlayPresented {
                counterpartyResultsPanel
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }

        if kind == .order {
            composerField(title: "Информация", text: $info, placeholder: "г. Москва, улица Восьмая 6", focus: .info)
                .id("infoField")
            composerDivider
        } else if showsCounterpartyField {
            composerDivider
        }

        if kind == .order, !store.referenceData.salesChannels.isEmpty {
            composerSubMethodGroup(
                title: nil,
                options: store.referenceData.salesChannels.map { $0.orderSalesChannelName },
                selectedValue: selectedSalesChannel,
                onSelect: { selectedSalesChannel = ($0 == selectedSalesChannel) ? nil : $0 }
            )
            composerDivider
        }

        if !store.referenceData.establishments.isEmpty {
            composerChoiceGroup(
                items: store.referenceData.establishments,
                selectedID: selectedEstablishmentID,
                title: nil,
                layout: .equalWidthRow,
                value: { $0.establishmentName },
                onSelect: { selectedEstablishmentID = $0.id }
            )
        }

        // Доставка — сразу под выбором точки.
        if kind == .productRegistration {
            shippingField
        }

        if kind == .order {
            composerDivider

            composerSubMethodGroup(
                title: nil,
                options: orderContactMethods,
                selectedValue: selectedOrderContactMethod,
                onSelect: { selectedOrderContactMethod = ($0 == selectedOrderContactMethod) ? nil : $0 }
            )
        }

        if kind == .order, !store.referenceData.orderMethods.isEmpty {
            composerDivider

            composerChoiceGroup(
                items: store.referenceData.orderMethods,
                selectedID: selectedOrderMethodID,
                title: nil,
                layout: .threeColumnGrid,
                value: { $0.orderMethodName },
                onSelect: { selectedOrderMethodID = $0.id }
            )

            if !availableOrderSubMethods.isEmpty {
                composerDivider

                composerSubMethodGroup(
                    title: "Подспособ",
                    options: availableOrderSubMethods,
                    selectedValue: selectedOrderSubMethod,
                    onSelect: { selectedOrderSubMethod = $0 }
                )
            }

            if isCdekComposer {
                composerDivider
                cdekComposerBlock
                    .onAppear { prefillCdekIfNeeded() }
                    .onChange(of: selectedContactID) { _, _ in prefillCdekIfNeeded() }
            }
        }
    }

    var isCdekComposer: Bool {
        selectedOrderMethod?.orderMethodName == "СДЭК" || selectedOrderSubMethod == "СДЭК"
    }

    @ViewBuilder
    var cdekComposerBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Данные СДЭК").font(.subheadline.weight(.semibold))
            composerField(title: "Получатель (ФИО)", text: $cdekName, placeholder: "Иван Иванов")
            composerField(title: "Телефон", text: $cdekPhone, placeholder: "+7 900 000-00-00", keyboard: .phonePad)

            composerField(title: "Город (поиск)", text: $cdekCityQuery, placeholder: "Начните вводить город")
                .onChange(of: cdekCityQuery) { _, q in searchCdekCity(q) }
            ForEach(cdekCityResults) { city in
                Button {
                    suppressCdekCitySearch = true
                    cdekCityQuery = city.fullName ?? ""
                    cdekCityCode = city.code
                    cdekCityResults = []
                } label: {
                    Text(city.fullName ?? "—").font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Picker("Способ", selection: $cdekMode) {
                Text("В пункт выдачи").tag("pvz")
                Text("Курьером").tag("door")
            }.pickerStyle(.segmented)

            if cdekMode == "pvz" {
                composerField(title: "Пункт выдачи (по адресу)", text: $cdekPvzQuery, placeholder: cdekCityCode == nil ? "Сначала выберите город" : "Поиск ПВЗ")
                    .onChange(of: cdekPvzQuery) { _, q in searchCdekPvz(q) }
                ForEach(cdekPvzResults) { p in
                    Button {
                        suppressCdekPvzSearch = true
                        cdekPvzQuery = p.address ?? ""
                        cdekPvzCode = p.code
                        cdekPvzResults = []
                    } label: {
                        Text(p.address ?? "—").font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                composerField(title: "Адрес доставки", text: $cdekDeliveryAddress, placeholder: "Улица, дом, кв")
            }
        }
    }

    func searchCdekCity(_ query: String) {
        if suppressCdekCitySearch { suppressCdekCitySearch = false; return }
        cdekCityCode = nil
        cdekPvzCode = nil
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard cdekCityQuery == query else { return }
            let res = await store.searchCdekCities(accessToken: session.currentAccessToken, query: query)
            guard cdekCityQuery == query else { return }
            cdekCityResults = res
        }
    }

    func searchCdekPvz(_ query: String) {
        if suppressCdekPvzSearch { suppressCdekPvzSearch = false; return }
        cdekPvzCode = nil
        guard let code = cdekCityCode else { cdekPvzResults = []; return }
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard cdekPvzQuery == query else { return }
            let res = await store.fetchCdekDeliveryPoints(accessToken: session.currentAccessToken, cityCode: code, query: query)
            guard cdekPvzQuery == query else { return }
            cdekPvzResults = res
        }
    }

    func prefillCdekIfNeeded() {
        // Только по выбранному контакту: по имени подтягивались данные чужих тёзок.
        guard isCdekComposer, let contactID = selectedContactID, cdekPrefilledFor != contactID else { return }
        cdekPrefilledFor = contactID
        Task {
            guard let item = await store.cdekPrefill(accessToken: session.currentAccessToken, contactID: contactID) else { return }
            if let v = item.recipientName, cdekName.isEmpty { cdekName = v }
            if let v = item.recipientPhone, cdekPhone.isEmpty { cdekPhone = v }
            // Текст города/ПВЗ выставляем под suppress-флагом, иначе onChange →
            // searchCdek* обнулит только что подтянутый код, и тариф не загрузится.
            if let v = item.cityName, cdekCityQuery.isEmpty {
                suppressCdekCitySearch = true
                cdekCityQuery = v
            }
            if let v = item.cityCode, cdekCityCode == nil { cdekCityCode = v }
            if item.deliveryMode == "door" || item.deliveryMode == "pvz" { cdekMode = item.deliveryMode! }
            if let v = item.pvzAddress, cdekPvzQuery.isEmpty {
                suppressCdekPvzSearch = true
                cdekPvzQuery = v
            }
            if let v = item.pvzCode, cdekPvzCode == nil { cdekPvzCode = v }
            if let v = item.deliveryAddress, cdekDeliveryAddress.isEmpty { cdekDeliveryAddress = v }
        }
    }

    func cdekRequestForComposer() -> HomeOrderCdekRequest? {
        guard isCdekComposer else { return nil }
        return HomeOrderCdekRequest(
            recipientName: cdekName.isEmpty ? nil : cdekName,
            recipientPhone: cdekPhone.isEmpty ? nil : cdekPhone,
            cityCode: cdekCityCode,
            cityName: cdekCityQuery.isEmpty ? nil : cdekCityQuery,
            deliveryMode: cdekMode,
            pvzCode: cdekMode == "pvz" ? cdekPvzCode : nil,
            pvzAddress: cdekMode == "pvz" ? (cdekPvzQuery.isEmpty ? nil : cdekPvzQuery) : nil,
            deliveryAddress: cdekMode == "door" ? (cdekDeliveryAddress.isEmpty ? nil : cdekDeliveryAddress) : nil
        )
    }

    @ViewBuilder
    var productsComposerContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text("Корзина")
                    .font(.system(size: 18, weight: .bold, design: .rounded))

                Spacer(minLength: 12)

                if shouldShowItemsInStockToggle {
                    HStack(spacing: 8) {
                        Text("товары в наличии")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)

                        Toggle("", isOn: $shouldMarkItemsInStock)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .scaleEffect(0.82)
                    }
                }
            }

            productSearchField

            // Мини-корзина окна вставки живёт отдельно от корзины заказа: без
            // напоминания разобранный список можно забыть подтвердить.
            if !pastedListDrafts.isEmpty {
                Button {
                    openPastedListOverlay()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "list.bullet.rectangle.portrait")
                            .font(.system(size: 14, weight: .semibold))

                        Text("Вставленный список: \(pastedListDrafts.count) поз. — проверьте и добавьте")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(.orange)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if isSearchOverlayPresented {
                searchResultsPanel
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if selectedItems.isEmpty {
                Text("Добавьте товары через поиск или создайте новый товар из нижнего окна.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                composerDivider

                Text("Добавленные позиции")
                    .font(.system(size: 18, weight: .bold, design: .rounded))

                // Обычный VStack, а не ленивый: ленивый стек выгружает и пересоздаёт
                // карточки с полями ввода при прокрутке к фокусу, что при быстрой смене
                // фокуса цена ↔ количество ведёт к лишним перестройкам и потере фокуса.
                VStack(alignment: .leading, spacing: 8) {
                    ForEach($selectedItems) { $item in
                        let itemID = item.id
                        compactSelectedItemCard($item) {
                            selectedItems.removeAll { $0.id == itemID }
                        }
                        .id(itemID)
                    }
                }
            }
        }
    }

    func composerPage<PageContent: View>(minHeight: CGFloat, @ViewBuilder content: @escaping () -> PageContent) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let submitErrorMessage, !submitErrorMessage.isEmpty {
                        Text(submitErrorMessage)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: minHeight, alignment: .top)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 16)
                .contentShape(Rectangle())
                .onTapGesture {
                    dismissKeyboard()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            // Тап в «Информация» поднимает поле к верху (под свитчер), чтобы кнопки
            // Склад/Способ/Метод были видны — как scroll-to-top в СДЭК-накладной.
            .onChange(of: focusedField) { _, field in
                switch field {
                case .info:
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        withAnimation { proxy.scrollTo("infoField", anchor: .top) }
                    }
                case .itemPrice(let itemID), .itemQuantity(let itemID), .itemWeight(let itemID):
                    // Системный автоскролл ставит поле вплотную к клавиатуре, и кнопка
                    // «Создать заказ» над клавиатурой перекрывала низ карточки — поднимаем
                    // карточку выше. На чужой странице такого id нет, и scrollTo ничего не делает.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(itemID, anchor: UnitPoint(x: 0.5, y: 0.4))
                        }
                    }
                default:
                    break
                }
            }
        }
    }

    struct ComposerSectionPager<InfoPage: View, ProductsPage: View>: View {
        @Binding var selection: ComposerSection
        @Binding var activeSection: ComposerSection?
        @Binding var pendingSection: ComposerSection?
        let pageWidth: CGFloat

        @ViewBuilder let infoPage: () -> InfoPage
        @ViewBuilder let productsPage: () -> ProductsPage

        var body: some View {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    infoPage()
                        .frame(width: pageWidth)
                        .id(ComposerSection.info)

                    productsPage()
                        .frame(width: pageWidth)
                        .id(ComposerSection.products)
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $activeSection)
            .onScrollPhaseChange { _, newPhase in
                guard newPhase == .idle,
                      let pendingSection,
                      pendingSection != selection else {
                    return
                }
                selection = pendingSection
            }
            .onChange(of: activeSection) { _, section in
                guard let section else { return }
                pendingSection = section
            }
        }
    }
}
