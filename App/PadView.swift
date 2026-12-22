import SwiftUI
import UIKit.UIGestureRecognizerSubclass

struct PadQueue: Identifiable {
    let id = UUID(); let chars: [String]
    /// 单独写一个字时，“下一个字”按这个顺序往下走；空的就没有这个按钮
    var order: [String] = []
}

/// 手写板：缺哪个字就写哪个，写一次就够。
/// 要用 fullScreenCover 打开：sheet 会跟着向下的笔画往下滑，把那一笔打断
struct PadView: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let queue: PadQueue
    @State private var at = 0
    @State private var strokes: [[InkPoint]] = []
    @State private var done: String?
    @State private var saves = 0

    @State private var other: String? // 用“下一个字”换过去的字
    private var char: String { other ?? queue.chars[min(at, queue.chars.count - 1)] }
    private var following: String? {
        guard queue.chars.count == 1, queue.order.count > 1 else { return nil }
        return queue.order[((queue.order.firstIndex(of: char) ?? -1) + 1) % queue.order.count]
    }
    private var last: Bool { at >= queue.chars.count - 1 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Pad(char: char, strokes: $strokes)
                    .aspectRatio(1, contentMode: .fit)
                    .background(.white)
                    .sheetEdge(30)
                    .frame(maxWidth: 460)
                // 刚存的字，马上看到它每次都不一样
                HStack(spacing: 4) {
                    if let done { ForEach(0..<6, id: \.self) { InkLabel(text: face(done), em: done == vecMark ? 30 : 38, seed: saves * 41 + $0 * 733) } }
                    else { Text("写慢会粗，写快会细。收笔甩出去就有笔锋。").font(.system(size: 14)).foregroundStyle(Tone.quiet) }
                }
                .frame(height: 56)
                Spacer(minLength: 0)
                GlassGroup {
                    HStack(spacing: 14) {
                        RoundGlassButton(icon: "arrow.uturn.backward", label: "撤销一笔") { _ = strokes.popLast() }
                        Button(action: save) {
                            Text(last ? "存好" : "存好，下一个").font(.system(size: 17, weight: .semibold)).foregroundStyle(Tone.reverse)
                                .frame(width: 160, height: 54).contentShape(Capsule())
                        }
                        .buttonStyle(.plain).glass(Capsule(), solid: true).disabled(strokes.isEmpty).opacity(strokes.isEmpty ? 0.35 : 1)
                        RoundGlassButton(icon: "trash", label: "全部擦掉") { strokes = [] }
                    }
                }
                if let f = following {
                    Button { other = f; strokes = []; done = nil } label: {
                        Text(strokes.isEmpty ? "下一个字：\(named(f))" : "不存，下一个字：\(named(f))").font(.system(size: 16, weight: .medium))
                            .frame(width: 268, height: 48).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).glass(Capsule()).padding(.top, -6)
                }
            }
            .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 14)
            .background(Tone.ground.ignoresSafeArea())
            .navigationTitle(queue.chars.count > 1 ? "\(named(char))　\(at + 1)/\(queue.chars.count)" : named(char))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") }
                if !last { ToolbarItem(placement: .primaryAction) { Button("跳过") { at += 1; strokes = [] } } }
            }
            .sensoryFeedback(.success, trigger: saves)
        }
        .onAppear { if Stage.name == "pad" { strokes = Self.sample } }
    }

    /// 截图检查用的几笔
    private static let sample: [[InkPoint]] = {
        func line(_ p: [(Double, Double)], flick: Bool) -> [InkPoint] {
            var pen = PadPen(), t = 0.0
            pen.begin(p[0].0, p[0].1, time: 0, force: nil)
            for i in 1..<p.count { for j in 1...14 {
                let u = Double(j) / 14; t += 9
                pen.move(p[i - 1].0 + (p[i].0 - p[i - 1].0) * u, p[i - 1].1 + (p[i].1 - p[i - 1].1) * u, time: t, force: nil)
            } }
            return pen.finish(time: t + (flick ? 4 : 120))
        }
        return [line([(0.14, -0.5), (0.5, -0.54), (0.86, -0.58)], flick: false), line([(0.52, -0.82), (0.46, -0.5), (0.34, -0.22), (0.1, 0.02)], flick: true), line([(0.5, -0.5), (0.66, -0.22), (0.95, 0)], flick: true)]
    }()

    private func save() {
        let c = char
        studio.addGlyph(c, strokes: strokes.map { $0.flatMap { [$0.x, $0.y, $0.w].map { ($0 * 1000).rounded() / 1000 } } })
        strokes = []; done = c; saves += 1
        if last { if queue.chars.count > 1 { dismiss() } } else { at += 1 }
    }
}

/// 坐标单位是 em：左边留 0.05，基线在 0.88/1.1 处
private struct Pad: View {
    @Environment(Studio.self) private var studio
    let char: String
    @Binding var strokes: [[InkPoint]]
    @State private var pen = PadPen()

    var body: some View {
        GeometryReader { g in
            let S = g.size.width, u = S / 1.1
            ZStack {
                Canvas { c, _ in
                    var cross = Path()
                    cross.move(to: CGPoint(x: S / 2, y: 20)); cross.addLine(to: CGPoint(x: S / 2, y: S - 20))
                    cross.move(to: CGPoint(x: 20, y: S * 0.472)); cross.addLine(to: CGPoint(x: S - 20, y: S * 0.472))
                    c.stroke(cross, with: .color(.black.opacity(0.12)), style: StrokeStyle(lineWidth: 1, dash: [5, 6]))
                    var base = Path()
                    base.move(to: CGPoint(x: 20, y: S * 0.8)); base.addLine(to: CGPoint(x: S - 20, y: S * 0.8))
                    c.stroke(base, with: .color(.black.opacity(0.3)), lineWidth: 1)
                    if strokes.isEmpty, pen.points.isEmpty {
                        let t = Text(bare(char)).font(.system(size: S * 0.7)).foregroundStyle(.black.opacity(0.07))
                        c.draw(t, at: CGPoint(x: S / 2, y: isHan(char) ? S * 0.485 : S * 0.56))
                    }
                    let q = studio.quill
                    var ink = strokes.map { q.brush($0, start: true, end: true, real: true) }
                    if !pen.points.isEmpty { ink.append(q.brush(pen.draft, start: false, end: false, real: true)) }
                    let b = q.build(ink, steps: 60)
                    c.withCGContext { k in
                        k.translateBy(x: 0.05 * u, y: 0.88 * u); k.scaleBy(x: u, y: u)
                        var s = CGSurface(k, ink: CGColor(gray: 0, alpha: 1))
                        for p in b.polys { s.stroke(p.lines, dx: 0, width: p.width * 0.95) }
                    }
                }
                Touches { t in
                    let x = t.point.x / u - 0.05, y = t.point.y / u - 0.88
                    switch t.phase {
                    case .began: pen.begin(x, y, time: t.time, force: t.force)
                    case .moved: pen.move(x, y, time: t.time, force: t.force)
                    default: let s = pen.finish(time: t.time); if !s.isEmpty { strokes.append(s) }
                    }
                }
                .accessibilityLabel("手写区，写 \(named(char))")
                .accessibilityValue(Stage.name == nil ? "已写 \(strokes.count) 笔" : "\(strokes.count) \((strokes.last?.map(\.y).max() ?? 0) - (strokes.last?.map(\.y).min() ?? 0))")
            }
        }
    }
}

/// 手指一落在写字区就占住手势，外面的下拉、滚动、返回都不能半路把笔画抢走
private final class Claim: UIGestureRecognizer {
    private var down = Set<UITouch>()
    override init(target: Any?, action: Selector?) { super.init(target: target, action: action); cancelsTouchesInView = false; delaysTouchesBegan = false; delaysTouchesEnded = false }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) { down.formUnion(t); if state == .possible { state = .began } }
    override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent) { if state == .began || state == .changed { state = .changed } }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent) { down.subtract(t); if down.isEmpty { state = .ended } }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent) { down.subtract(t); if down.isEmpty { state = .cancelled } }
    override func reset() { down = [] }
    override func canBePrevented(by g: UIGestureRecognizer) -> Bool { false }
    override func shouldBeRequiredToFail(by g: UIGestureRecognizer) -> Bool { true }
}

/// 用 UIKit 收合并触点：快写不会变成折线，也能拿到时间和笔的压力
private struct Touches: UIViewRepresentable {
    struct Sample { let point: CGPoint; let phase: UITouch.Phase; let time: Double; let force: Double? }
    let on: (Sample) -> Void
    func makeUIView(context: Context) -> Catcher { Catcher() }
    func updateUIView(_ v: Catcher, context: Context) { v.on = on }

    final class Catcher: UIView {
        var on: ((Sample) -> Void)?
        override init(frame: CGRect) { super.init(frame: frame); backgroundColor = .clear; isMultipleTouchEnabled = true; addGestureRecognizer(Claim(target: nil, action: nil)) }
        /// 只认一个触点：笔优先，写字时碰到屏幕的手掌不理会
        private var held: UITouch?
        required init?(coder: NSCoder) { fatalError() }
        private func send(_ t: UITouch, _ phase: UITouch.Phase) {
            let force = t.type == .pencil && t.maximumPossibleForce > 0 ? Double(t.force / t.maximumPossibleForce) : nil
            on?(Sample(point: t.preciseLocation(in: self), phase: phase, time: t.timestamp * 1000, force: force))
        }
        override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) {
            guard let p = t.first(where: { $0.type == .pencil }) ?? t.first, held == nil || (p.type == .pencil && held?.type != .pencil) else { return }
            held = p; send(p, .began)
        }
        override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) {
            guard let p = held, t.contains(p) else { return }
            for c in e?.coalescedTouches(for: p) ?? [p] { send(c, .moved) }
        }
        override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { if let p = held, t.contains(p) { held = nil; send(p, .ended) } }
        override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { if let p = held, t.contains(p) { held = nil; send(p, .cancelled) } }
    }
}
