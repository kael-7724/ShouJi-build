import SwiftUI

struct EditorView: View {
    @Environment(Studio.self) private var studio
    @Environment(\.colorScheme) private var scheme
    let id: UUID

    @State private var draft = Draft()
    @State private var script = Manuscript(pages: [], missing: [])
    @State private var loaded = false
    @State private var writing = false
    @State private var styling = false
    @State private var shaping = false
    @State private var caret = 0.0          // 光标所在行 + 行内位置
    @State private var padding: PadQueue?
    @State private var zoom: ZoomTarget?
    @State private var share: SharePack?
    @State private var busy = false
    @State private var problem: String?
    @State private var driver = TextDriver()
    @State private var renaming: Draft?
    @State private var drawing: FigureSource?
    @State private var arranging = false
    @Namespace private var glassSpace

    private struct Job: Equatable { var text: String; var style: Style; var version: Int; var edits: Int }
    struct SharePack: Identifiable { let id = UUID(); let items: [URL] }
    struct ZoomTarget: Identifiable { let id: Int }

    var body: some View {
        ZStack(alignment: .bottom) {
            Tone.ground.ignoresSafeArea()
            if writing { writer.transition(.move(edge: .bottom).combined(with: .opacity)) } else { reader.transition(.opacity) }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(writing ? "" : draft.title)
        .toolbar { toolbar }
        .renaming($renaming) { _, n in draft.name = n; studio.rename(draft.id, n) }
        .onChange(of: arranging) { _, on in studio.sync.hold = on; if !on { attach() } }
        .onDisappear { if !arranging, studio.open?.id == draft.id { studio.open = nil } }
        .sheet(isPresented: $styling) {
            StyleSheet(style: $draft.style).presentationDetents([.height(565), .large]).presentationBackgroundInteraction(.enabled(upThrough: .height(565))).presentationDragIndicator(.visible).sheetGlass(scheme == .dark)
        }
        .sheet(isPresented: $shaping) {
            HandSheet(style: $draft.style).presentationDetents([.height(500), .large]).presentationBackgroundInteraction(.enabled(upThrough: .height(500))).presentationDragIndicator(.visible).sheetGlass(scheme == .dark)
        }
        .environment(\.inkHand, draft.style.hand)
        .fullScreenCover(item: $padding) { PadView(queue: $0).environment(\.inkHand, nil) }
        .fullScreenCover(isPresented: $arranging) {
            DeskView(draft: draft) { e, t in draft.text = t; draft.edits = e.isEmpty ? nil : e }
        }
        .fullScreenCover(item: $drawing) { f in
            FigureSheet(style: draft.style, source: f) { s in if s.lines != nil { draft.text = s.replaced(in: draft.text) } else { driver.put(s.block) } }
        }
        .sheet(item: $share) { ShareSheet(items: $0.items).presentationDetents([.medium, .large]) }
        .fullScreenCover(item: $zoom) { t in ZoomView(page: script.pages[min(t.id, script.pages.count - 1)], style: draft.style, number: t.id + 1) }
        .alert("没有导出", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("好") {} } message: { Text(problem ?? "") }
        .onAppear {
            guard !loaded, let d = studio.draft(id) else { return }
            draft = d; loaded = true
            attach()
            switch Stage.name {
            case "read": draft.text = Sample.text
            case "write": writing = true
            case "style": styling = true; draft.style.layout = PageLayout.presets[3].layout
            case "hand", "hand2": shaping = true
            case "desk": draft.text = Sample.figure; arranging = true
            case "figure": drawing = FigureSource()
            case "parts": draft.text = Sample.shaded; drawing = FigureSource.at(1, in: draft.text)
            case "figures": draft.text = Sample.figure
            case "pad": padding = PadQueue(chars: ["测", "页", "今"])
            default: if d.text.isEmpty { writing = true }
            }
            // 截图时用造出来的字迹，不靠个人字库
            if ["desk", "figure", "figures", "parts", "read"].contains(Stage.name) { var h = Hand(); h.a = "yz"; draft.style.wear(h) }
        }
        .task(id: Job(text: draft.text, style: draft.style, version: studio.library.version, edits: draft.edits?.sign ?? 0)) {
            guard loaded else { return }
            if draft.edits != nil, draft.edits?.text != draft.text { draft.edits?.follow(draft.text) }
            studio.update(draft)
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            let m = await studio.press.compose(draft.text, draft.style, draft.edits)
            if !Task.isCancelled { script = m }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: draft.style.seed)
    }

    /// 别的设备改了这份，直接换成新的；编号换了也跟着换
    private func attach() { studio.open = OpenDraft(draft.id, load: { draft = $0 }, move: { draft.id = $0 }) }

    // MARK: 看
    private var reader: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                ForEach(Array(script.pages.enumerated()), id: \.offset) { i, p in
                    PageView(page: p, style: draft.style, number: i + 1)
                        .onTapGesture { zoom = ZoomTarget(id: i) }
                        .accessibilityLabel("第 \(i + 1) 页，轻点放大").accessibilityAddTraits(.isButton)
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, styling ? 575 : shaping ? 510 : 130)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) { if !styling, !shaping { dock } }
    }

    private var dock: some View {
        VStack(spacing: 14) {
            if !script.missing.isEmpty, draft.style.hand == nil { missingChip }
            GlassGroup {
                HStack(spacing: 9) {
                    RoundGlassButton(icon: "pencil.tip", label: "造字迹") { shaping = true }.glassID("hand", in: glassSpace)
                    RoundGlassButton(icon: "hand.draw", label: "改版面") { arranging = true }.glassID("desk", in: glassSpace)
                    RoundGlassButton(icon: "slider.horizontal.3", label: "样式") { styling = true }.glassID("style", in: glassSpace)
                    Button { withAnimation(.snappy(duration: 0.35)) { writing = true } } label: {
                        Text("写").font(.system(size: 18, weight: .semibold)).foregroundStyle(Tone.reverse)
                            .frame(width: 92, height: 54).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).glass(Capsule(), solid: true).glassID("write", in: glassSpace)
                    RoundGlassButton(icon: "arrow.trianglehead.2.clockwise", label: "重写一遍", fallbackIcon: "arrow.triangle.2.circlepath") { draft.style.seed = Int.random(in: 1...2_000_000) }
                        .glassID("again", in: glassSpace)
                }
            }
        }
        .padding(.bottom, 6)
    }

    private var missingChip: some View {
        Button { padding = PadQueue(chars: script.missing) } label: {
            HStack(spacing: 8) {
                Text("\(script.missing.count) 个字是推算的").font(.system(size: 14, weight: .medium))
                Text(script.missing.prefix(6).map(bare).joined(separator: " ")).font(.system(size: 14)).foregroundStyle(Tone.quiet).lineLimit(1)
                Image(systemName: "pencil.line").font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 16).frame(height: 40).contentShape(Capsule())
        }
        .buttonStyle(.plain).glass(Capsule())
        .accessibilityHint("换成自己写的真迹")
    }

    // MARK: 写
    private var writer: some View {
        GeometryReader { geo in
            let panel = max(190, geo.size.height * 0.5)
            VStack(spacing: 0) {
                LiveStrip(script: script, style: draft.style, caret: caret)
                    .frame(height: geo.size.height - panel)
                    .overlay(alignment: .bottom) { FormulaBar(driver: driver) { openFigure() }.padding(.bottom, 10) }
                TextPane(text: $draft.text, caret: $caret, driver: driver)
                    .frame(height: panel)
                    .background(Tone.sheet, in: UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous))
            }
        }
        .background(alignment: .bottom) { Tone.sheet.frame(height: 60).ignoresSafeArea() }
        .onAppear { driver.focus() }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if writing {
            ToolbarItem(placement: .confirmationAction) {
                Button("完成") { driver.blur(); withAnimation(.snappy(duration: 0.35)) { writing = false } }.fontWeight(.semibold)
            }
        } else {
            ToolbarItem(placement: .principal) {
                Button { renaming = draft } label: { Text(draft.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Tone.ink).lineLimit(1).frame(maxWidth: 200, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityHint("轻点重命名")
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { export(pdf: true) } label: { Label("PDF", systemImage: "doc.richtext") }
                    Button { export(pdf: false) } label: { Label("图片", systemImage: "photo.on.rectangle") }
                    Divider()
                    Button { UIPasteboard.general.string = draft.text } label: { Label("复制原文", systemImage: "text.alignleft") }
                } label: {
                    if busy { ProgressView() } else { Image(systemName: "square.and.arrow.up") }
                }
                .disabled(busy || script.pages.allSatisfy(\.lines.isEmpty)).accessibilityLabel("导出")
            }
        }
    }

    /// 光标在一张图的代码里就是改它，不然是新画一张
    private func openFigure() {
        let line = Int(caret), R = Writer.rows(draft.text)
        driver.blur()
        if let i = R.firstIndex(where: { $0.text.hasPrefix("@draw") && ($0.line..<($0.line + $0.lines)).contains(line) }) { drawing = FigureSource.at(i, in: draft.text) } else { drawing = FigureSource() }
    }

    private func export(pdf: Bool) {
        busy = true
        let d = draft, press = studio.press
        Task {
            defer { busy = false }
            do {
                let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                if pdf {
                    let u = dir.appending(path: "\(d.fileName).pdf")
                    try await press.pdf(d.text, d.style, d.edits, to: u)
                    share = SharePack(items: [u])
                } else {
                    share = SharePack(items: try await press.pngs(d.text, d.style, d.edits, in: dir, name: d.fileName))
                }
            } catch { problem = "手机空间可能不够，清理后再试一次。" }
        }
    }
}

/// 一页纸。离开屏幕就释放图片
struct PageView: View {
    @Environment(Studio.self) private var studio
    let page: Page
    let style: Style
    let number: Int
    var scale = 1.5
    @State private var image: UIImage?

    private struct Key: Equatable { var sign: Int; var style: Style; var scale: Double }
    var body: some View {
        ZStack {
            Color.white
            if let image { Image(uiImage: image).resizable().interpolation(.high) }
        }
        .aspectRatio(Page.width / Page.height, contentMode: .fit)
        .sheetEdge(14)
        .task(id: Key(sign: page.signature, style: style, scale: scale)) {
            let i = await studio.press.image(page, style, number: number, scale: scale, flagMissing: true)
            if !Task.isCancelled { image = i }
        }
        .onDisappear { image = nil }
    }
}

/// 边写边看：纸面跟着光标走
private struct LiveStrip: View {
    let script: Manuscript
    let style: Style
    let caret: Double

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 32, k = w / Page.width, spot = target
            PageView(page: script.pages.isEmpty ? Page() : script.pages[spot.page], style: style, number: spot.page + 1)
                .frame(width: w, height: w * Page.height / Page.width)
                .offset(x: 16, y: min(8, (g.size.height - 70) * 0.55 - spot.y * k))
                .animation(.smooth(duration: 0.35), value: spot.y)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private var target: (page: Int, y: Double) {
        let row = Int(caret), part = caret - Double(row)
        var best: (Int, Double) = (0, 0), same: [(Int, Double)] = []
        for (i, p) in script.pages.enumerated() {
            for l in p.lines {
                if l.row <= row { best = (i, l.y) }
                if l.row == row { same.append((i, l.y)) }
            }
        }
        if !same.isEmpty { best = same[min(same.count - 1, Int(part * Double(same.count)))] }
        return (best.0, best.1)
    }
}

/// 双指放大看细节
struct ZoomView: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let page: Page
    let style: Style
    let number: Int
    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Tone.ground.ignoresSafeArea()
            if let image { Zoomer(image: image).ignoresSafeArea() } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            RoundGlassButton(icon: "xmark", label: "关闭", size: 46) { dismiss() }.padding(16)
        }
        .task { image = await studio.press.image(page, style, number: number, scale: 3.2, flagMissing: true) }
    }

    private struct Zoomer: UIViewRepresentable {
        let image: UIImage
        func makeUIView(context: Context) -> ZoomScroll { ZoomScroll(image) }
        func updateUIView(_ v: ZoomScroll, context: Context) {}
    }
}

final class ZoomScroll: UIScrollView, UIScrollViewDelegate {
    private let pic: UIImageView
    init(_ i: UIImage) {
        pic = UIImageView(image: i)
        super.init(frame: .zero)
        delegate = self; maximumZoomScale = 5
        showsVerticalScrollIndicator = false; showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        pic.isUserInteractionEnabled = true
        addSubview(pic)
        let t = UITapGestureRecognizer(target: self, action: #selector(tap)); t.numberOfTapsRequired = 2
        addGestureRecognizer(t)
    }
    required init?(coder: NSCoder) { fatalError() }
    private var last = CGSize.zero
    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != last, bounds.width > 0 {
            last = bounds.size; zoomScale = 1
            pic.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.width * pic.image!.size.height / pic.image!.size.width)
            contentSize = pic.frame.size
        }
        let dy = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: dy, left: 0, bottom: dy, right: 0)
    }
    func viewForZooming(in s: UIScrollView) -> UIView? { pic }
    @objc private func tap(_ g: UITapGestureRecognizer) {
        if zoomScale > 1.2 { setZoomScale(1, animated: true) } else {
            let p = g.location(in: pic), s = CGSize(width: bounds.width / 2.6, height: bounds.height / 2.6)
            zoom(to: CGRect(x: p.x - s.width / 2, y: p.y - s.height / 2, width: s.width, height: s.height), animated: true)
        }
    }
}
