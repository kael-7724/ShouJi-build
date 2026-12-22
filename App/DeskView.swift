import SwiftUI

/// 改版面：在纸上直接选中挪动、写字、擦掉。两指捏合放大缩小，两指拖动平移
struct DeskView: View {
    enum Tool { case select, pen, rubber, text }
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let draft: Draft
    let done: (Edits, String) -> Void

    @State private var desk: Desk?
    @State private var tool = Tool.select
    @State private var width = 1.3
    @State private var color = ""
    @State private var rubber = 9.0
    @State private var zoom = 1.0
    @State private var reset = 0
    /// 内容变了就加一，让工具条和纸面都刷新
    @State private var tick = 0
    @State private var sure = false
    /// 改里面的图以后，原文也会变
    @State private var text = ""
    @State private var drawing: FigureSource?
    @State private var writing: Int?
    @State private var words = ""
    @State private var fontScale = 1.0
    @FocusState private var typing: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            Tone.ground.ignoresSafeArea()
            if let desk {
                Stagehand(desk: desk, tool: tool, width: width, color: color, rubber: rubber, scale: fontScale, tick: $tick, zoom: $zoom, reset: reset, watch: writing) { open($0) }.ignoresSafeArea()
                    .accessibilityElement().accessibilityLabel("纸面").accessibilityValue("选中 \(desk.selected.count) 挪动 \(desk.edits.pin.count) 擦 \(desk.edits.cut.count) 笔画 \(desk.edits.ink.count) 文字 \(desk.edits.box.count) 缩放 \(Int((zoom * 100).rounded()))")
            } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            if writing != nil { entry.padding(.horizontal, 12).padding(.bottom, 8) } else { VStack(spacing: 10) { asking; options; bar }.padding(.bottom, 8) }
        }
        .overlay(alignment: .topTrailing) {
            if abs(zoom - 1) > 0.02 {
                Button("\(Int((zoom * 100).rounded()))%") { reset += 1 }.font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(Tone.ink).padding(.horizontal, 14).frame(height: 40)
                    .buttonStyle(.plain).glass(Capsule()).padding(.trailing, 16).padding(.top, 6).accessibilityHint("回到原来大小")
            }
        }
        .task {
            guard desk == nil else { return }
            text = draft.text
            await lay(draft.edits ?? Edits())
            #if DEBUG
            if Stage.name == "desk", let d = desk, let f = d.patches.last(where: { $0.row == 4 && !$0.f.isEmpty }) {
                d.write(0, (0..<70).map { InkPoint(x: 420 + Double($0) * 3, y: 760 + sin(Double($0) / 5) * 16, w: 1.2) }, width: 1.6, color: "")
                let i = d.addNote(0, 90, 830, scale: 1, color: ""); d.setNote(i, "插入的文字，$E=mc^2$ 也行。"); d.closeNote(i); d.clear(); d.tap(0, f.x0 + (f.x1 - f.x0) * 0.4, f.y0 + 10, slack: 9); tick += 1
            }
            #endif
        }
        .statusBarHidden()
        .fullScreenCover(item: $drawing) { f in
            FigureSheet(style: draft.style, source: f) { s in
                let e = desk?.edits ?? Edits()
                text = s.replaced(in: text)
                Task { await lay(e); tick += 1 }
            }
        }
    }
    private func lay(_ edits: Edits) async {
        var e = edits; e.follow(text)
        let m = await studio.press.plain(text, draft.style, e)
        studio.bench.style = draft.style
        desk = Desk(m, style: draft.style, edits: e, writer: studio.bench)
    }

    // MARK: 文本框
    private func open(_ i: Int) { guard let d = desk else { return }; d.openNote(i); words = d.edits.box[i].t; writing = i; typing = true; tick += 1 }
    private var entry: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("写点什么，公式用 $ 包起来", text: $words, axis: .vertical).lineLimit(1...5).font(.system(size: 17)).focused($typing).padding(.leading, 8).padding(.vertical, 10).accessibilityLabel("文本框里的字")
                .onChange(of: words) { _, t in if let i = writing { desk?.setNote(i, t); tick += 1 } }
            Button { typing = false; if let i = writing { desk?.closeNote(i) }; writing = nil; tool = .select; tick += 1 } label: { Text("好了").font(.system(size: 16, weight: .semibold)).foregroundStyle(Tone.onSolid).padding(.horizontal, 18).frame(height: 44).background(Tone.solid, in: Capsule()) }.buttonStyle(.plain)
        }
        .padding(10).glass(RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: false)
        .onAppear { typing = true }
    }
    // MARK: 空位
    @ViewBuilder private var asking: some View {
        let _ = tick
        if let d = desk, let g = d.gap {
            HStack(spacing: 6) {
                Text(g.title).padding(.trailing, 6)
                Button { d.fill(); tick += 1 } label: { Text(g.yes).foregroundStyle(Tone.onSolid).padding(.horizontal, 15).frame(height: 40).background(Tone.solid, in: Capsule()) }
                Button { d.keep(); tick += 1 } label: { Text(g.no).padding(.horizontal, 10).frame(height: 40).contentShape(Rectangle()) }
            }
            .font(.system(size: 15, weight: .medium)).foregroundStyle(Tone.ink).buttonStyle(.plain).lineLimit(1).minimumScaleFactor(0.8).padding(.leading, 18).padding(.trailing, 7).padding(.vertical, 6).glass(Capsule(), interactive: false).padding(.horizontal, 10)
        }
    }

    @ViewBuilder private var options: some View {
        let _ = tick
        HStack(spacing: 12) {
            switch tool {
            case .select:
                if let d = desk, !d.selected.isEmpty {
                    if let r = d.figureRow { Button("改里面") { drawing = FigureSource.at(r, in: text) } }
                    if let i = d.note { Button("改字") { open(i) } }
                    if d.fillable { Button("补上空位") { d.fillSelected(); tick += 1 } }
                    Button("删掉") { d.remove(); tick += 1 }
                    if d.touched { Button("还原") { d.restore(); tick += 1 } }
                } else { Text(desk?.multi == true ? "点谁加谁，再点取消" : "点一下或框住，然后拖走") }
                if let d = desk { Button { d.multi.toggle(); tick += 1 } label: { Text("多选").foregroundStyle(d.multi ? Tone.onSolid : Tone.ink).padding(.horizontal, 12).frame(height: 32).background(d.multi ? Tone.solid : Color.primary.opacity(0.07), in: Capsule()) }.accessibilityAddTraits(d.multi ? .isSelected : []) }
            case .pen, .text:
                if tool == .text { Text("点要写的地方") }
                ForEach(["", "c8322b", "2456c4"], id: \.self) { c in
                    Button { color = c } label: { Circle().fill(Color(uiColor: UIColor(hex: c.isEmpty ? draft.style.ink : c))).frame(width: 22, height: 22).overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 0.7)).padding(4).overlay(Circle().stroke(Tone.ink, lineWidth: color == c ? 2 : 0)) }
                        .accessibilityLabel(c.isEmpty ? "跟正文一样" : c == "c8322b" ? "红色" : "蓝色").accessibilityAddTraits(color == c ? .isSelected : [])
                }
                if tool == .text { Slider(value: $fontScale, in: 0.5...2.5).frame(width: 80).accessibilityLabel("字的大小") } else { Slider(value: $width, in: 0.6...3.2).frame(width: 110).accessibilityLabel("笔的粗细") }
            case .rubber:
                Text("大小"); Slider(value: $rubber, in: 2.5...34).frame(width: 130).accessibilityLabel("橡皮大小")
            }
            if let d = desk, !d.edits.isEmpty, d.selected.isEmpty, tool != .text {
                Button(sure ? "再点一下" : "全部还原") { if sure { d.restoreAll(); tick += 1; sure = false } else { sure = true; Task { try? await Task.sleep(for: .seconds(2.6)); sure = false } } }
            }
        }
        .font(.system(size: 14, weight: .medium)).foregroundStyle(Tone.ink).tint(Tone.ink).buttonStyle(.plain).lineLimit(1).fixedSize().padding(.horizontal, 18).frame(minHeight: 46).glass(Capsule(), interactive: false)
    }

    private var bar: some View {
        let _ = tick
        return HStack(spacing: 2) {
            tab(.select, "selection.pin.in.out", "选中"); tab(.pen, "pencil", "写字"); tab(.rubber, "eraser", "橡皮"); tab(.text, "", "文字")
            Rectangle().fill(Tone.hairline).frame(width: 1, height: 26).padding(.horizontal, 4)
            key("arrow.uturn.backward", "撤销", desk?.canUndo ?? false) { desk?.undo(); tick += 1 }
            key("arrow.uturn.forward", "重做", desk?.canRedo ?? false) { desk?.redo(); tick += 1 }
            Button(action: finish) { Text("完成").font(.system(size: 16, weight: .semibold)).foregroundStyle(Tone.onSolid).padding(.horizontal, 18).frame(height: 48).background(Tone.solid, in: Capsule()) }.buttonStyle(.plain).padding(.leading, 5)
        }
        .padding(6).glass(Capsule(), interactive: false)
    }
    private func tab(_ t: Tool, _ icon: String, _ name: String) -> some View {
        Button { tool = t; if t != .select { desk?.clear() }; tick += 1 } label: {
            // “字”不用系统图标：textformat 在中文系统里会变成“格式”两个字
            Group { if icon.isEmpty { Text("字") } else { Image(systemName: icon) } }.font(.system(size: 18, weight: .medium)).foregroundStyle(tool == t ? Tone.onSolid : Tone.ink).frame(width: 45, height: 48).background(tool == t ? Tone.solid : .clear, in: Circle()).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(tool == t ? .isSelected : [])
    }
    private func key(_ icon: String, _ name: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(Tone.ink).frame(width: 38, height: 48).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.3).accessibilityLabel(name)
    }
    private func finish() { if let d = desk { done(d.edits, text) }; dismiss() }
}

private struct Stagehand: UIViewRepresentable {
    let desk: Desk
    let tool: DeskView.Tool
    let width: Double, color: String, rubber: Double, scale: Double
    @Binding var tick: Int
    @Binding var zoom: Double
    let reset: Int
    let watch: Int?
    let wrote: (Int) -> Void
    func makeUIView(context: Context) -> StageView { StageView(desk) }
    func updateUIView(_ v: StageView, context: Context) {
        if v.desk !== desk { v.desk = desk; v.tick = -1; v.forget() }
        v.scale = scale; v.wrote = wrote; v.tool = tool; v.width = width; v.color = color; v.rubber = rubber
        v.changed = { tick += 1 }
        v.zoomed = { z in DispatchQueue.main.async { if abs(zoom - z) > 0.004 { zoom = z } } }
        if v.reset != reset { v.reset = reset; v.backToFit() }
        if v.tick != tick { v.tick = tick; v.refresh() }
        v.watch(watch)
    }
}

/// 一页纸：只重画碰到的那一条
private final class SheetView: UIView {
    var page = Page(); var style = Style()
    override class var layerClass: AnyClass { CALayer.self }
    override init(frame: CGRect) { super.init(frame: frame); isOpaque = true; backgroundColor = .white; isUserInteractionEnabled = false; contentMode = .redraw }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let k = bounds.width / Page.width
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(rect)
        c.scaleBy(x: k, y: k)
        var s = CGSurface(c, ink: UIColor(hex: style.ink).cgColor)
        Ink.paper(style, on: &s)
        Ink.draw(page, style: style, number: nil, flagMissing: true, band: Double(rect.minY / k)...Double(rect.maxY / k), on: &s)
    }
}

final class StageView: UIView, UIScrollViewDelegate {
    var tool = DeskView.Tool.select { didSet { if tool != oldValue { top.setNeedsDisplay() } } }
    var width = 1.3, color = "", rubber = 9.0, tick = 0, reset = 0, scale = 1.0
    var wrote: ((Int) -> Void)?
    var changed: (() -> Void)?, zoomed: ((Double) -> Void)?
    fileprivate(set) var desk: Desk
    private let scroll = UIScrollView(), board = Board(), top = Overlay()
    private var sheets: [SheetView] = []
    private var size = CGSize.zero, shown: [Int] = []
    private let gap = 18.0, side = 14.0

    init(_ d: Desk) {
        desk = d
        super.init(frame: .zero)
        scroll.delegate = self; scroll.minimumZoomScale = 0.6; scroll.maximumZoomScale = 6
        scroll.showsVerticalScrollIndicator = false; scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never; scroll.delaysContentTouches = false
        scroll.panGestureRecognizer.minimumNumberOfTouches = 2 // 一个手指留给写字和拖动
        board.isMultipleTouchEnabled = true; board.stage = self
        top.isUserInteractionEnabled = false; top.backgroundColor = .clear; top.stage = self; top.contentMode = .redraw
        addSubview(scroll); scroll.addSubview(board); addSubview(top)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size == size || bounds.width < 10 { return }
        size = bounds.size
        scroll.zoomScale = 1; scroll.frame = bounds; top.frame = bounds
        refresh()
        scroll.contentInset = UIEdgeInsets(top: safeAreaInsets.top + 12, left: 0, bottom: safeAreaInsets.bottom + 140, right: 0)
        scroll.contentOffset = CGPoint(x: 0, y: -scroll.contentInset.top)
    }
    private var sheetSize: CGSize { let w = size.width - side * 2; return CGSize(width: w, height: w * Page.height / Page.width) }
    func refresh(band: (Int, ClosedRange<Double>)? = nil) {
        guard size.width > 10 else { return }
        let P = desk.pages, s = sheetSize
        while sheets.count < P.count { let v = SheetView(frame: .zero); v.layer.cornerRadius = 10; v.layer.masksToBounds = true; board.addSubview(v); sheets.append(v) }
        while sheets.count > P.count { sheets.removeLast().removeFromSuperview() }
        for (i, v) in sheets.enumerated() {
            v.frame = CGRect(x: side, y: Double(i) * (s.height + gap), width: s.width, height: s.height); v.style = desk.style
            let p = carry != nil && desk.frame?.page == i ? desk.without(i) : P[i], sign = p.signature
            if i >= shown.count { shown.append(0) }
            v.page = p
            if shown[i] != sign || carry != nil { shown[i] = sign; if let b = band, b.0 == i { let k = s.width / Page.width; v.setNeedsDisplay(CGRect(x: 0, y: b.1.lowerBound * k, width: s.width, height: (b.1.upperBound - b.1.lowerBound) * k)) } else if band == nil { v.setNeedsDisplay() } else { v.setNeedsDisplay() } }
        }
        shown = Array(shown.prefix(P.count))
        let h = Double(P.count) * (s.height + gap) - gap
        if scroll.zoomScale == 1 || board.bounds.height != h {
            let z = scroll.zoomScale
            board.bounds = CGRect(x: 0, y: 0, width: size.width, height: h); board.frame.origin = .zero
            scroll.contentSize = CGSize(width: size.width * z, height: h * z)
        }
        top.setNeedsDisplay()
    }

    // 放大缩小
    func viewForZooming(in s: UIScrollView) -> UIView? { board }
    func scrollViewDidZoom(_ s: UIScrollView) {
        let dx = max(0, (s.bounds.width - s.contentSize.width) / 2)
        s.contentInset.left = dx; s.contentInset.right = dx
        zoomed?(s.zoomScale); top.setNeedsDisplay()
    }
    func scrollViewDidScroll(_ s: UIScrollView) { top.setNeedsDisplay() }
    func scrollViewDidEndZooming(_ s: UIScrollView, with v: UIView?, atScale z: CGFloat) { crisp() }
    func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate d: Bool) { if !d { crisp() } }
    func scrollViewDidEndDecelerating(_ s: UIScrollView) { crisp() }
    func backToFit() { scroll.setZoomScale(1, animated: true); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.crisp() } }
    /// 眼前的页按放大后的大小重画，别的退回普通清晰度，省内存
    private func crisp() {
        let base = window?.screen.scale ?? 3, see = scroll.bounds.insetBy(dx: 0, dy: -120)
        for v in sheets {
            let on = see.intersects(board.convert(v.frame, to: scroll)), k = on ? min(base * max(1, scroll.zoomScale), 9) : base
            if abs(v.contentScaleFactor - k) > 0.3 { v.contentScaleFactor = k; v.setNeedsDisplay() }
        }
    }

    // 坐标：屏幕 → 第几页、页面单位
    fileprivate func spot(_ p: CGPoint, page: Int? = nil) -> (page: Int, x: Double, y: Double)? {
        let s = sheetSize, k = Page.width / s.width
        let i = page ?? sheets.firstIndex { $0.frame.insetBy(dx: -side, dy: -gap / 2).contains(p) }
        guard let i, i < sheets.count else { return nil }
        let f = sheets[i].frame
        return (i, (p.x - f.minX) * k, (p.y - f.minY) * k)
    }
    private var unit: Double { sheetSize.width / Page.width * scroll.zoomScale }   // 一个页面单位在屏幕上多大
    private var eraser: Double { rubber * 2 / scroll.zoomScale }

    // 手势
    fileprivate struct Carry { var dx = 0.0, dy = 0.0, s = 1.0 }
    fileprivate var carry: Carry?
    private enum Act { case none, box(Int, (Double, Double), (Double, Double)), drag(grow: Bool, from: CGPoint, at: (Double, Double), page: Int), pen(Int), rub(Int, (Double, Double), Double) }
    fileprivate func forget() { shown = []; card = nil }
    private var hold: Timer?
    /// 长按：进入多选，把按住的这一块加进来
    private func press(_ q: (page: Int, x: Double, y: Double)) {
        hold?.invalidate()
        hold = Timer.scheduledTimer(withTimeInterval: 0.43, repeats: false) { [weak self] _ in
            guard let self, carry == nil, !desk.multi else { return }
            if case .box(_, let a, let b) = act, a != b { return }
            if case .none = act { return }
            act = .none; desk.multi = true
            let was = desk.selected
            desk.tap(q.page, q.x, q.y, slack: 16 / unit)
            if desk.selected.count < was.count { desk.tap(q.page, q.x, q.y, slack: 16 / unit) }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            refresh(); changed?()
        }
    }
    private var act = Act.none, pen = PadPen(), start = CGPoint.zero
    fileprivate func began(_ p: CGPoint, _ t: UITouch) {
        guard let q = spot(p) else { return }
        start = t.location(in: self)
        switch tool {
        case .pen: pen = PadPen(); pen.reach = 29 * unit / 100; act = .pen(q.page); pen.begin(q.x / 29, q.y / 29, time: t.timestamp * 1000, force: force(t))
        case .rubber: desk.eraseBegan(); act = .rub(q.page, (q.x, q.y), t.timestamp); rub(q.page, [(q.x, q.y)])
        case .text:
            act = .none
            if let b = desk.hit(q.page, q.x, q.y, slack: 6), let i = b.note { wrote?(i) } else { wrote?(desk.addNote(q.page, q.x, q.y, scale: scale, color: color)) }
            return
        case .select:
            desk.keep(); press(q)
            if let f = desk.frame, f.page == q.page {
                let o = max(9, 14 / unit), on = desk.chosen.contains { q.x > $0.x0 - o && q.x < $0.x1 + o && q.y > $0.y0 - o && q.y < $0.y1 + o } || !desk.multi && desk.chosen.count > 1 && f.has(q.x, q.y) // 点得中的地方就拖得动；选了几块时，中间的空隙也行
                let near = hypot(q.x - f.x1 - 11 / unit, q.y - f.y1 - 11 / unit) * unit, grow = near < 26 && !(on && near > 14)
                if grow || on { act = .drag(grow: grow, from: p, at: (q.x, q.y), page: q.page); return }
            }
            act = .box(q.page, (q.x, q.y), (q.x, q.y))
        }
        top.setNeedsDisplay()
    }
    private func force(_ t: UITouch) -> Double? { t.type == .pencil && t.maximumPossibleForce > 0 ? Double(t.force / t.maximumPossibleForce) : nil }
    private func rub(_ page: Int, _ P: [(Double, Double)]) {
        let r = eraser, y = P.map(\.1)
        desk.erase(page, P, radius: r)
        refresh(band: (page, (y.min()! - r - 45)...(y.max()! + r + 45)))
    }
    fileprivate func moved(_ p: CGPoint, _ t: UITouch, _ all: [(CGPoint, UITouch)]) {
        let far = hypot(t.location(in: self).x - start.x, t.location(in: self).y - start.y)
        if far > 9 { hold?.invalidate() }
        switch act {
        case .none: return
        case .pen(let i): for (c, u) in all { if let q = spot(c, page: i) { pen.move(q.x / 29, q.y / 29, time: u.timestamp * 1000, force: force(u)) } }
        case .rub(let i, let a, let t0):
            guard let q = spot(p, page: i) else { return }
            let d = hypot(q.x - a.0, q.y - a.1), st = max(0.3, eraser * 0.3)
            if d < st { return }
            let n = Int((d / st).rounded(.up))
            rub(i, (1...n).map { let u = Double($0) / Double(n); return (a.0 + (q.x - a.0) * u, a.1 + (q.y - a.1) * u) })
            act = .rub(i, (q.x, q.y), t0)
        case .box(let i, let a, _): if far > 6, let q = spot(p, page: i) { act = .box(i, a, (q.x, q.y)) }
        case .drag(let grow, _, let a, let i):
            guard let q = spot(p, page: i), let f = desk.frame else { return }
            if carry == nil { if far < 5 { return }; desk.grab(); carry = Carry(); refresh() }
            if grow { let w = f.x1 - f.x0 + 14, h = f.y1 - f.y0 + 14; carry!.s = max(0.25, min(5, ((q.x - f.x0 + 7) * w + (q.y - f.y0 + 7) * h) / (w * w + h * h))) } else { carry!.dx = q.x - a.0; carry!.dy = q.y - a.1 }
        }
        top.setNeedsDisplay()
    }
    fileprivate func ended(_ p: CGPoint, _ t: UITouch) {
        let a = act; act = .none; hold?.invalidate()
        switch a {
        case .none: return
        case .pen(let i):
            let s = pen.finish(time: t.timestamp * 1000); pen = PadPen()
            if !s.isEmpty { desk.write(i, s.map { InkPoint(x: $0.x * 29, y: $0.y * 29, w: $0.w) }, width: width, color: color) }
        case .rub: desk.eraseEnded()
        case .box(let i, let a, let b):
            if hypot(a.0 - b.0, a.1 - b.1) * unit > 6 { desk.box(i, a.0, a.1, b.0, b.1) } else { desk.tap(i, a.0, a.1, slack: 16 / unit) }
        case .drag(let grow, _, let at, let i):
            if carry == nil { if !grow { desk.tap(i, at.0, at.1, slack: 16 / unit) } } else if let c = carry {
                carry = nil; shown = []
                var dy = c.dy, to = i
                if !grow, let q = spot(p), q.page != i { dy += (sheets[i].frame.minY - sheets[q.page].frame.minY) * Page.width / sheetSize.width; to = q.page }
                desk.move(c.dx, dy, scale: c.s, to: to)
            }
        }
        refresh(); changed?()
    }
    /// 第二个手指落下来，是要缩放：刚才那一下不算
    fileprivate func cancelled() {
        if case .rub = act { desk.eraseCancelled() }
        hold?.invalidate(); if carry != nil { desk.ungrab() }
        act = .none; carry = nil; pen = PadPen(); shown = []
        refresh(); changed?()
    }

    // 选中的笔画剪成一张贴纸，拖动时只挪它，不重画
    private var card: (key: String, image: UIImage, size: CGSize, pad: Double)?
    private func sticker(_ k: Double) -> (key: String, image: UIImage, size: CGSize, pad: Double)? {
        guard let f = desk.frame else { return nil }
        let key = desk.selected.sorted().joined(separator: ",") + "|\(Int(k * 200))|" + (carry == nil ? "\(f.x0.rounded())\(f.y0.rounded())\(f.x1.rounded())\(desk.pages[f.page].signature)" : "")
        if let c = card, c.key == key { return c }
        let pad = 14 / k, size = CGSize(width: f.x1 - f.x0 + 2 * pad, height: f.y1 - f.y0 + 2 * pad), lines = desk.strokes, st = desk.style, ink = UIColor(hex: st.ink).cgColor
        let q = UIGraphicsImageRendererFormat(); q.opaque = false; q.scale = min(k * (window?.screen.scale ?? 3), 2600 / max(size.width, size.height))
        let z = max(0.5, min(1, k * 0.85)), t = 0.5 + z * 0.9
        let image = UIGraphicsImageRenderer(size: size, format: q).image { r in
            let c = r.cgContext; c.translateBy(x: pad - f.x0, y: pad - f.y0)
            var s = CGSurface(c, ink: ink)
            for (w, gray) in [(5 * z + t, 0.04), (5 * z, 1.0), (0, -1)] {
                if gray >= 0 { c.setStrokeColor(CGColor(gray: gray, alpha: 1)); c.setFillColor(CGColor(gray: gray, alpha: 1)) } else { c.setStrokeColor(ink); c.setFillColor(ink) }
                for l in lines {
                    let e = st.size * l.scale
                    c.saveGState(); c.translateBy(x: l.x, y: l.y); c.rotate(by: l.slope); c.scaleBy(x: e, y: e)
                    for i in l.box.items { if gray >= 0 { Ink.halo(i, on: &s, width: 2 * w / k / e) } else { Ink.draw(i, on: &s, bold: st.bold) } }
                    c.restoreGState()
                }
            }
        }
        card = (key, image, size, pad)
        return card
    }
    /// 正在打字的文本框：别让键盘挡住
    private var watched: Int?
    fileprivate func watch(_ i: Int?) {
        guard i != watched else { return }
        watched = i
        guard let i, let f = desk.noteFrame(i), f.page < sheets.count else { return }
        let o = scroll.convert(CGPoint(x: 0, y: sheets[f.page].frame.minY + f.y0 * sheetSize.width / Page.width), from: board)
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: o.y - bounds.height * 0.28), animated: true)
    }

    fileprivate func paint(_ c: CGContext) {
        func on(_ i: Int, _ f: (Double) -> Void) {
            guard i < sheets.count else { return }
            let o = board.convert(sheets[i].frame, to: self), k = o.width / Page.width
            c.saveGState(); c.translateBy(x: o.minX, y: o.minY); c.scaleBy(x: k, y: k); f(k); c.restoreGState()
        }
        let black = CGColor(gray: 0.04, alpha: 1), ink = UIColor(hex: desk.style.ink).cgColor
        if let f = desk.frame {
            on(f.page) { k in
                let m = carry ?? Carry(), g = sticker(k)
                // 纸面压淡，选中的笔画描一圈边，像贴纸一样浮起来
                if carry == nil { c.setFillColor(CGColor(gray: 1, alpha: 0.55)); c.addPath(UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: Page.width, height: Page.height), cornerRadius: 10 * Page.width / max(1, sheetSize.width)).cgPath); c.fillPath() }
                let x = f.x0 + m.dx, y = f.y0 + m.dy, w = (f.x1 - f.x0) * m.s, h = (f.y1 - f.y0) * m.s
                if let g { UIGraphicsPushContext(c); g.image.draw(in: CGRect(x: x - g.pad * m.s, y: y - g.pad * m.s, width: g.size.width * m.s, height: g.size.height * m.s)); UIGraphicsPopContext() }
                // 右下角的小拐角：拉它放大缩小
                let X = x + w + 11 / k, Y = y + h + 11 / k, n = 13 / k, r = 6 / k
                for (tint, w) in [(CGColor(gray: 1, alpha: 1), 6.5), (black, 3.2)] {
                    c.setStrokeColor(tint); c.setLineWidth(w / k); c.setLineCap(.round)
                    c.move(to: CGPoint(x: X, y: Y - n)); c.addLine(to: CGPoint(x: X, y: Y - r)); c.addQuadCurve(to: CGPoint(x: X - r, y: Y), control: CGPoint(x: X, y: Y)); c.addLine(to: CGPoint(x: X - n, y: Y)); c.strokePath()
                }
            }
        }
        if let g = desk.gap { on(g.page) { k in c.setStrokeColor(CGColor(gray: 0, alpha: 0.35)); c.setLineWidth(1.2 / k); c.setLineDash(phase: 0, lengths: [3 / k, 4 / k]); c.stroke(CGRect(x: g.at.x0 - 3, y: g.at.y0 - 3, width: g.at.x1 - g.at.x0 + 6, height: g.at.y1 - g.at.y0 + 6)); c.setLineDash(phase: 0, lengths: []) } }
        switch act {
        case .box(let i, let a, let b) where a != b:
            on(i) { k in let r = CGRect(x: min(a.0, b.0), y: min(a.1, b.1), width: abs(a.0 - b.0), height: abs(a.1 - b.1)); c.setFillColor(CGColor(gray: 0, alpha: 0.07)); c.fill(r); c.setStrokeColor(black); c.setLineWidth(1.2 / k); c.stroke(r) }
        case .pen(let i) where !pen.points.isEmpty:
            on(i) { _ in
                let b = desk.preview(pen.draft.map { InkPoint(x: $0.x * 29, y: $0.y * 29, w: $0.w) }, width: width, color: color)
                c.scaleBy(x: 29, y: 29); var s = CGSurface(c, ink: ink); Ink.draw(b, on: &s, bold: desk.style.bold)
            }
        case .rub(let i, let a, _):
            on(i) { k in let r = eraser, e = CGRect(x: a.0 - r, y: a.1 - r, width: r * 2, height: r * 2); c.setFillColor(CGColor(gray: 1, alpha: 0.6)); c.fillEllipse(in: e); c.setStrokeColor(CGColor(gray: 0, alpha: 0.6)); c.setLineWidth(1.2 / k); c.strokeEllipse(in: e) }
        default: break
        }
    }

    final class Overlay: UIView {
        weak var stage: StageView?
        override func draw(_ rect: CGRect) { if let c = UIGraphicsGetCurrentContext() { stage?.paint(c) } }
    }
    final class Board: UIView {
        weak var stage: StageView?
        private var held: UITouch?
        override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) {
            if held != nil || (e?.touches(for: self)?.count ?? 1) > 1 { if held != nil { held = nil; stage?.cancelled() }; return }
            guard let p = t.first else { return }
            held = p; stage?.began(p.preciseLocation(in: self), p)
        }
        override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) {
            guard let p = held, t.contains(p) else { return }
            stage?.moved(p.preciseLocation(in: self), p, (e?.coalescedTouches(for: p) ?? [p]).map { ($0.preciseLocation(in: self), $0) })
        }
        override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { if let p = held, t.contains(p) { held = nil; stage?.ended(p.preciseLocation(in: self), p) } }
        override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { if let p = held, t.contains(p) { held = nil; stage?.cancelled() } }
    }
}
