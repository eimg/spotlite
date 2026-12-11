import Foundation

public struct Emoji: Identifiable, Sendable, Equatable {
    public var id: String { glyph }
    public let glyph: String
    public let name: String
    public let category: String
    let terms: String
    let variant: Bool
}

public struct EmojiSection: Sendable {
    public let title: String
    public let items: [Emoji]
}

public struct EmojiCatalog: Sendable {
    public static let shared = EmojiCatalog()
    public let all: [Emoji]
    public let categories: [EmojiSection]
    private let lookup: [String: Emoji]

    private init() {
        let path = Bundle.main.url(forResource: "Emoji", withExtension: "tsv")
            ?? Bundle.module.url(forResource: "Emoji", withExtension: "tsv")
        let content = path.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        all = content.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 4 else { return nil }
            let name = String(fields[2])
            return Emoji(glyph: String(fields[1]), name: name, category: String(fields[0]),
                         terms: name.lowercased() + " " + fields[3].lowercased(),
                         variant: name.contains("skin tone"))
        }
        lookup = Dictionary(uniqueKeysWithValues: all.map { ($0.glyph, $0) })
        var groups = [EmojiSection]()
        let base = all.filter { !$0.variant }
        for item in base where groups.last?.title != item.category {
            groups.append(EmojiSection(title: item.category, items: base.filter { $0.category == item.category }))
        }
        categories = groups
    }

    public func sections(query: String, recent: [String]) -> [EmojiSection] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let favorites = recent.compactMap { lookup[$0] }
        if query.isEmpty {
            return (favorites.isEmpty ? [] : [EmojiSection(title: "Recently Used", items: favorites)]) + categories
        }
        // Pasted symbols can omit the emoji presentation selector (e.g. ❤ vs ❤️).
        if let exact = lookup[query] ?? lookup[query + "\u{fe0f}"] {
            return [EmojiSection(title: "Results", items: [exact])]
        }
        guard query.utf8.count <= 512 else { return [] }
        let words = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var buckets = [[Emoji]](repeating: [], count: 6)
        for item in all {
            let rank: Int
            if item.name.lowercased() == query { rank = 0 }
            else if !words.allSatisfy({ item.terms.contains($0) }) { continue }
            else if item.variant { rank = 5 }
            else if recent.contains(item.glyph) { rank = 1 }
            else if item.name.lowercased().hasPrefix(query) { rank = 2 }
            else if item.name.lowercased().contains(query) { rank = 3 }
            else { rank = 4 }
            buckets[rank].append(item)
        }
        let matches = buckets.flatMap { $0 }
        return matches.isEmpty ? [] : [EmojiSection(title: "Results", items: matches)]
    }
}
