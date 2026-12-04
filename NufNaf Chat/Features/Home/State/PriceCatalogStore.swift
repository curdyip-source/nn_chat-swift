//
//  PriceCatalogStore.swift
//  NufNaf Chat
//
//  Копия прайс-листов (товары CL и свежие прайсы поставщиков). Пока есть сеть,
//  поиск идёт на сервере. Без сети ищем по этой копии.
//

import Foundation

actor PriceCatalogStore {
    static let shared = PriceCatalogStore()

    private var items: [PriceSearchResult]?

    private static var fileURL: URL? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folder = support.appendingPathComponent("PriceCatalog", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("catalog.json")
    }

    /// Тело ответа сервера (`{"items":[...]}`). Разбор здесь, не на главном акторе.
    func replace(json: Data) -> Bool {
        guard let decoded = decode(json), !decoded.isEmpty else { return false }
        items = decoded
        guard let fileURL = Self.fileURL else { return true }
        try? json.write(to: fileURL, options: .atomic)
        return true
    }

    func isEmpty() -> Bool { rows().isEmpty }

    func suppliers() -> [PriceSupplier] {
        var seen = Set<String>()
        var list: [PriceSupplier] = []
        for row in rows() where row.source != "CL" && seen.insert(row.source).inserted {
            list.append(PriceSupplier(email: row.source, date: row.priceDate ?? ""))
        }
        return list.sorted { $0.email < $1.email }
    }

    /// Точный режим — каждое слово запроса есть в названии или артикуле.
    /// Широкий без сети — хотя бы одно слово; серверная близость тут недоступна.
    func search(query: String, sources: [String], strict: Bool) -> [PriceSearchResult] {
        let tokens = query.lowercased()
            .replacingOccurrences(of: "ё", with: "е")
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return [] }
        let allow = Set(sources)
        var matched: [(PriceSearchResult, Int)] = []
        for row in rows() {
            if !allow.isEmpty && !allow.contains(row.source) { continue }
            let hay = fold(row.name + " " + (row.code ?? ""))
            let hits = tokens.reduce(0) { $0 + (hay.contains($1) ? 1 : 0) }
            if strict {
                guard hits == tokens.count else { continue }
            } else if hits == 0 {
                continue
            }
            matched.append((row, hits))
        }
        matched.sort { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return priceValue(lhs.0.price) < priceValue(rhs.0.price)
        }
        return matched.prefix(50).map(\.0)
    }

    private func rows() -> [PriceSearchResult] {
        if let items { return items }
        guard let fileURL = Self.fileURL,
              let data = try? Data(contentsOf: fileURL),
              let decoded = decode(data) else {
            items = []
            return []
        }
        items = decoded
        return decoded
    }

    private func decode(_ data: Data) -> [PriceSearchResult]? {
        if let envelope = try? JSONDecoder().decode(PriceCatalogResponse.self, from: data) {
            return envelope.items
        }
        return try? JSONDecoder().decode([PriceSearchResult].self, from: data)
    }

    private func fold(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
    }

    private func priceValue(_ price: String?) -> Decimal {
        guard let price, let value = Decimal(string: price) else { return Decimal.greatestFiniteMagnitude }
        return value
    }
}
