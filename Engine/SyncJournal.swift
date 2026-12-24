import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 一条改动。删除也留记录；时间晚的为准，所以存储有延迟时不会误删。网页版用同一套规则
struct SyncRecord: Codable {
    var at: Double
    var del: Int?
    var c: String?
    var s: String?
    var v: Int?
    /// 还没传上去
    var pending: Bool?
    var isDeleted: Bool { (del ?? 0) != 0 }
}

/// 网站上的一条
private struct RemoteRecord: Decodable {
    var at: Double?; var del: Int?; var c: String?; var s: String?; var v: Int?
}

/// 存下来的一种字迹
struct SavedHand: Identifiable, Hashable { var id, name: String; var hand: Hand; var touch: Touch?; var made: Double }

/// 字迹的一条记录，字段和网页版一样
struct HandRecord: Codable {
    var at: Double
    var del: Int?, n: String?, a: String?, b: String?, x: Double?, l: String?, k: Double?, p: [String: Double]?, s: [String: Double]?, made: Double?
    var pending: Bool?
    var isDeleted: Bool { (del ?? 0) != 0 }
}

enum SyncKind: String, CaseIterable { case glyphs, off, hands }

struct SyncJournal: Codable {
    private(set) var glyphs: [String: SyncRecord] = [:]
    private(set) var off: [String: SyncRecord] = [:]
    private(set) var hands: [String: HandRecord] = [:]

    init() {}
    /// 旧版本的记录里没有 hands
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        glyphs = try c.decodeIfPresent([String: SyncRecord].self, forKey: .glyphs) ?? [:]
        off = try c.decodeIfPresent([String: SyncRecord].self, forKey: .off) ?? [:]
        hands = try c.decodeIfPresent([String: HandRecord].self, forKey: .hands) ?? [:]
    }

    private subscript(_ k: SyncKind) -> [String: SyncRecord] {
        get { k == .glyphs ? glyphs : off }
        set { if k == .glyphs { glyphs = newValue } else { off = newValue } }
    }
    static var now: Double { (Date().timeIntervalSince1970 * 1000).rounded() }

    mutating func add(_ g: UserGlyph, at: Double = now) {
        let P = g.s.map { p in stride(from: 0, to: p.count - 2, by: 3).map { [p[$0], p[$0 + 1], p[$0 + 2]] } }
        let s = (try? JSONEncoder().encode(P)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        glyphs[g.id] = SyncRecord(at: at, c: g.c, s: s, v: 2, pending: true)
    }
    mutating func remove(_ id: String, at: Double = now) { glyphs[id] = SyncRecord(at: at, del: 1, pending: true) }
    mutating func set(_ id: String, off on: Bool, at: Double = now) { off[id] = SyncRecord(at: at, del: on ? nil : 1, pending: true) }

    mutating func save(_ h: SavedHand, at: Double = now) {
        let t = h.touch.map { ["mess": $0.mess, "tip": $0.tip, "link": $0.link, "bold": $0.bold] }
        hands[h.id] = HandRecord(at: at, n: h.name, a: h.hand.a, b: h.hand.b, x: h.hand.x, l: h.hand.l, k: Double(h.hand.k), p: h.hand.p, s: t, made: h.made, pending: true)
    }
    mutating func removeHand(_ id: String, at: Double = now) { hands[id] = HandRecord(at: at, del: 1, pending: true) }
    /// 按存的先后排
    var savedHands: [SavedHand] {
        hands.filter { !$0.value.isDeleted }.map { id, r in
            var h = Hand(); h.a = r.a ?? h.a; h.b = r.b ?? ""; h.x = r.x ?? 0; h.l = r.l ?? ""; h.k = Int(max(1, min(2_147_483_000, r.k ?? 1))); h.p = r.p ?? [:]
            func t(_ n: String, _ d: Double) -> Double { max(0, min(2, r.s?[n] ?? d)) }
            return SavedHand(id: id, name: String((r.n ?? "").prefix(16)), hand: h, touch: r.s == nil ? nil : Touch(mess: t("mess", 1.1), tip: t("tip", 1.2), link: t("link", 1), bold: t("bold", 0.4)), made: r.made ?? 0)
        }.sorted { ($0.made, $0.id) < ($1.made, $1.id) }
    }

    func pending(_ k: SyncKind) -> [(id: String, at: Double, body: Data)] {
        if k == .hands { return hands.filter { $0.value.pending == true }.compactMap { id, r in
            var q = r; q.pending = nil
            return (try? JSONEncoder().encode(q)).map { (id, r.at, $0) }
        } }
        return self[k].filter { $0.value.pending == true }.compactMap { id, r in
            var q = r; q.pending = nil
            return (try? JSONEncoder().encode(q)).map { (id, r.at, $0) }
        }
    }
    /// 传完以后，如果期间又改过就继续留着
    mutating func confirm(_ k: SyncKind, _ id: String, at: Double) {
        if k == .hands { if hands[id]?.at == at { hands[id]?.pending = nil }; return }
        if self[k][id]?.at == at { self[k][id]?.pending = nil }
    }

    /// 并入网站上的内容
    mutating func merge(_ k: SyncKind, _ data: Data) throws {
        if k == .hands {
            struct Loose: Decodable { let value: HandRecord?; init(from d: Decoder) { value = try? HandRecord(from: d) } }
            struct Doc: Decodable { let id: String; let data: Loose }
            struct List: Decodable { let docs: [Doc] }
            for d in try JSONDecoder().decode(List.self, from: data).docs {
                guard let r = d.data.value else { continue }
                // 网站上已经是这一条了，就不用再传
                if let o = hands[d.id], o.at >= r.at { if o.at == r.at { hands[d.id]?.pending = nil }; continue }
                hands[d.id] = r; hands[d.id]?.pending = nil
            }
            return
        }
        struct Doc: Decodable { let id: String; let data: RemoteRecord }
        struct List: Decodable { let docs: [Doc] }
        var m = self[k]
        for d in try JSONDecoder().decode(List.self, from: data).docs {
            let r = d.data, at = r.at ?? 0
            if let o = m[d.id], o.at >= at { if o.at == at { m[d.id]?.pending = nil }; continue }
            m[d.id] = SyncRecord(at: at, del: r.del, c: r.c, s: r.s, v: r.v)
        }
        self[k] = m
    }

    /// 没登录时攒下的，登录以后归到账号里。先都算还没上传，和网站核对以后（merge）已有的就不传了
    mutating func absorb(_ o: SyncJournal) {
        for (id, r) in o.glyphs where glyphs[id].map({ $0.at < r.at }) ?? !r.isDeleted { var r = r; r.pending = true; glyphs[id] = r }
        for (id, r) in o.off where off[id].map({ $0.at < r.at }) ?? !r.isDeleted { var r = r; r.pending = true; off[id] = r }
        for (id, r) in o.hands where hands[id].map({ $0.at < r.at }) ?? !r.isDeleted { var r = r; r.pending = true; hands[id] = r }
    }
    var waiting: Bool { glyphs.values.contains { $0.pending == true } || off.values.contains { $0.pending == true } || hands.values.contains { $0.pending == true } }
    /// 只数个数，不用把笔画都读出来
    var glyphCount: Int { glyphs.values.reduce(0) { $0 + ($1.isDeleted || $1.c?.isEmpty ?? true ? 0 : 1) } }

    var userGlyphs: [UserGlyph] {
        glyphs.filter { !$0.value.isDeleted }.sorted { ($0.value.at, $0.key) < ($1.value.at, $1.key) }.compactMap { id, r in
            guard let c = r.c, !c.isEmpty, let s = r.s.map({ Data($0.utf8) }) else { return nil }
            let d = JSONDecoder()
            // 早期只存了 x,y，没有轻重
            let P: [[Double]]
            if let a = try? d.decode([[[Double]]].self, from: s) { P = a.map { $0.filter { $0.count == 3 }.flatMap { $0 } } }
            else if let a = try? d.decode([[Double]].self, from: s) { P = a.map { p in stride(from: 0, to: p.count - 1, by: 2).flatMap { [p[$0], p[$0 + 1], 1] } } }
            else { return nil }
            let Q = P.filter { $0.count >= 6 }
            return Q.isEmpty ? nil : UserGlyph(id: id, c: c, s: Q)
        }
    }
    var disabled: Set<String> { Set(off.filter { !$0.value.isDeleted }.keys) }
}

enum SyncFailure: Error, Equatable { case signedOut, busy, server, offline, address, said(String) }

/// 登录好的账号。token 是网站给的令牌，密码不留在手机上
struct Account: Codable, Equatable { var uid, name: String; var admin: Bool; var token: String }

/// 和网站通信
struct SyncServer {
    let root: URL
    init?(address: String, allowPlain: Bool = false) {
        var a = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !a.contains("://") { a = "https://" + a }
        guard let u = URL(string: a), let h = u.host, !h.isEmpty, u.scheme == "https" || allowPlain,
              let r = URL(string: "\(u.scheme!)://\(h)\(u.port.map { ":\($0)" } ?? "")/") else { return nil }
        root = r
    }
    func request(_ method: String, _ path: String, token: String? = nil, body: Data? = nil) -> URLRequest {
        var q = URLRequest(url: URL(string: "api/" + path, relativeTo: root)!.absoluteURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        q.httpMethod = method; q.httpShouldHandleCookies = false
        q.setValue("app", forHTTPHeaderField: "x-shouji")
        if let token { q.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body { q.httpBody = body; q.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        return q
    }
    static func check(_ status: Int, _ body: Data = Data()) throws {
        struct Why: Decodable { let error: String }
        switch status {
        case 200..<300: return
        case 401: throw SyncFailure.signedOut
        case 429, 503: throw SyncFailure.busy
        default: if let w = try? JSONDecoder().decode(Why.self, from: body), w.error.contains(where: { $0 > "\u{2e80}" }) { throw SyncFailure.said(w.error) }; throw SyncFailure.server
        }
    }

    // MARK: 登录、注册
    static func norm(_ name: String) -> String { name.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    /// 和网页一样：密码先算 60 万次再发出去，服务器看不到原文。管理员的密码是网站自己的，直接比对
    func signIn(_ name: String, _ password: String, invite: String? = nil, derive: (_ password: String, _ salt: String) -> String?) -> URLRequest? {
        let n = Self.norm(name)
        var b = ["name": invite == nil ? n : name.trimmingCharacters(in: .whitespacesAndNewlines)]
        if n == "admin", invite == nil { b["pass"] = password } else {
            guard let k = derive(password.precomposedStringWithCompatibilityMapping, "shouji|" + n) else { return nil }
            b["key"] = k
        }
        if let invite { b["code"] = invite }
        return request("POST", invite == nil ? "login" : "register", body: try? JSONEncoder().encode(b))
    }
    static func signedIn(_ status: Int, _ d: Data) throws -> Account {
        struct Why: Decodable { let error: String }
        if status == 200, let a = try? JSONDecoder().decode(Account.self, from: d), a.token.count == 64, a.uid.range(of: "^[A-Za-z0-9_-]{1,64}$", options: .regularExpression) != nil { return a }
        if let w = try? JSONDecoder().decode(Why.self, from: d) { throw SyncFailure.said(w.error) }
        throw status == 503 || status == 429 ? SyncFailure.busy : .server
    }
}
