import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The word sheet as devices exchange it. Whether a word is on the sheet, whether it is forgotten and which meanings
/// were chosen each carry the time of their last change, and so does the order; the newer one wins.
/// The server (server/merge.js) and the Android app follow the same rules.
struct Journal: Codable, Equatable, Sendable {
    struct Mark: Codable, Equatable, Sendable { var on: Bool, t: Int64 }
    struct Choice: Codable, Equatable, Sendable { var bits: [String], own: String, t: Int64 }
    struct Order: Codable, Equatable, Sendable { var ids: [String] = [], t: Int64 = 0 }
    /// A run of cards, kept whole: the newer state of it wins.
    struct Run: Codable, Equatable, Sendable { var v: Drill, t: Int64 }
    var cards: [String: Mark] = [:], forgot: [String: Mark] = [:], picks: [String: Choice] = [:], order = Order(), drills: [String: Run] = [:]

    init() {}
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        cards = try box.decode([String: Mark].self, forKey: .cards); forgot = try box.decode([String: Mark].self, forKey: .forgot)
        picks = try box.decode([String: Choice].self, forKey: .picks); order = try box.decode(Order.self, forKey: .order)
        drills = try box.decodeIfPresent([String: Run].self, forKey: .drills) ?? [:] // came with version 1.4
    }
    /// The words every copy of the app starts with. At time zero, so any change made anywhere wins over them.
    init(start: [String]) { for card in start { cards[card] = Mark(on: true, t: 0) }; order.ids = start }

    var deck: Deck {
        var placed: Set<String> = []
        let known = order.ids.filter { cards[$0]?.on == true && placed.insert($0).inserted }
        let rest = cards.filter { $0.value.on && !placed.contains($0.key) }.sorted { $0.value.t != $1.value.t ? $0.value.t < $1.value.t : $0.key < $1.key }.map(\.key)
        return Deck(cards: known + rest, forgotten: Set(forgot.lazy.filter { $0.value.on && cards[$0.key]?.on == true }.map(\.key)),
                    picks: picks.mapValues { Pick(bits: Set($0.bits), own: $0.own) }.filter { !$0.value.isEmpty })
    }
    /// The time of the last change in here.
    var latest: Int64 { [cards.values.reduce(0) { max($0, $1.t) }, forgot.values.reduce(0) { max($0, $1.t) }, picks.values.reduce(0) { max($0, $1.t) }, drills.values.reduce(0) { max($0, $1.t) }, order.t].max()! }
    /// Only what changed after that time.
    func since(_ t: Int64) -> Journal {
        var out = Journal()
        out.cards = cards.filter { $0.value.t > t }; out.forgot = forgot.filter { $0.value.t > t }; out.picks = picks.filter { $0.value.t > t }; out.drills = drills.filter { $0.value.t > t }
        if order.t > t { out.order = order }
        return out
    }
    mutating func record(_ drill: Drill, for list: String, now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        if drills[list]?.v != drill { drills[list] = Run(v: drill, t: max(now, latest + 1)) }
    }

    /// Notes what changed on this device. Never earlier than anything seen so far, so a slow clock cannot undo what the user just did.
    mutating func record(_ next: Deck, now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        let was = deck; guard next != was else { return }
        var t = max(now, latest + 1) - 1
        func tick() -> Int64 { t += 1; return t }
        let before = Set(was.cards), after = Set(next.cards)
        for card in next.cards where !before.contains(card) { cards[card] = Mark(on: true, t: tick()) }
        for card in was.cards where !after.contains(card) { cards[card] = Mark(on: false, t: tick()) }
        for card in was.forgotten.symmetricDifference(next.forgotten) { forgot[card] = Mark(on: next.forgotten.contains(card), t: tick()) }
        for card in Set(was.picks.keys).union(next.picks.keys) where was.picks[card] != next.picks[card] {
            let pick = next.picks[card] ?? Pick(); picks[card] = Choice(bits: pick.bits.sorted(), own: pick.own, t: tick())
        }
        if deck.cards != next.cards { order = Order(ids: next.cards, t: tick()) }
    }
    /// Takes in what the server has. At the same time the server's word counts, so every device ends up the same.
    mutating func merge(_ other: Journal) {
        cards.merge(other.cards) { $1.t >= $0.t ? $1 : $0 }
        forgot.merge(other.forgot) { $1.t >= $0.t ? $1 : $0 }
        picks.merge(other.picks) { $1.t >= $0.t ? $1 : $0 }
        drills.merge(other.drills) { $1.t >= $0.t ? $1 : $0 }
        if other.order.t >= order.t, !other.order.ids.isEmpty { order = other.order }
    }
}

/// The journal and where it stands with the account.
struct Ledger: Codable, Equatable, Sendable {
    var journal: Journal
    /// The server's version this device last saw.
    var rev = 0
    /// Whose sheet this is; nil until the first sign-in.
    var owner: String?
    /// Something here is not on the server yet.
    var dirty = true
    /// Changes up to this time are on the server; only later ones are uploaded. Optional, so older files still open.
    var seen: Int64?

    /// What the server answers to every call; no doc means nothing new.
    struct Answer: Decodable, Sendable { var rev: Int, doc: Journal? }
    /// Another account gets a sheet of its own instead of this one's.
    mutating func enter(_ uid: String, start: [String]) {
        if let owner, owner != uid { journal = Journal(start: start) }
        if owner != uid { rev = 0; dirty = true; seen = nil }
        owner = uid
    }
    var news: Journal { journal.since(seen ?? -1) }
    /// `sent`: the last change uploaded with this call, if there was an upload.
    mutating func take(_ answer: Answer, sent: Int64?) {
        if let sent { seen = sent; if sent == journal.latest { dirty = false } }
        if answer.rev < rev { dirty = true; seen = nil } // the server was started afresh
        rev = answer.rev; if let doc = answer.doc { journal.merge(doc) }
    }
}

/// Someone signed in. The password is not kept, only the token the site gave.
struct Account: Codable, Equatable, Sendable { var uid: String, name: String, token: String }

/// The two sites: 手迹 knows the accounts, 词典 keeps the sheets.
struct Site: Sendable {
    enum Failure: Error, Equatable { case signedOut, offline(String), said(String)
        var text: String { switch self { case .signedOut: "登录过期了，重新登录就会接着同步。"; case .offline(let why): why; case .said(let why): why } }
    }
    var accounts = "https://shouji.kkpcenluv.fun", sheets = "https://cidian.kkpcenluv.fun"

    static func plain(_ name: String) -> String { name.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private func call(_ method: String, _ address: String, token: String?, body: Data?) -> URLRequest {
        var call = URLRequest(url: URL(string: address)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        call.httpMethod = method; call.httpShouldHandleCookies = false; call.httpBody = body
        call.setValue("app", forHTTPHeaderField: "x-shouji")
        if let token { call.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if body != nil { call.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        return call
    }
    /// As on the 手迹 site: the password goes through 600,000 rounds first and never leaves the device as typed. The site's own admin password is compared as it is.
    func signIn(_ name: String, _ password: String, derive: (_ password: String, _ salt: String) -> String?) -> URLRequest? {
        let name = Self.plain(name); var body = ["name": name]
        if name == "admin" { body["pass"] = password } else {
            guard let key = derive(password.precomposedStringWithCompatibilityMapping, "shouji|" + name) else { return nil }
            body["key"] = key
        }
        return call("POST", accounts + "/api/login", token: nil, body: try? JSONEncoder().encode(body))
    }
    func signOut(_ account: Account) -> URLRequest { call("POST", accounts + "/api/logout", token: account.token, body: Data("{}".utf8)) }
    /// Uploads when there is something to upload, otherwise asks for news.
    func sync(_ ledger: Ledger, _ account: Account) -> URLRequest {
        ledger.dirty ? call("POST", sheets + "/api/sheet?rev=\(ledger.rev)", token: account.token, body: try? JSONEncoder().encode(ledger.news)) : call("GET", sheets + "/api/sheet?rev=\(ledger.rev)", token: account.token, body: nil)
    }
    private struct Why: Decodable { let error: String }
    static func read<T: Decodable>(_ type: T.Type, _ status: Int, _ data: Data) throws -> T {
        if status == 200, let value = try? JSONDecoder().decode(type, from: data) { return value }
        let why = (try? JSONDecoder().decode(Why.self, from: data))?.error
        if status == 401, type != Account.self { throw Failure.signedOut }
        throw Failure.said(why.map { $0.hasSuffix("。") ? $0 : $0 + "。" } ?? "网站的回应不对，过一会儿再试。")
    }
}
