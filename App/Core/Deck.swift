import Foundation

/// All the words being learned, in one order, cut into batches of a hundred.
/// A card is a word of the list ("make") or one of its phrases ("~make up").
struct Deck: Codable, Equatable, Sendable {
    static let size = 100
    private(set) var cards: [String] = []
    var forgotten: Set<String> = []
    /// The meanings chosen for a card; a card that is not here shows the usual ones.
    private(set) var picks: [String: Pick] = [:]

    init() {}
    init(cards: [String], forgotten: Set<String>, picks: [String: Pick]) { self.cards = cards; self.forgotten = forgotten; self.picks = picks }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        cards = try box.decode([String].self, forKey: .cards)
        forgotten = try box.decodeIfPresent(Set<String>.self, forKey: .forgotten) ?? []
        picks = try box.decodeIfPresent([String: Pick].self, forKey: .picks) ?? [:]
    }

    /// Taps one meaning in or out.
    mutating func toggle(_ bit: String, for card: String) {
        var pick = picks[card] ?? Pick()
        if pick.bits.remove(bit) == nil { pick.bits.insert(bit) }
        picks[card] = pick.isEmpty ? nil : pick
    }
    /// The user's own wording, shown after the chosen meanings; as many as wanted. With `old`, that one is changed, or dropped when the text is empty.
    mutating func write(_ text: String, for card: String, over old: String? = nil) {
        var pick = picks[card] ?? Pick(), words = pick.words
        let place = old.flatMap { words.firstIndex(of: $0) }
        if let place { words.remove(at: place) }
        words.insert(contentsOf: Pick.cut(text).filter { !words.contains($0) }, at: place ?? words.count)
        pick.own = words.joined(separator: "；")
        picks[card] = pick.isEmpty ? nil : pick
    }

    var pages: Int { (cards.count + Deck.size - 1) / Deck.size }
    func page(_ index: Int) -> [String] { index >= 0 && index < pages ? Array(cards[index * Deck.size..<min(cards.count, (index + 1) * Deck.size)]) : [] }
    /// The forgotten ones of every batch.
    var weak: [String] { cards.filter(forgotten.contains) }

    /// Adds what is not there yet, at the end; says how many that was.
    @discardableResult mutating func add(_ more: [String]) -> Int {
        var known = Set(cards)
        let fresh = more.filter { known.insert($0).inserted }
        cards += fresh
        return fresh.count
    }
    mutating func remove(_ card: String) { cards.removeAll { $0 == card }; forgotten.remove(card) }
    /// Every word gets a new random place across all batches. Marks stay.
    mutating func shuffle() { cards.shuffle() }

    /// 第一批, 第二批 … 第十二批
    static func name(_ index: Int) -> String {
        let n = index + 1, digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        guard n < 100 else { return "第 \(n) 批" }
        let tens = n / 10, ones = n % 10
        return "第" + (tens > 1 ? digits[tens] : "") + (tens > 0 ? "十" : "") + (ones > 0 || tens == 0 ? digits[ones] : "") + "批"
    }
}

/// What the user wants to learn of a word.
struct Pick: Codable, Hashable, Sendable {
    var bits: Set<String> = [], own = ""
    var isEmpty: Bool { bits.isEmpty && own.isEmpty }
    /// The user's own meanings one by one.
    var words: [String] { Pick.cut(own) }
    static func cut(_ text: String) -> [String] {
        var seen: Set<String> = []
        return text.split { "；;\n".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
/// One meaning small enough to tap: "识别，找出" is two of them.
struct Bit: Hashable, Sendable, Identifiable {
    var part: String, text: String, sense: Int
    var id: String { part + "|" + text }

    /// Cuts at commas, but not inside brackets.
    static func cut(_ text: String) -> [String] {
        var out: [String] = [], now = "", depth = 0
        for character in text {
            if "（(".contains(character) { depth += 1 } else if "）)".contains(character) { depth = max(0, depth - 1) }
            if depth == 0, "，、；,;".contains(character) { out.append(now); now = "" } else { now.append(character) }
        }
        return (out + [now]).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

/// One line of the word sheet.
struct Card: Hashable, Identifiable, Sendable {
    var id: String, title: String, meaning: String, index: Int
    var spoken: String
}

/// What a pasted text contains.
struct Reading: Equatable, Sendable {
    struct Item: Hashable, Sendable, Identifiable {
        var id: String
        /// Picked out of running text and only a basic word: offered, but not chosen by itself.
        var isMinor: Bool
    }
    var found: [Item] = [], unknown: [String] = []
}

extension Entry {
    /// The meanings worth learning, short enough for the sheet: the ones in bold, up to four, or topped up to three with rarer ones.
    /// The sheet itself shows them without their parts of speech.
    func recall(parts: Bool) -> String {
        let plain = g[0].s.filter { $0.phrase == nil }, key = plain.filter(\.isKey)
        let chosen = key.count >= 3 ? Array(key.prefix(4)) : Array((key + plain.filter { !$0.isKey }).prefix(3))
        guard !chosen.isEmpty else { return parts ? brief : self.key.map(\.text).joined(separator: "；") }
        var out = "", part = "", seen: Set<String> = []
        for sense in chosen {
            let text = sense.text.isEmpty ? "（\(sense.context)）" : sense.text
            guard seen.insert((parts ? sense.part : "") + text).inserted else { continue }
            guard parts else { out += (out.isEmpty ? "" : "；") + text; continue }
            if out.isEmpty || sense.part != part { out += (out.isEmpty ? "" : "  ") + (sense.part.isEmpty ? "" : sense.part + " ") + text } else { out += "；" + text }
            part = sense.part
        }
        return out
    }
}

extension Lexicon {
    static func phraseCard(_ phrase: String) -> String { "~" + plain(phrase) }

    /// The word and the number of the meaning a card is mostly about: the first one chosen, or the one that matters most.
    func lead(_ id: String, pick: Pick?) -> (index: Int, number: Int)? {
        let n = pick.flatMap { pick in bits(id).first { pick.bits.contains($0.id) }?.sense }
        if id.hasPrefix("~") {
            guard let uses = phraseUses[String(id.dropFirst())], uses.indices.contains(n ?? 0) else { return nil }; let use = uses[n ?? 0]
            return entries[use.index].senses.firstIndex(of: use.sense).map { (use.index, $0) }
        }
        guard let index = index(of: id) else { return nil }; let all = entries[index].senses, own = all.filter { $0.phrase == nil }, plain = own.isEmpty ? all : own, k = n ?? plain.firstIndex(where: \.isKey) ?? 0
        return plain.indices.contains(k) ? all.firstIndex(of: plain[k]).map { (index, $0) } : nil
    }
    /// Every meaning of a card, in the order of the list.
    func bits(_ id: String) -> [Bit] {
        let senses: [Sense] = id.hasPrefix("~") ? (phraseUses[String(id.dropFirst())] ?? []).map(\.sense) : (index(of: id).map { place in
            let all = entries[place].senses, plain = all.filter { $0.phrase == nil }
            return plain.isEmpty ? all : plain // "conjunction" only lives in "in conjunction with"
        } ?? [])
        var seen: Set<String> = [], out: [Bit] = []
        for (number, sense) in senses.enumerated() {
            let pieces = sense.text.isEmpty ? ["（\(sense.context)）"] : Bit.cut(sense.text)
            for text in pieces { let bit = Bit(part: sense.part, text: text, sense: number); if seen.insert(bit.id).inserted { out.append(bit) } }
        }
        return out
    }
    func card(_ id: String, pick: Pick?) -> Card? {
        guard var card = card(id) else { return nil }
        guard let pick, !pick.isEmpty else { return card }
        var out = "", last: Bit?, seen: Set<String> = []
        for bit in bits(id) where pick.bits.contains(bit.id) && seen.insert(bit.text).inserted {
            if let last { out += bit.sense == last.sense ? "，" : "；" }
            out += bit.text; last = bit
        }
        if !pick.own.isEmpty { out += (out.isEmpty ? "" : "；") + pick.own }
        if !out.isEmpty { card.meaning = out }
        return card
    }

    func card(_ id: String) -> Card? {
        if id.hasPrefix("~") {
            guard let uses = phraseUses[String(id.dropFirst())], let first = uses.first else { return nil }
            var seen: Set<String> = []
            return Card(id: id, title: first.sense.phrase ?? "", meaning: uses.map(\.sense.text).filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(4).joined(separator: "；"), index: first.index, spoken: first.sense.phrase ?? "")
        }
        guard let index = index(of: id) else { return nil }
        return Card(id: id, title: entries[index].word, meaning: entries[index].recall(parts: false), index: index, spoken: entries[index].spoken)
    }

    /// The card for exactly this word or phrase. With `forms`, "adolescents" gives "adolescent" and "took place" gives "take place".
    func match(_ raw: String, forms: Bool) -> String? {
        let text = Lexicon.plain(raw)
        if let index = index(of: raw) ?? exactIndex(text) { return entries[index].word }
        if phraseUses[text] != nil { return "~" + text }
        guard forms else { return nil }
        let words = text.split(separator: " ").map(String.init)
        guard let first = words.first else { return nil }
        for base in bases(first) where base != first {
            if words.count == 1 { if let index = exactIndex(base) { return entries[index].word } }
            else { let changed = ([base] + words.dropFirst()).joined(separator: " "); if phraseUses[changed] != nil { return "~" + changed } }
        }
        return nil
    }

    private static let labels = try! NSRegularExpression(pattern: #"(?<![A-Za-z])(n|v|vt|vi|adj|adv|a|ad|prep|pron|conj|num|aux|int|art|det)\s*\."#, options: .caseInsensitive)

    /// Finds the words in anything pasted: a word per line, numbered lists, "word 意思" notes, or whole sentences.
    func read(_ text: String) -> Reading {
        var reading = Reading(), seen: Set<String> = [], missing: Set<String> = []
        func add(_ card: String, minor: Bool = false) { if seen.insert(card).inserted { reading.found.append(.init(id: card, isMinor: minor)) } }
        func miss(_ word: String) { let word = word.trimmingCharacters(in: CharacterSet(charactersIn: "' -")); if word.count > 1, missing.insert(word.lowercased()).inserted { reading.unknown.append(word) } }
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = String(raw).replacingOccurrences(of: "’", with: "'")
            let whole = line.trimmingCharacters(in: CharacterSet.whitespaces.union(.decimalDigits).union(CharacterSet(charactersIn: ".、)）•·-*○☐")))
            if let card = match(whole, forms: false) { add(card); continue }
            let bare = Lexicon.labels.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: ";")
            for run in bare.split(whereSeparator: { !Lexicon.isWordPart($0) }) {
                let piece = run.trimmingCharacters(in: CharacterSet(charactersIn: " '-"))
                guard !piece.isEmpty else { continue }
                if let card = match(piece, forms: true) { add(card); continue }
                let words = piece.split(separator: " ").map(String.init)
                if words.count == 1 { miss(piece); continue }
                var at = 0
                while at < words.count {
                    var taken = 0
                    for length in stride(from: min(6, words.count - at), to: 1, by: -1) {
                        if let card = match(words[at..<at + length].joined(separator: " "), forms: true), card.hasPrefix("~") || card.contains(" ") { add(card); taken = length; break }
                    }
                    if taken == 0 {
                        taken = 1
                        let word = words[at].hasSuffix("'s") ? String(words[at].dropLast(2)) : words[at]
                        if let card = match(word, forms: true) { add(card, minor: index(of: card).map { entries[$0].isBasic } == true) } else { miss(word) }
                    }
                    at += taken
                }
            }
        }
        return reading
    }
    private static func isWordPart(_ character: Character) -> Bool { ("a"..."z").contains(character) || ("A"..."Z").contains(character) || character == " " || character == "'" || character == "-" || character == "\t" }
}
