import Foundation

/// 字迹码：一串能发给别人的文字，和网页版通用
enum HandCode {
    private struct Body: Codable { var n: String?; var a, b: String?; var x: Double?; var l: String?; var k: Double?; var p, s: [String: Double]? }

    static func make(name: String, hand h: Hand, touch t: Touch) -> String {
        let b = Body(n: name, a: h.a, b: h.b, x: h.x, l: h.l, k: Double(h.k), p: h.p, s: ["mess": t.mess, "tip": t.tip, "link": t.link, "bold": t.bold])
        return "手迹·" + ((try? JSONEncoder().encode(b)) ?? Data()).base64EncodedString()
    }
    static func read(_ text: String) -> (name: String, hand: Hand, touch: Touch?)? {
        guard let r = text.range(of: "手迹·[A-Za-z0-9+/=]{20,4000}", options: .regularExpression),
              let d = Data(base64Encoded: String(text[r].dropFirst(3))), let b = try? JSONDecoder().decode(Body.self, from: d) else { return nil }
        var h = Hand()
        h.a = b.a ?? h.a; h.b = b.b ?? ""; h.x = b.x ?? 0; h.l = b.l ?? ""; h.p = b.p ?? [:]
        if let k = b.k, k.isFinite { h.k = Int(max(1, min(2_147_483_000, k))) }
        func v(_ n: String, _ z: Double) -> Double { max(0, min(2, b.s?[n] ?? z)) }
        return (String((b.n ?? "").prefix(16)), h, b.s == nil ? nil : Touch(mess: v("mess", 1.1), tip: v("tip", 1.2), link: v("link", 1), bold: v("bold", 0.4)))
    }
}
