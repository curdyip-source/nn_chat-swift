// Листы поставщика, маршрута и расщепления позиции.

import SwiftUI
import UIKit

struct CRMSupplierSelectionSheet: View {
    @Binding var query: String
    let results: [HomeContact]
    let isSearching: Bool
    let onQueryChange: (String) -> Void
    let onClose: () -> Void
    let onClear: () -> Void
    let onSelectContact: (HomeContact) -> Void
    let onCreateContact: () -> Void
    let onConfirm: () -> Void
    let onSkip: () -> Void

    private var normalizedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Поставщик")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Можно выбрать поставщика из базы или ввести нового. Тап по существующему поставщику сразу сохранит его для товара.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.white.opacity(0.68))

                TextField("ИП Воробьев", text: $query)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .foregroundStyle(.white)

                if !query.isEmpty {
                    Button(action: onClear) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
            .onChange(of: query) { _, newValue in
                onQueryChange(newValue)
            }

            supplierResultsPanel

            HStack(spacing: 10) {
                Button(action: onSkip) {
                    Text("Пропустить")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(action: onConfirm) {
                    Text("Сохранить")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color(red: 0.48, green: 0.84, blue: 0.60), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Button(action: onClose) {
                Text("Отмена")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color(red: 0.78, green: 0.25, blue: 0.29), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.14, green: 0.15, blue: 0.18))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 10)
        )
    }

    @ViewBuilder
    private var supplierResultsPanel: some View {
        if isSearching {
            VStack(spacing: 12) {
                ProgressView()
                    .tint(.white)
                Text(normalizedQuery.isEmpty ? "Загружаем поставщиков..." : "Ищем поставщиков...")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 120)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if results.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(normalizedQuery.isEmpty ? "Поставщики не найдены" : "Поставщик не найден")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text(normalizedQuery.isEmpty
                     ? "В базе пока нет поставщиков. Можно ввести нового вручную и сохранить его."
                     : "Можно добавить нового поставщика в базу и сразу выбрать его для товара.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))

                if !normalizedQuery.isEmpty {
                    Button(action: onCreateContact) {
                        Text("Добавить в базу и выбрать")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(results) { contact in
                        Button {
                            onSelectContact(contact)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(contact.contactName)
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                if let contactInfo = contact.contactInfo, !contactInfo.isEmpty {
                                    Text(contactInfo)
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.68))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(12)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 220)
        }
    }
}

struct CRMMovementRouteSheet: View {
    let establishments: [HomeEstablishment]
    let initialSourceEstablishmentID: Int?
    let initialDestinationEstablishmentID: Int?
    let onClose: () -> Void
    let onConfirm: (Int, Int) -> Void

    @State private var sourceEstablishmentID: Int?
    @State private var destinationEstablishmentID: Int?

    init(
        establishments: [HomeEstablishment],
        initialSourceEstablishmentID: Int?,
        initialDestinationEstablishmentID: Int?,
        onClose: @escaping () -> Void,
        onConfirm: @escaping (Int, Int) -> Void
    ) {
        self.establishments = establishments
        self.initialSourceEstablishmentID = initialSourceEstablishmentID
        self.initialDestinationEstablishmentID = initialDestinationEstablishmentID
        self.onClose = onClose
        self.onConfirm = onConfirm
        _sourceEstablishmentID = State(initialValue: initialSourceEstablishmentID)
        _destinationEstablishmentID = State(initialValue: initialDestinationEstablishmentID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Перемещение")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Выбери точки Откуда и Куда")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))

            routeSelector(title: "Откуда", selection: $sourceEstablishmentID)
            routeSelector(title: "Куда", selection: $destinationEstablishmentID)

            HStack(spacing: 10) {
                Button(action: onClose) {
                    Text("Отмена")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color(red: 0.78, green: 0.25, blue: 0.29), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    guard let sourceEstablishmentID, let destinationEstablishmentID else { return }
                    onConfirm(sourceEstablishmentID, destinationEstablishmentID)
                } label: {
                    Text("Сохранить")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color(red: 0.48, green: 0.84, blue: 0.60), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(sourceEstablishmentID == nil || destinationEstablishmentID == nil || sourceEstablishmentID == destinationEstablishmentID)
                .opacity(sourceEstablishmentID == nil || destinationEstablishmentID == nil || sourceEstablishmentID == destinationEstablishmentID ? 0.55 : 1)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(red: 0.14, green: 0.15, blue: 0.18))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: 1.2)
                )
        )
        .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 10)
    }

    private func routeSelector(title: String, selection: Binding<Int?>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.82))

            Menu {
                ForEach(establishments) { establishment in
                    Button {
                        selection.wrappedValue = establishment.id
                    } label: {
                        Text(establishment.establishmentName)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(establishmentTitle(for: selection.wrappedValue) ?? "Выбери точку")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func establishmentTitle(for id: Int?) -> String? {
        establishments.first(where: { $0.id == id })?.establishmentName
    }
}

struct CRMSectionBar: View {
    @Binding var selection: CRMSection
    let sections: [CRMSection]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(sections) { section in
                Button {
                    selection = section
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: section.iconName)
                            .font(.system(size: 17, weight: .bold))

                        Text(section.rawValue)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .foregroundStyle(selection == section ? AppTheme.primaryButtonText : AppTheme.secondaryButtonText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(
                        (selection == section ? AppTheme.primaryButtonBackground : AppTheme.secondaryButtonBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(section.accessibilityTitle)
            }
        }
    }
}

/// Кусок позиции после разложения по штукам. Одинаковые статус, поставщик и маршрут
/// уже склеены в одно количество.
struct CRMOrderItemSplitPiece: Equatable {
    let statusID: Int?
    let supplier: String?
    let sourceEstablishmentID: Int?
    let destinationEstablishmentID: Int?
    var quantity: Int
}

struct CRMProductSplitUnit: Identifiable {
    let id: Int
    var statusID: Int?
    var supplier: String?
    var sourceEstablishmentID: Int?
    var destinationEstablishmentID: Int?
}

/// Удержание товара в «Товарах»: фон как у сообщения в чате, снизу — по строке на каждую штуку.
struct CRMProductSplitOverlay: View {
    let entry: CRMOrderProductEntry
    let statuses: [HomeStatus]
    let establishments: [HomeEstablishment]
    let currencyTitle: (Int?) -> String
    let onSearchSuppliers: (String) async -> [HomeContact]
    let onCancel: () -> Void
    let onApply: ([CRMOrderItemSplitPiece]) -> Void

    @State private var units: [CRMProductSplitUnit]
    @State private var supplierUnitID: Int?
    @State private var supplierStatusID: Int?
    @State private var movementUnitID: Int?
    @State private var movementStatusID: Int?
    @State private var supplierQuery = ""
    @State private var supplierResults: [HomeContact] = []
    @State private var isSearchingSuppliers = false

    init(
        entry: CRMOrderProductEntry,
        statuses: [HomeStatus],
        establishments: [HomeEstablishment],
        currencyTitle: @escaping (Int?) -> String,
        onSearchSuppliers: @escaping (String) async -> [HomeContact],
        onCancel: @escaping () -> Void,
        onApply: @escaping ([CRMOrderItemSplitPiece]) -> Void
    ) {
        self.entry = entry
        self.statuses = statuses
        self.establishments = establishments
        self.currencyTitle = currencyTitle
        self.onSearchSuppliers = onSearchSuppliers
        self.onCancel = onCancel
        self.onApply = onApply
        let item = entry.item
        _units = State(initialValue: (0..<max(item.orderItemQuantity, 0)).map { index in
            CRMProductSplitUnit(
                id: index,
                statusID: item.orderItemStatusID,
                supplier: item.orderItemSupplier,
                sourceEstablishmentID: item.orderItemSourceEstablishmentID,
                destinationEstablishmentID: item.orderItemDestinationEstablishmentID
            )
        })
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.24))
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)

            VStack(alignment: .leading, spacing: 10) {
                previewCard
                    .environment(\.colorScheme, .light)

                unitsPanel
                    .environment(\.colorScheme, .light)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

            if let supplierUnitID, let supplierStatusID {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .onTapGesture { dismissSupplier() }
                CRMSupplierSelectionSheet(
                    query: $supplierQuery,
                    results: supplierResults,
                    isSearching: isSearchingSuppliers,
                    onQueryChange: searchSuppliers,
                    onClose: dismissSupplier,
                    onClear: {
                        supplierQuery = ""
                        searchSuppliers("")
                    },
                    onSelectContact: { contact in
                        applySupplier(contact.contactName, unitID: supplierUnitID, statusID: supplierStatusID)
                    },
                    onCreateContact: {
                        applySupplier(supplierQuery, unitID: supplierUnitID, statusID: supplierStatusID)
                    },
                    onConfirm: {
                        applySupplier(supplierQuery, unitID: supplierUnitID, statusID: supplierStatusID)
                    },
                    onSkip: {
                        applySupplier(nil, unitID: supplierUnitID, statusID: supplierStatusID)
                    }
                )
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

            if let movementUnitID, let movementStatusID, let unit = units.first(where: { $0.id == movementUnitID }) {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .onTapGesture { dismissMovement() }
                CRMMovementRouteSheet(
                    establishments: establishments,
                    initialSourceEstablishmentID: unit.sourceEstablishmentID,
                    initialDestinationEstablishmentID: unit.destinationEstablishmentID,
                    onClose: dismissMovement,
                    onConfirm: { sourceID, destinationID in
                        updateUnit(movementUnitID) {
                            $0.statusID = movementStatusID
                            $0.supplier = nil
                            $0.sourceEstablishmentID = sourceID
                            $0.destinationEstablishmentID = destinationID
                        }
                        dismissMovement()
                    }
                )
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.item.orderItemName)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Заказ №\(entry.order.id) * \(Text("\(entry.item.orderItemQuantity) шт.").fontWeight(.bold).foregroundColor(.primary)) * \(AppAmount.grouped(entry.item.orderItemPrice))\(currencyTitle(entry.item.orderItemCurrencyID))")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.18), radius: 18, x: 0, y: 8)
    }

    private var unitsPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Каждая штука отдельно. Одинаковые статус и поставщик сольются в одну позицию.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Color.black.opacity(0.55))
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(units) { unit in
                        unitRow(unit)
                        if unit.id != units.last?.id {
                            Rectangle()
                                .fill(Color.black.opacity(0.08))
                                .frame(height: 1)
                                .padding(.horizontal, 12)
                        }
                    }
                }
            }
            .frame(maxHeight: 360)

            Rectangle()
                .fill(Color.black.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 12)

            Button {
                onApply(groupedPieces())
            } label: {
                Text("Готово")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.plain)
        }
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
        )
    }

    private func unitRow(_ unit: CRMProductSplitUnit) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(unit.id + 1)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Color.black.opacity(0.45))
                .frame(width: 18, alignment: .leading)
                .padding(.top, 4)

            Text(entry.item.orderItemName)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.black)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 4) {
                CRMStatusMenu(
                    title: statusTitle(unit.statusID),
                    color: BusinessDocumentColors.statusColor(statuses.first { $0.id == unit.statusID }?.statusColor),
                    statuses: statuses,
                    selectedStatusID: unit.statusID,
                    size: .compact,
                    isDisabled: false,
                    onSelect: { selectStatus(unitID: unit.id, statusID: $0) }
                )
                if let line = secondaryLine(unit) {
                    Text(line)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.black.opacity(0.55))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 140, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func selectStatus(unitID: Int, statusID: Int) {
        guard let status = statuses.first(where: { $0.id == statusID }) else { return }
        if status.statusStatus == "Перемещение" {
            movementUnitID = unitID
            movementStatusID = statusID
            return
        }
        if status.statusStatus == "Заказ поставщику" {
            let current = units.first { $0.id == unitID }
            supplierUnitID = unitID
            supplierStatusID = statusID
            supplierQuery = current?.supplier ?? ""
            supplierResults = []
            isSearchingSuppliers = true
            searchSuppliers(supplierQuery)
            return
        }
        updateUnit(unitID) {
            $0.statusID = statusID
            if !keepsSupplier(status.statusStatus) {
                $0.supplier = nil
            }
            $0.sourceEstablishmentID = nil
            $0.destinationEstablishmentID = nil
        }
    }

    private func applySupplier(_ raw: String?, unitID: Int, statusID: Int) {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        updateUnit(unitID) {
            $0.statusID = statusID
            $0.supplier = (trimmed?.isEmpty == false) ? trimmed : nil
            $0.sourceEstablishmentID = nil
            $0.destinationEstablishmentID = nil
        }
        dismissSupplier()
    }

    private func updateUnit(_ id: Int, _ change: (inout CRMProductSplitUnit) -> Void) {
        guard let index = units.firstIndex(where: { $0.id == id }) else { return }
        change(&units[index])
    }

    private func dismissSupplier() {
        supplierUnitID = nil
        supplierStatusID = nil
        supplierResults = []
        isSearchingSuppliers = false
    }

    private func dismissMovement() {
        movementUnitID = nil
        movementStatusID = nil
    }

    private func searchSuppliers(_ query: String) {
        isSearchingSuppliers = true
        let expected = query
        Task {
            let results = await onSearchSuppliers(expected)
            guard supplierUnitID != nil, supplierQuery == expected else { return }
            supplierResults = results
            isSearchingSuppliers = false
        }
    }

    private func groupedPieces() -> [CRMOrderItemSplitPiece] {
        var pieces: [CRMOrderItemSplitPiece] = []
        for unit in units {
            let name = statusTitle(unit.statusID)
            let supplier = keepsSupplier(name) ? normalized(unit.supplier) : nil
            let source = name == "Перемещение" ? unit.sourceEstablishmentID : nil
            let destination = name == "Перемещение" ? unit.destinationEstablishmentID : nil
            if let index = pieces.firstIndex(where: {
                $0.statusID == unit.statusID
                    && normalized($0.supplier) == normalized(supplier)
                    && $0.sourceEstablishmentID == source
                    && $0.destinationEstablishmentID == destination
            }) {
                pieces[index].quantity += 1
            } else {
                pieces.append(CRMOrderItemSplitPiece(
                    statusID: unit.statusID,
                    supplier: supplier,
                    sourceEstablishmentID: source,
                    destinationEstablishmentID: destination,
                    quantity: 1
                ))
            }
        }
        return pieces
    }

    private func statusTitle(_ statusID: Int?) -> String {
        if let status = statuses.first(where: { $0.id == statusID })?.statusStatus, !status.isEmpty {
            return status
        }
        return entry.item.orderItemStatus ?? "Статус"
    }

    private func keepsSupplier(_ statusName: String) -> Bool {
        statusName == "Заказ поставщику" || statusName == "Заказано"
    }

    private func normalized(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func secondaryLine(_ unit: CRMProductSplitUnit) -> String? {
        let name = statusTitle(unit.statusID)
        if keepsSupplier(name), let supplier = normalized(unit.supplier).nilIfEmpty {
            return supplier
        }
        guard name == "Перемещение" else { return nil }
        let source = establishments.first { $0.id == unit.sourceEstablishmentID }?.establishmentName
        let destination = establishments.first { $0.id == unit.destinationEstablishmentID }?.establishmentName
        guard let source, let destination, !source.isEmpty, !destination.isEmpty else { return nil }
        return "\(source) -> \(destination)"
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

func summarizedTotal(entries: [(price: String, quantity: Int, currency: String)]) -> String {
    guard !entries.isEmpty else { return "" }

    // Считаем сумму по каждой валюте отдельно и склеиваем через « + » (10₽ + 55$),
    // чтобы мультивалютный заказ читался как сумма, а не «или/или».
    var order: [String] = []
    var totals: [String: Decimal] = [:]
    for entry in entries {
        let normalized = entry.price
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Decimal(string: normalized) else {
            return "\(entries.count) поз."
        }
        if totals[entry.currency] == nil { order.append(entry.currency) }
        totals[entry.currency, default: .zero] += value * Decimal(entry.quantity)
    }

    return order.compactMap { currency -> String? in
        guard let sum = totals[currency] else { return nil }
        // Разряды тысяч через пробел: «17 308.00₽» (AppAmount — единый формат сумм).
        return "\(AppAmount.grouped(sum))\(currency)"
    }.joined(separator: " + ")
}
