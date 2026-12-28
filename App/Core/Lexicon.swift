import Foundation

/// One meaning. Keys are short because the file holds twelve thousand of these.
struct Sense: Codable, Hashable, Sendable {
    var p: String?, h: String?, t: String?, n: Int?, a: Bool?, c: String?, k: Bool?
    var part: String { p ?? "" }
    /// The phrase this meaning belongs to, such as "make up".
    var phrase: String? { h }
    var text: String { t ?? "" }
    var context: String { c ?? "" }
    /// The list prints these in bold: the ones the exam keeps coming back to.
    var isKey: Bool { k ?? false }
}
/// A word as one unit of the list prints it.
struct Listing: Codable, Hashable, Sendable {
    var u: [[Int]], f: Int?, a: Bool?, x: Bool?, z: Bool?, s: [Sense]
    var isUnseen: Bool { x ?? false }
    /// The list left the cell empty; the meaning was added for this app.
    var isAdded: Bool { z ?? false }
    var count: Int { f ?? 0 }
    var countText: String { (a == true ? "≈" : "") + "\(count)" }
    func amount(_ sense: Sense) -> String? { sense.n.map { (sense.a == true ? "≈" : "") + "\($0)" + (isUnseen ? "%" : "") } }
}
struct Entry: Codable, Hashable, Sendable {
    var w: String, q: [String], g: [Listing]
    var word: String { w }
    var spoken: String { q.first ?? w }
    var senses: [Sense] { g.flatMap(\.s) }
    /// A one-line meaning for lists.
    var brief: String {
        var seen: Set<String> = [], parts: [String] = []
        for sense in g[0].s where sense.phrase == nil && !sense.text.isEmpty && seen.insert(sense.text).inserted { parts.append(sense.part + " " + sense.text); if parts.count == 3 { break } }
        if parts.isEmpty, let first = g[0].s.first { return first.text.isEmpty ? first.context : first.text }
        return parts.joined(separator: "；").trimmingCharacters(in: .whitespaces)
    }
    /// Only in the basic half of the list.
    var isBasic: Bool { g.allSatisfy { $0.u.allSatisfy { $0[0] == 1 } } }
    var amount: String { g[0].isUnseen ? "未考" : g[0].countText }
}
struct Unit: Codable, Hashable, Sendable, Identifiable {
    var b: Int, n: Int, w: [Int]
    var id: Int { b * 100 + n }
    var book: String { Unit.books[b] }
    static let books = ["必考词", "基础词"]
}
/// Words that share a root, a prefix or a suffix.
struct Family: Hashable, Sendable, Identifiable {
    enum Kind: Int, CaseIterable, Sendable { case root, prefix, suffix
        var name: String { switch self { case .root: "词根"; case .prefix: "前缀"; case .suffix: "后缀" } }
    }
    var id: Int, kind: Kind, form: String, meaning: String, words: [Int]
    /// Short enough for a tile: three spellings at most.
    var brief: String { let forms = form.components(separatedBy: " / "); return forms.count > 3 ? forms.prefix(3).joined(separator: " / ") + " …" : form }
}
struct Hit: Hashable, Sendable, Identifiable {
    enum Kind: Int, Sendable { case exact, form, prefix, phrase, meaning, near }
    var index: Int, kind: Kind, sense: Sense?
    var id: Int { index }
}

final class Lexicon: Sendable {
    let entries: [Entry], units: [Unit], families: [Family]
    private let familiesOf: [Int: [Int]]
    private let lemmas: Lemmatizer
    private let exact: [String: [Int]]
    /// Every spelling in alphabetical order, for finding by the first letters.
    private let spellings: [(key: String, index: Int)]
    private let phrases: [(text: String, index: Int, sense: Sense)]
    private let byWord: [String: Int]
    /// Every phrase with the words it stands under, the most frequent use first.
    let phraseUses: [String: [(index: Int, sense: Sense)]]

    private struct File: Codable { var words: [Entry], units: [Unit] }
    private struct Root: Codable { var k: Int, f: String, m: String, w: [String] }
    init(json: Data, roots: Data? = nil, lemmas: Lemmatizer) throws {
        let file = try JSONDecoder().decode(File.self, from: json)
        entries = file.words; units = file.units; self.lemmas = lemmas
        var exact: [String: [Int]] = [:], spellings: [(key: String, index: Int)] = [], phrases: [(text: String, index: Int, sense: Sense)] = [], byWord: [String: Int] = [:]
        for (index, entry) in file.words.enumerated() {
            byWord[entry.w] = index
            for key in entry.q { exact[key, default: []].append(index); spellings.append((key, index)) }
            for sense in entry.senses { if let phrase = sense.phrase { phrases.append((" " + Lexicon.plain(phrase), index, sense)) } }
        }
        spellings.sort { ($0.key, $0.index) < ($1.key, $1.index) }
        var uses: [String: [(index: Int, sense: Sense)]] = [:]
        for item in phrases { uses[String(item.text.dropFirst()), default: []].append((item.index, item.sense)) }
        phraseUses = uses.mapValues { $0.sorted { ($0.sense.n ?? 0, $1.index) > ($1.sense.n ?? 0, $0.index) } }
        var families: [Family] = [], familiesOf: [Int: [Int]] = [:]
        for root in try roots.map({ try JSONDecoder().decode([Root].self, from: $0) }) ?? [] {
            let words = root.w.compactMap { byWord[$0] }
            guard words.count > 1, let kind = Family.Kind(rawValue: root.k) else { continue }
            for word in words { familiesOf[word, default: []].append(families.count) }
            families.append(Family(id: families.count, kind: kind, form: root.f, meaning: root.m, words: words))
        }
        self.families = families; self.familiesOf = familiesOf
        self.exact = exact; self.spellings = spellings; self.phrases = phrases; self.byWord = byWord
    }

    /// What a word is built from: prefix, root, suffix.
    func parts(of index: Int) -> [Family] {
        let order: [Family.Kind] = [.prefix, .root, .suffix]
        return (familiesOf[index] ?? []).map { families[$0] }.sorted { (order.firstIndex(of: $0.kind)!, $0.id) < (order.firstIndex(of: $1.kind)!, $1.id) }
    }
    func index(of word: String) -> Int? { byWord[word] }
    /// The word spelled this way; one whose name is just that comes before variants such as "stor(e)".
    func exactIndex(_ spelling: String) -> Int? { exact[spelling].flatMap { found in found.first { entries[$0].w.lowercased() == spelling } ?? found.first } }
    func bases(_ word: String) -> [String] { lemmas.candidates(word) }
    func unit(_ id: Int) -> Unit? { units.first { $0.id == id } }

    static func plain(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "’", with: "'").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func search(_ raw: String, limit: Int = 120) -> [Hit] {
        let query = Lexicon.plain(raw)
        guard !query.isEmpty else { return [] }
        return query.unicodeScalars.contains(where: { $0.value >= 0x2E80 }) ? chinese(query, limit) : english(query, limit)
    }

    private func english(_ query: String, _ limit: Int) -> [Hit] {
        var hits: [Hit] = [], seen: Set<Int> = []
        func add(_ index: Int, _ kind: Hit.Kind, _ sense: Sense? = nil) { if hits.count < limit, seen.insert(index).inserted { hits.append(Hit(index: index, kind: kind, sense: sense)) } }
        exact[query]?.forEach { add($0, .exact) }
        let words = query.split(separator: " ").map(String.init), single = words.count == 1
        if single { for lemma in lemmas.candidates(query) where lemma != query { exact[lemma]?.forEach { add($0, .form) } } }
        var low = 0, high = spellings.count
        while low < high { let middle = (low + high) / 2; if spellings[middle].key < query { low = middle + 1 } else { high = middle } }
        while low < spellings.count, spellings[low].key.hasPrefix(query), hits.count < limit { add(spellings[low].index, .prefix); low += 1 }
        if query.count > 1 {
            // "took place" should find "take place".
            var wanted = [" " + query]
            if !single { wanted += lemmas.candidates(words[0]).filter { $0 != words[0] }.map { " " + ([$0] + words.dropFirst()).joined(separator: " ") } }
            let found = phrases.filter { phrase in wanted.contains { phrase.text.contains($0) } }
            for item in found.sorted(by: { ($0.sense.n ?? 0, $1.index) > ($1.sense.n ?? 0, $0.index) }) { add(item.index, .phrase, item.sense) }
        }
        if hits.isEmpty, single, query.count > 2 {
            let allowed = query.count < 5 ? 1 : 2, letters = Array(query.utf8)
            spellings.compactMap { item -> (Int, Int)? in
                let distance = Lexicon.distance(letters, Array(item.key.utf8), allowed)
                return distance <= allowed ? (distance, item.index) : nil
            }
            .sorted { ($0.0, -entries[$0.1].g[0].count) < ($1.0, -entries[$1.1].g[0].count) }.prefix(12).forEach { add($0.1, .near) }
        }
        return hits
    }

    private static let stops = CharacterSet(charactersIn: "，；、,; （）()")
    private func chinese(_ query: String, _ limit: Int) -> [Hit] {
        var found: [(rank: Int, weight: Int, hit: Hit)] = []
        for (index, entry) in entries.enumerated() {
            var best: (rank: Int, weight: Int, sense: Sense)?
            for listing in entry.g {
                for sense in listing.s {
                    let rank: Int
                    if sense.text.contains(query) {
                        let whole = sense.text.components(separatedBy: Lexicon.stops).contains { $0 == query || $0 == query + "的" || $0 == query + "地" }
                        rank = whole ? 0 : 1
                    } else if sense.context.contains(query) { rank = 2 } else { continue }
                    let weight = listing.isUnseen ? 0 : sense.n ?? 0, order = rank * 2 + (sense.phrase == nil ? 0 : 1)
                    if best == nil || (order, -weight) < (best!.rank, -best!.weight) { best = (order, weight, sense) }
                }
            }
            if let best { found.append((best.rank, best.weight, Hit(index: index, kind: .meaning, sense: best.sense))) }
        }
        return found.sorted { ($0.rank, -$0.weight, $0.hit.index) < ($1.rank, -$1.weight, $1.hit.index) }.prefix(limit).map(\.hit)
    }

    /// Edit distance where swapping two neighbours counts once; gives up past `limit`.
    static func distance(_ a: [UInt8], _ b: [UInt8], _ limit: Int) -> Int {
        if abs(a.count - b.count) > limit { return limit + 1 }
        var before: [Int] = [], last = Array(0...b.count)
        for i in 1...max(1, a.count) where !a.isEmpty {
            var row = [i] + Array(repeating: 0, count: b.count)
            for j in 1...max(1, b.count) where !b.isEmpty {
                row[j] = min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { row[j] = min(row[j], before[j - 2] + 1) }
            }
            if (row.min() ?? 0) > limit { return limit + 1 }
            before = last; last = row
        }
        return last[b.count]
    }
}
