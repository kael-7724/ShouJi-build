import SwiftUI

/// 字库：自己的每一个字
struct GlyphsView: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var open: Pick?
    @State private var pad: PadQueue?
    @State private var syncing = false
    /// 所有文稿里用到的字，打开字库时扫一遍
    @State private var used: [String] = []

    struct Pick: Identifiable { let id: String }

    private func sections() -> [(String, [String])] { Self.sections(studio.library) }
    /// 字库里的顺序，“下一个字”也按它走
    static func sections(_ library: GlyphLibrary) -> [(String, [String])] {
        var han: [String] = [], latin: [String] = [], other: [String] = []
        for c in Set(library.glyphs.keys).union(library.todo) {
            if isHan(c) { han.append(c) } else if c.unicodeScalars.first!.value < 128, c.first!.isLetter || c.first!.isNumber { latin.append(c) } else { other.append(c) }
        }
        let zh = Locale(identifier: "zh-Hans")
        return [("汉字", han.sorted { $0.compare($1, locale: zh) == .orderedAscending }), ("字母和数字", latin.sorted()), ("符号", other.sorted { ($0 == vecMark ? 0 : 1, $0) < ($1 == vecMark ? 0 : 1, $1) })].filter { !$0.1.isEmpty }
    }
    /// 搜索框里输入的每个字
    private var asked: [String] {
        var seen = Set<String>()
        return query.unicodeScalars.map { Symbols.fold[String($0)] ?? String($0) }.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && seen.insert($0).inserted }
    }

    /// 文稿里用到、还没写的字，最近改过的文稿排在前面
    private var wanted: [String] { used.filter { !studio.library.written($0) } }
    /// 还没亲手写的字，顺序和下面一样
    private var left: [String] { sections().flatMap(\.1).filter { !studio.library.written($0) } }
    /// 从点的这个字开始，一个接一个往下写
    private func start(_ c: String, in l: [String]) {
        if asked.isEmpty, let i = l.firstIndex(of: c) { pad = PadQueue(chars: Array(l[i...] + l[..<i])) }
        else { pad = PadQueue(chars: [c], order: asked.count > 1 ? asked : sections().flatMap(\.1)) } // 搜了好几个字，就在这几个里换
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 30) {
                    if asked.isEmpty {
                        let w = wanted
                        if !w.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("文稿里要用的").font(.system(size: 17, weight: .semibold))
                                    Text("还差 \(w.count) 个").font(.system(size: 14)).foregroundStyle(Tone.quiet).monospacedDigit()
                                }
                                grid(w, queue: w)
                            }
                        }
                        ForEach(sections(), id: \.0) { name, chars in
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(name).font(.system(size: 17, weight: .semibold))
                                    let wrote = chars.filter(studio.library.written).count
                                    Text(wrote < chars.count ? "写好 \(wrote) / \(chars.count)" : "\(chars.count)").font(.system(size: 14)).foregroundStyle(Tone.quiet).monospacedDigit()
                                }
                                grid(chars)
                            }
                        }
                    } else { grid(asked) }
                }
                .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 40)
            }
            .background(Tone.ground.ignoresSafeArea())
            .navigationTitle("字库").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "输入字，查看或补写")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") }
                let next = wanted.isEmpty ? left : wanted // 先写文稿里要用的，写完了再写清单里剩下的
                if !next.isEmpty { ToolbarItem(placement: .primaryAction) { Button("接着写 \(next.count)") { pad = PadQueue(chars: next) }.monospacedDigit() } }
                ToolbarItem(placement: .primaryAction) { Button { syncing = true } label: { Image(systemName: "arrow.triangle.2.circlepath") }.accessibilityLabel("和网站同步") }
            }
            .sheet(isPresented: $syncing) { SyncView() }
            .onAppear {
                var seen = Set<String>()
                used = studio.drafts.sorted { $0.updated > $1.updated }.flatMap { Writer.used($0.text) }.filter { seen.insert($0).inserted }
                if Stage.name == "sync" { syncing = true }
            }
            .sheet(item: $open) { GlyphDetail(char: $0.id) }
            .fullScreenCover(item: $pad) { PadView(queue: $0) }
        }
    }

    /// queue：点一个没写过的字以后，接着往下写哪些
    private func grid(_ chars: [String], queue: [String]? = nil) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 8)], spacing: 8) {
            ForEach(chars, id: \.self) { c in
                let has = studio.library.written(c)
                Button { if has { open = Pick(id: c) } else { start(c, in: queue ?? left) } } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tone.sheet)
                        if has { InkLabel(text: face(c), em: c == vecMark ? 24 : 30) } else if studio.library.inferred(c) != nil {
                            InkLabel(text: face(c), em: c == vecMark ? 24 : 30).opacity(0.4)
                        } else {
                            VStack(spacing: 2) { Text(bare(c)).font(.system(size: 22)).foregroundStyle(Tone.quiet); Image(systemName: "pencil.line").font(.system(size: 11)).foregroundStyle(Tone.quiet) }
                        }
                    }
                    .frame(height: 62)
                }
                .buttonStyle(.plain).accessibilityLabel(has ? named(c) : "\(named(c))，还没写，轻点补写")
            }
        }
    }
}

/// 一个字：重写九遍给你看，再列出它依据的真迹
struct GlyphDetail: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    let char: String
    @State private var seed = 11
    @State private var pad: PadQueue?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                        ForEach(0..<9, id: \.self) { i in
                            InkLabel(text: face(char), em: char == vecMark ? 44 : 56, seed: seed * 97 + i * 1013).frame(maxWidth: .infinity).frame(height: 96).background(Tone.sheet)
                        }
                    }
                    .background(Tone.hairline).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .onTapGesture { seed = Int.random(in: 1...90000) }
                    .accessibilityElement().accessibilityLabel("同一个字重写九遍，轻点再写").accessibilityAddTraits(.isButton)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("真迹").font(.system(size: 17, weight: .semibold))
                        ForEach(studio.library.glyphs[char] ?? []) { g in row(g) }
                    }
                }
                .padding(20)
            }
            .background(Tone.ground.ignoresSafeArea())
            .navigationTitle(named(char)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") }
                ToolbarItem(placement: .primaryAction) { Button { pad = PadQueue(chars: [char], order: GlyphsView.sections(studio.library).flatMap(\.1)) } label: { Image(systemName: "pencil.line") }.accessibilityLabel("再写一个") }
            }
            .fullScreenCover(item: $pad) { PadView(queue: $0) }
            .sensoryFeedback(.impact(weight: .light), trigger: seed)
        }
    }

    private func row(_ g: Glyph) -> some View {
        let off = studio.library.disabled.contains(g.id)
        return HStack(spacing: 16) {
            RawGlyph(glyph: g, em: 44).frame(width: 76, height: 66).opacity(off ? 0.25 : 1)
            Text(g.isUser ? "自己补写" : "笔记").font(.system(size: 15)).foregroundStyle(Tone.quiet)
            Spacer()
            if g.isUser {
                Button(role: .destructive) { studio.removeGlyph(g); if studio.library.glyphs[char] == nil { dismiss() } } label: { Image(systemName: "trash").foregroundStyle(Tone.quiet).frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel("删除这个写法")
            }
            Toggle("使用", isOn: .init(get: { !off }, set: { studio.setDisabled(g, !$0) })).labelsHidden().tint(Tone.ink)
        }
        .padding(.horizontal, 14).background(Tone.sheet, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 真迹原样，不变形
struct RawGlyph: View {
    @Environment(Studio.self) private var studio
    @Environment(\.colorScheme) private var scheme
    let glyph: Glyph
    let em: CGFloat
    var body: some View {
        Canvas { g, s in
            let b = studio.quill.plain(glyph)
            g.withCGContext { c in
                c.translateBy(x: (s.width - b.w * em) / 2, y: s.height / 2 - (b.t + b.b) / 2 * em); c.scaleBy(x: em, y: em)
                var q = CGSurface(c, ink: CGColor(gray: scheme == .dark ? 1 : 0, alpha: 1))
                for p in b.polys { q.stroke(p.lines, dx: b.dx, width: p.width * 1.15) }
            }
        }
    }
}

/// 向量箭头是写在字母头上的，单独拿出来看不清：展示时带个字母，写的时候垫一个箭头
let vecMark = "\u{20d7}"
func face(_ c: String) -> String { c == vecMark ? "$\\vec{E}$" : c }
func named(_ c: String) -> String { c == vecMark ? "向量箭头" : c }
func bare(_ c: String) -> String { c == vecMark ? "→" : c }
