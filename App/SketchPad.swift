import Foundation
import JavaScriptCore

/// 画图引擎：和网页版同一份 draw.js，只做计算，把代码变成线条。描线、写字都在自己的引擎里
final class SketchPad: @unchecked Sendable {
    static let shared = SketchPad()
    struct Sample: Identifiable { let name, code: String; var id: String { name } }
    struct Group: Identifiable { let name: String; let samples: [Sample]; var id: String { name } }

    private let lock = NSRecursiveLock()
    private let js: JSContext?
    let groups: [Group]
    /// 发给 AI 的说明
    let guide: String

    private init() {
        let c = JSContext()
        if let u = Bundle.main.url(forResource: "draw", withExtension: "js"), let s = try? String(contentsOf: u, encoding: .utf8) { c?.evaluateScript(s) }
        c?.evaluateScript("function __draw(c,m){return JSON.stringify(SHOUJI_DRAW.draw(c,{measure:m}))}")
        js = c
        let all = c?.evaluateScript("SHOUJI_DRAW.samples")?.toArray() as? [[Any]] ?? []
        groups = all.compactMap { g in
            guard let n = g.first as? String, let L = g.last as? [[String]] else { return nil }
            return Group(name: n, samples: L.map { Sample(name: $0[0], code: $0[1]) })
        }
        guide = c?.evaluateScript("SHOUJI_DRAW.doc")?.toString() ?? ""
    }

    private func ask(_ name: String, _ a: [Any], _ measure: @escaping (String) -> Double) -> JSValue? {
        lock.lock(); defer { lock.unlock() }
        let m: @convention(block) (String) -> Double = { measure($0) }
        guard let js, let f = js.evaluateScript("SHOUJI_DRAW.app.\(name)"), let m = JSValue(object: m, in: js) else { return nil }
        return f.call(withArguments: a + [m])
    }
    /// 图里有哪些部件。接下来的 pick、inside 问的都是这一次的图
    func parts(_ code: String, _ m: @escaping (String) -> Double) -> PartList {
        ask("parts", [code], m)?.toString().flatMap { try? JSONDecoder().decode(PartList.self, from: Data($0.utf8)) } ?? PartList()
    }
    func pick(_ x: Double, _ y: Double, _ slack: Double, _ m: @escaping (String) -> Double) -> Int? { ask("pick", [x, y, slack], m).map { Int($0.toInt32()) }.flatMap { $0 < 0 ? nil : $0 } }
    func inside(_ a: CGPoint, _ b: CGPoint, _ m: @escaping (String) -> Double) -> [Int] { ask("inside", [a.x, a.y, b.x, b.y], m)?.toString().flatMap { try? JSONDecoder().decode([Int].self, from: Data($0.utf8)) } ?? [] }
    struct Edited: Codable { var code: String; var msg: String; var opened: Bool }
    /// 改一处，返回新代码
    func edit(_ code: String, _ op: [String: Any], _ m: @escaping (String) -> Double) -> Edited {
        guard let d = try? JSONSerialization.data(withJSONObject: op), let s = ask("edit", [code, String(decoding: d, as: UTF8.self)], m)?.toString(), let r = try? JSONDecoder().decode(Edited.self, from: Data(s.utf8)) else { return Edited(code: code, msg: "", opened: false) }
        return r
    }
    func fresh(_ kind: String, _ x: Double, _ y: Double) -> String { js?.evaluateScript("SHOUJI_DRAW.fresh")?.call(withArguments: [kind, x, y])?.toString() ?? "" }

    func draw(_ code: String, measure: @escaping (String) -> Double) -> Sketch {
        lock.lock(); defer { lock.unlock() }
        let m: @convention(block) (String) -> Double = { measure($0) }
        guard let js, let f = js.objectForKeyedSubscript("__draw"), let m = JSValue(object: m, in: js),
              let s = f.call(withArguments: [code, m])?.toString(), let r = try? JSONDecoder().decode(Sketch.self, from: Data(s.utf8)) else {
            return Sketch(err: [.init(line: nil, msg: "这段代码没能画出来")])
        }
        return r
    }
}

/// 图里的部件，见 draw.js 的 parts()
struct PartList: Codable { var kind = "code"; var err: [Sketch.Fault] = []; var parts: [Part] = [] }
struct Part: Codable, Identifiable {
    struct Field: Codable { var k, t, label, v: String }
    struct Spot: Codable { var k: Int; var x, y: Double }
    struct Look: Codable { var dash: String?, thick: Int?, col: String?, fill: Bool?, arrow: String? }
    var id: Int, grp: Int, title: String
    var fields: [Field], pts: [Spot], flags: Look?
    var why: String, del: Int, code: String?, loop: Bool, shape: Bool?
}
