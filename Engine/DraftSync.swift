import Foundation

/// 一份稿子在账号里的样子，三端共用。网页版的格式转换见 doc.js
struct DraftBody: Codable, Equatable {
    var v = 1
    var text = ""
    var name: String?
    var style = Style()
    var edits = Edits()
    /// 毫秒
    var updated = 0.0

    init(text: String, name: String?, style: Style, edits: Edits?, updated: Double) { self.text = text; self.name = name; self.style = style; self.edits = edits ?? Edits(text: text); self.updated = updated }
    // 少了什么就用默认的
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)).flatMap { $0 }.flatMap { $0.isEmpty ? nil : $0 }
        style = (try? c.decode(Style.self, forKey: .style)) ?? Style(); edits = (try? c.decode(Edits.self, forKey: .edits)) ?? Edits(text: text)
        updated = (try? c.decode(Double.self, forKey: .updated)) ?? 0
    }
    /// 内容一样，不管什么时候改的
    func same(_ o: DraftBody) -> Bool { text == o.text && name == o.name && style == o.style && (edits.isEmpty && o.edits.isEmpty || edits == o.edits) }
}

/// 稿子的同步。规则和网页版一样：rev 是账号里的版本号，写的时候说明是照哪一版改的；
/// 对不上就是别的设备也改过，两份都留下，谁的都不丢
@MainActor final class DraftSync {
    struct Entry: Codable, Equatable { var rev = 0, dirty = 0; var gone: Bool?, big: Bool? }
    struct Ledger: Codable, Equatable { var ix: [String: Entry] = [:]; var seen = 0 }
    private(set) var ledger: Ledger { didSet { if ledger != oldValue { save(ledger) } } }

    /// 收发：方法、路径、内容 → 状态码、内容。连不上就抛出 SyncFailure.offline
    var net: (String, String, Data?) async throws -> (Int, Data) = { _, _, _ in throw SyncFailure.offline }
    var body: (String) -> DraftBody? = { _ in nil }
    /// 账号里来的，存到这台设备上
    var put: (String, DraftBody) -> Void = { _, _ in }
    var drop: (String) -> Void = { _ in }
    /// 两边都改过：这边的那份换了个编号
    var split: (_ old: String, _ new: String, _ mine: DraftBody) -> Void = { _, _, _ in }
    var trouble: (String) -> Void = { _ in }
    private let save: (Ledger) -> Void
    private var again = false

    init(_ l: Ledger = Ledger(), save: @escaping (Ledger) -> Void = { _ in }) { ledger = l; self.save = save }
    var waiting: Int { ledger.ix.values.filter { $0.dirty > 0 || $0.gone == true }.count }
    func isWaiting(_ id: String) -> Bool { (ledger.ix[id]?.dirty ?? 0) > 0 }

    // MARK: 本机的改动
    func touch(_ id: String) { var e = ledger.ix[id] ?? Entry(); e.dirty += 1; e.big = nil; e.gone = nil; ledger.ix[id] = e }
    func remove(_ id: String) {
        guard var e = ledger.ix[id] else { return }
        if e.rev == 0 { ledger.ix[id] = nil } else { e.gone = true; e.dirty = 0; ledger.ix[id] = e }
    }

    // MARK: 传
    private struct Remote: Decodable {
        let id: String; let rev: Int; let data: DraftBody?; let odd: Bool
        enum K: String, CodingKey { case id, rev, data }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self); id = try c.decode(String.self, forKey: .id); rev = try c.decode(Int.self, forKey: .rev)
            let none = (try? c.decodeNil(forKey: .data)) ?? true; data = none ? nil : try? c.decode(DraftBody.self, forKey: .data); odd = !none && data == nil
        }
    }
    private static let out: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return e }()

    private func push(_ id: String, again retry: Bool = false) async throws {
        guard let e = ledger.ix[id], e.big != true else { return }
        let gone = e.gone == true, sent = e.dirty, mine = gone ? nil : body(id)
        if !gone, mine == nil { ledger.ix[id] = nil; return }
        let (status, d) = try await net(gone ? "DELETE" : "PUT", "drafts/\(id)?base=\(e.rev)", try mine.map(Self.out.encode))
        guard var now = ledger.ix[id] else { return }
        if status == 200 {
            struct Ok: Decodable { let rev: Int }
            guard let r = try? JSONDecoder().decode(Ok.self, from: d) else { throw SyncFailure.server }
            if now.gone == true, gone { ledger.ix[id] = nil; return }
            now.rev = r.rev; if now.dirty == sent { now.dirty = 0 } else { again = true }
            ledger.ix[id] = now; return
        }
        if status == 413 || status == 507 {
            struct Why: Decodable { let error: String }
            now.big = true; ledger.ix[id] = now; trouble((try? JSONDecoder().decode(Why.self, from: d))?.error ?? "这份稿子没能存进账号"); return
        }
        struct Clash: Decodable { let doc: Remote }
        guard status == 409, let o = try? JSONDecoder().decode(Clash.self, from: d).doc, !o.odd else { try SyncServer.check(status, d); throw SyncFailure.server }
        if now.gone == true {
            if let r = o.data { now.gone = nil; now.rev = o.rev; now.dirty = 0; ledger.ix[id] = now; put(id, r) } else { ledger.ix[id] = nil }
            return
        }
        // 别处删了，这边又改过：留下这边的
        guard let theirs = o.data else { now.rev = o.rev; ledger.ix[id] = now; if !retry { try await push(id, again: true) }; return }
        guard let current = body(id) else { return }
        if current.same(theirs) { now.rev = o.rev; if now.dirty == sent { now.dirty = 0 }; ledger.ix[id] = now; return }
        let new = UUID().uuidString.lowercased()
        var copy = current; copy.name = String(((current.name ?? Self.firstLine(current.text)) + " 另一份").prefix(40))
        ledger.ix[new] = Entry(rev: 0, dirty: 1); now.rev = o.rev; now.dirty = 0; ledger.ix[id] = now
        split(id, new, copy); put(id, theirs)
        try await push(new)
    }
    private func take(_ x: Remote) {
        if x.odd { return } // 以后的新格式，这个版本读不懂：不动它
        let e = ledger.ix[x.id]
        if let e { if e.rev >= x.rev { return }; if e.dirty > 0 || e.gone == true { again = true; return } }
        guard let b = x.data else { if e != nil { ledger.ix[x.id] = nil; drop(x.id) }; return }
        ledger.ix[x.id] = Entry(rev: x.rev, dirty: 0); put(x.id, b)
    }
    func run() async throws {
        var n = 0
        repeat {
            again = false; n += 1
            for id in ledger.ix.filter({ $0.value.dirty > 0 || $0.value.gone == true }).keys.sorted() { try await push(id) }
            var more = true
            while more {
                struct List: Decodable { let docs: [Remote]; let rev: Int; let more: Bool }
                let (status, d) = try await net("GET", "drafts?since=\(ledger.seen)", nil)
                try SyncServer.check(status, d)
                guard let l = try? JSONDecoder().decode(List.self, from: d) else { throw SyncFailure.server }
                l.docs.forEach(take); ledger.seen = l.rev; more = l.more
            }
        } while again && n < 5
    }
    /// 标题：第一行字。图的代码整段跳过，只有图没有字就叫“一幅图”
    nonisolated static func firstLine(_ text: String) -> String {
        var end = "", any = false
        for l in text.split(whereSeparator: \.isNewline) {
            let t = l.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "$", with: "")
            if t.isEmpty { continue }
            any = true
            if !end.isEmpty { if end == "@" ? t == "@end" || t == "@完" : t.hasSuffix(end) { end = "" }; continue }
            if t.hasPrefix("<svg") { if !t.hasSuffix("</svg>") { end = "</svg>" } }
            else if ["```mermaid", "```svg", "```draw", "```xml"].contains(t) { end = "```" }
            else if t.hasPrefix("@draw") || t.hasPrefix("@画图") { end = "@" }
            else if !t.hasPrefix("@"), !t.hasPrefix("`"), !t.hasPrefix("<") { return String(t.prefix(24)) }
        }
        return any ? "一幅图" : "空白页"
    }
}
