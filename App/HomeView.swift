import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @Environment(Studio.self) private var studio
    @State private var path: [UUID] = []
    @State private var importing = false
    @State private var markHand: Hand?
    @State private var glyphs = false
    @State private var account = false
    @State private var greeting = false
    @State private var problem: String?
    @State private var renaming: Draft?
    @Namespace private var glassSpace

    private let columns = [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                HStack(alignment: .center) {
                    WrittenMark(text: "手迹", hand: $markHand)
                    Spacer()
                    RoundGlassButton(icon: studio.sync.account == nil || studio.sync.expired ? "person.crop.circle.badge.questionmark" : "person.crop.circle", label: studio.sync.account.map { "账号 \($0.name)" } ?? "登录", size: 50) { account = true }
                }
                    .padding(.top, 28).padding(.bottom, 26)
                if studio.drafts.isEmpty {
                    Text("点右下角的加号，写第一页。").foregroundStyle(Tone.quiet).frame(maxWidth: .infinity, alignment: .leading)
                }
                LazyVGrid(columns: columns, spacing: 26) {
                    ForEach(studio.drafts) { d in
                        Button { path.append(d.id) } label: { DraftCard(draft: d) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { renaming = d } label: { Label("重命名", systemImage: "pencil") }
                                Button { studio.add(d.text, style: d.style, name: d.name.map { $0 + " 副本" }, edits: d.edits) } label: { Label("复制一份", systemImage: "doc.on.doc") }
                                Button(role: .destructive) { withAnimation { studio.delete(d.id) } } label: { Label("删除", systemImage: "trash") }
                            }
                    }
                }
                .padding(.bottom, 110)
            }
            .contentMargins(.horizontal, 22, for: .scrollContent)
            .scrollIndicators(.hidden)
            .background(Tone.ground.ignoresSafeArea())
            .overlay(alignment: .bottom) { bar }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { EditorView(id: $0) }
            .onChange(of: path) { _, p in if p.isEmpty { studio.sort() } }
        }
        .renaming($renaming) { studio.rename($0.id, $1) }
        .sheet(isPresented: $glyphs) { GlyphsView() }
        .sheet(isPresented: $account) { AccountView() }
        .fullScreenCover(isPresented: $greeting) { AccountView(welcome: true) }
        .onChange(of: studio.drafts.map(\.id)) { _, ids in if let p = path.last, !ids.contains(p) { path = [] } }
        .overlay(alignment: .top) {
            if let n = studio.notice {
                Text(n).font(.system(size: 15, weight: .medium)).foregroundStyle(Tone.onSolid).multilineTextAlignment(.center).padding(.horizontal, 20).padding(.vertical, 12).background(Tone.solid, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal, 24).padding(.top, 8).transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: n) { try? await Task.sleep(for: .seconds(4)); withAnimation { studio.notice = nil } }
            }
        }
        .animation(.snappy, value: studio.notice)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .text]) { r in
            guard case .success(let u) = r else { return }
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            if let s = try? String(contentsOf: u, encoding: .utf8) { path.append(studio.add(s).id) } else { problem = "这个文件不是 UTF-8 文本，读不出来。" }
        }
        .alert("没有导入", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("好") {} } message: { Text(problem ?? "") }
        .onAppear {
            if markHand == nil { markHand = Hand.random(studio.bones)?.hand }
            // 第一次打开，或者从旧版本升上来：先问要不要登录
            if Stage.name == nil, studio.sync.account == nil, studio.sync.oldPassword == nil, !UserDefaults.standard.bool(forKey: "greeted") { UserDefaults.standard.set(true, forKey: "greeted"); greeting = true }
            guard let s = Stage.name, let d = studio.drafts.first else { return }
            if s == "sync" { account = true } else if s == "glyphs" { glyphs = true } else if s != "home" { path = [d.id] }
        }
    }

    private var bar: some View {
        GlassGroup {
            HStack {
                Button { glyphs = true } label: {
                    HStack(spacing: 9) {
                        InkLabel(text: "手", em: 20).environment(\.inkHand, markHand)
                        Text("字库").font(.system(size: 16, weight: .medium))
                    }
                    .padding(.horizontal, 20).frame(height: 54).contentShape(Capsule())
                }
                .buttonStyle(.plain).glass(Capsule()).glassID("glyphs", in: glassSpace)
                Spacer()
                Menu {
                    Button { path.append(studio.add("").id) } label: { Label("空白页", systemImage: "doc") }
                    Button {
                        if let s = UIPasteboard.general.string, !s.isEmpty { path.append(studio.add(s).id) } else { problem = "剪贴板里没有文字。" }
                    } label: { Label("从剪贴板", systemImage: "doc.on.clipboard") }
                    Button { importing = true } label: { Label("从文件", systemImage: "folder") }
                } label: {
                    Image(systemName: "plus").font(.system(size: 22, weight: .semibold)).foregroundStyle(Tone.reverse)
                        .frame(width: 60, height: 60).contentShape(Circle())
                }
                .glass(Circle(), solid: true).glassID("new", in: glassSpace)
                .accessibilityLabel("新建")
            }
        }
        .padding(.horizontal, 22).padding(.bottom, 6)
    }
}

private struct DraftCard: View {
    @Environment(Studio.self) private var studio
    let draft: Draft
    @State private var image: UIImage?
    @State private var count = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Color.white
                if let image { Image(uiImage: image).resizable().transition(.opacity) }
            }
            .aspectRatio(Page.width / Page.height, contentMode: .fit)
            .sheetEdge(10)
            VStack(alignment: .leading, spacing: 2) {
                Text(draft.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                Text("\(draft.updated.formatted(.dateTime.month().day()))，\(max(1, count)) 页").font(.system(size: 12)).foregroundStyle(Tone.quiet)
            }
        }
        .task(id: "\(draft.updated.timeIntervalSince1970)-\(studio.library.version)") {
            let m = await studio.press.compose(draft.text, draft.style)
            guard let p = m.pages.first, !Task.isCancelled else { return }
            let i = await studio.press.image(p, draft.style, number: 1, scale: 0.85, flagMissing: false)
            withAnimation(.easeOut(duration: 0.25)) { image = i; count = m.pages.count }
        }
        .accessibilityElement(children: .combine)
    }
}
