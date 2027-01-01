import Foundation

/// One run through a list of words, a card at a time, until every one has been passed.
/// A word passed at first sight is done. A forgotten one comes back after a few cards and then has to be passed
/// more than once, the second time after a longer gap, so that it is not merely still ringing in the ear.
struct Drill: Codable, Equatable, Sendable {
    /// Every card of this run, and those still to pass in the order they will come up.
    private(set) var all: [String], left: [String]
    /// How often a forgotten card still has to be passed, and how often it was forgotten.
    private(set) var need: [String: Int] = [:], lapses: [String: Int] = [:]
    /// The card at the front is turned over.
    var shown = false

    init(_ cards: [String]) { var seen: Set<String> = []; all = cards.filter { seen.insert($0).inserted }.shuffled(); left = all }

    var current: String? { left.first }
    var done: Int { all.count - left.count }
    /// Anything worth keeping happened.
    var isFresh: Bool { left.count == all.count && need.isEmpty && !shown }

    mutating func pass() {
        guard let card = left.first else { return }
        left.removeFirst(); shown = false
        let more = (need[card] ?? 1) - 1
        if more > 0 { need[card] = more; put(card, after: more > 1 ? 8 : 14) } else { need[card] = nil }
    }
    mutating func forget() {
        guard let card = left.first else { return }
        left.removeFirst(); shown = false
        lapses[card, default: 0] += 1; need[card] = min(1 + lapses[card]!, 3); put(card, after: 4)
    }
    private mutating func put(_ card: String, after gap: Int) { left.insert(card, at: min(gap, left.count)) }

    /// The list behind the run has changed. Words that are gone leave it; new ones join at the end,
    /// unless the list was dealt out anew: then the run stays what it was when it began.
    mutating func follow(_ now: [String], exists: (String) -> Bool) {
        if !all.allSatisfy(exists) { all.removeAll { !exists($0) }; left.removeAll { !exists($0) }; need = need.filter { exists($0.key) }; lapses = lapses.filter { exists($0.key) } }
        let mine = Set(all), theirs = Set(now)
        if mine.isSubset(of: theirs), mine.count < theirs.count { let more = Drill(now.filter { !mine.contains($0) }); all += more.all; left += more.left }
    }
}

/// What this device remembers of its pages: what was uncovered, and the row each was left at.
struct Places: Codable, Equatable, Sendable {
    private(set) var peeks: [String: Set<String>] = [:]
    var rows: [String: String] = [:]
    func has(_ row: String, in page: String) -> Bool { peeks[page]?.contains(row) ?? false }
    /// Forgets all pages whose names start like this.
    mutating func clear(_ start: String) { peeks = peeks.filter { !$0.key.hasPrefix(start) }; rows = rows.filter { !$0.key.hasPrefix(start) } }
    mutating func flip(_ row: String, in page: String) { if peeks[page, default: []].remove(row) == nil { peeks[page]!.insert(row) }; if peeks[page]!.isEmpty { peeks[page] = nil } }
    /// Covers these rows again, or all of the page.
    mutating func cover(_ page: String, _ some: [String]? = nil) { if let some { peeks[page]?.subtract(some); if peeks[page]?.isEmpty == true { peeks[page] = nil } } else { peeks[page] = nil } }
}
