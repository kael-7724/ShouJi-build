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
                if let o = hands[d.id], o.at >= r.at { continue }
                hands[d.id] = r
            }
            return
        }
        struct Doc: Decodable { let id: String; let data: RemoteRecord }
        struct List: Decodable { let docs: [Doc] }
        for d in try JSONDecoder().decode(List.self, from: data).docs {
            let r = d.data, at = r.at ?? 0
            if let o = self[k][d.id], o.at >= at { continue }
            self[k][d.id] = SyncRecord(at: at, del: r.del, c: r.c, s: r.s, v: r.v)
        }
    }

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

enum SyncFailure: Error { case password, busy, server, offline, address }

/// 和网站通信
struct SyncServer {
    let root: URL
    private let auth: String

    init?(address: String, password: String, allowPlain: Bool = false) {
        var a = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !a.contains("://") { a = "https://" + a }
        guard let u = URL(string: a), let h = u.host, !h.isEmpty, u.scheme == "https" || allowPlain,
              let r = URL(string: "\(u.scheme!)://\(h)\(u.port.map { ":\($0)" } ?? "")/") else { return nil }
        root = r
        auth = "Basic " + Data("me:\(password)".utf8).base64EncodedString()
    }
    func request(_ path: String, put body: Data? = nil) -> URLRequest {
        var q = URLRequest(url: root.appendingPathComponent("api/" + path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        q.setValue(auth, forHTTPHeaderField: "Authorization")
        if let body { q.httpMethod = "PUT"; q.httpBody = body; q.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        return q
    }
    static func check(_ status: Int) throws {
        switch status {
        case 200..<300: return
        case 401: throw SyncFailure.password
        case 429, 503: throw SyncFailure.busy
        default: throw SyncFailure.server
        }
    }
}
