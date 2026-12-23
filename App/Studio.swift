import SwiftUI
import Observation

struct Draft: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = ""
    var style = Style()
    var updated = Date()
    /// 自己取的名字，没取就用第一行
    var name: String?
    /// 在纸上直接做的改动
    var edits: Edits?

    var title: String { name ?? firstLine }
    var firstLine: String {
        for l in text.split(separator: "\n") {
            let t = l.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "$", with: "")
            if !t.isEmpty, !t.hasPrefix("@"), !t.hasPrefix("`"), !t.hasPrefix("<") { return String(t.prefix(24)) }
        }
        return "空白页"
    }
    /// 文件名里不能出现的字符去掉
    var fileName: String {
        // 自己取的名字尽量原样保留，只去掉系统不认的
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        let s = String(title.unicodeScalars.filter { name != nil ? !bad.contains($0) : CharacterSet.alphanumerics.contains($0) || $0 == " " || $0 == "-" }.map(Character.init))
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return s.isEmpty ? "手迹" : s
    }
    /// 输入框里的内容 → 名字；清空就是用回第一行
    static func tidy(_ s: String) -> String? {
        let t = s.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : String(t.prefix(40))
    }
}

extension Draft {
    /// 和账号里的格式互换
    var body: DraftBody { DraftBody(text: text, name: name, style: style, edits: edits, updated: (updated.timeIntervalSince1970 * 1000).rounded()) }
    init(_ id: UUID, _ b: DraftBody) { self.init(id: id, text: b.text, style: b.style, updated: Date(timeIntervalSince1970: b.updated / 1000), name: b.name, edits: b.edits.isEmpty ? nil : b.edits) }
    func same(_ d: Draft) -> Bool { text == d.text && style == d.style && name == d.name && (edits == d.edits || edits?.isEmpty ?? true && d.edits?.isEmpty ?? true) }
    /// 第一次打开时送的那份，还没动过
    var untouched: Bool { (text == Sample.text || text.isEmpty) && name == nil && edits?.isEmpty ?? true }
    var key: String { id.uuidString.lowercased() }
}

/// 正开着的那份稿子：别的设备改了要换成新的，换了编号要跟着换
@MainActor final class OpenDraft {
    var id: UUID
    let load: (Draft) -> Void, move: (UUID) -> Void
    init(_ id: UUID, load: @escaping (Draft) -> Void, move: @escaping (UUID) -> Void) { self.id = id; self.load = load; self.move = move }
}

/// 全局数据：文稿、字库、排版线程
@MainActor @Observable
final class Studio {
    private(set) var drafts: [Draft] = []
    private(set) var library: GlyphLibrary
    @ObservationIgnored let press: Press
    let sync: SiteSync
    @ObservationIgnored let bones: BoneShelf
    /// 存下来的字迹
    private(set) var hands: [SavedHand] = []
    /// 同步时要告诉人的事
    var notice: String?
    @ObservationIgnored var open: OpenDraft?
    /// 界面上的小字（按钮、标题）在主线程写
    @ObservationIgnored let quill: Writer
    /// 改版面时在主线程用的
    @ObservationIgnored let bench: Writer
    @ObservationIgnored private var users: [UserGlyph]
    @ObservationIgnored private var saving: [UUID: Task<Void, Never>] = [:]
    /// 有没有“我的笔迹”：朋友的账号没有，写的字混在造出来的字迹里
    var own: Bool { sync.account?.admin ?? true }

    /// 一份只带骨架和推算字的字库，再放进这个账号写过的字
    private static func shelf(_ bones: BoneShelf, own: Bool, _ j: SyncJournal, version: Int) -> GlyphLibrary {
        var lib = GlyphLibrary()
        if own {
            if let u = Bundle.main.url(forResource: "todo", withExtension: "json"), let d = try? Data(contentsOf: u) { lib = (try? GlyphLibrary(todo: d)) ?? lib }
            lib.shelf = InferredShelf { n in Bundle.main.url(forResource: "\(n)", withExtension: "json", subdirectory: "more").flatMap { try? Data(contentsOf: $0) } }
        }
        lib.mixed = !own; lib.bones = bones
        for g in j.userGlyphs { lib.insert(g) }
        lib.disabled = j.disabled; lib.version = version
        return lib
    }

    init() {
        let shelf = BoneShelf { n in try? Data(contentsOf: Bundle.main.bundleURL.appending(path: "hand/\(n).json")) }, site = SiteSync()
        bones = shelf; sync = site
        let lib = Self.shelf(shelf, own: site.account?.admin ?? true, site.journal, version: 1)
        users = site.journal.userGlyphs
        library = lib
        press = Press(library: lib)
        quill = Writer(library: lib)
        quill.measure = FallbackFont.metrics
        quill.style.mess = 1.1
        bench = Writer(library: lib)
        bench.measure = FallbackFont.metrics
        bench.sketch = { SketchPad.shared.draw($0, measure: $1) }
        site.changed = { [weak self] in self?.adopt() }
        site.rewire = { [weak self] in self?.wire() }
        wire(); loadHands(); drafts = readDrafts()
        if drafts.isEmpty, site.account == nil, !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            add(Sample.text)
        }
    }

    // MARK: 文稿
    private var dir: URL { sync.home.appending(path: "drafts") }
    private func readDrafts() -> [Draft] {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { try? JSONDecoder().decode(Draft.self, from: Data(contentsOf: $0)) }.sorted { $0.updated > $1.updated }
    }
    /// 朋友的账号没有自己的笔迹，先给一种造出来的
    private var firstStyle: Style {
        var s = Style(); if own { return s }
        var h = Hand(); h.a = "yz"; h.b = "ms"; h.x = 0.45; h.l = "ka"; h.k = 4242; h.p = ["slant": 0.22, "rise": 0.3, "quirk": 0.3, "uneven": 0.35, "sweep": 0.3, "wide": 0.12]
        s.wear(h.tidied(bones), touch: Touch(mess: 1, tip: 1, link: 0.6, bold: 0.4), name: "晚舟"); return s
    }
    @discardableResult func add(_ text: String, style: Style? = nil, name: String? = nil, edits: Edits? = nil) -> Draft {
        var d = Draft(text: text, style: style ?? drafts.first?.style ?? firstStyle, name: name)
        d.edits = edits; d.style.seed = Int.random(in: 1...2_000_000)
        drafts.insert(d, at: 0)
        write(d); if !d.untouched { mark(d.id) }
        return d
    }
    func draft(_ id: UUID) -> Draft? { drafts.first { $0.id == id } }
    func update(_ d: Draft) {
        guard let i = drafts.firstIndex(where: { $0.id == d.id }), !drafts[i].same(d) else { return }
        var n = d; n.updated = Date()
        drafts[i] = n
        saving[d.id]?.cancel()
        saving[d.id] = Task { try? await Task.sleep(for: .milliseconds(400)); if !Task.isCancelled { saving[d.id] = nil; write(n); mark(n.id) } }
    }
    /// 改名不算改内容，不动日期和顺序
    func rename(_ id: UUID, _ name: String?) {
        guard let i = drafts.firstIndex(where: { $0.id == id }), drafts[i].name != name else { return }
        drafts[i].name = name
        saving[id]?.cancel(); saving[id] = nil
        write(drafts[i]); mark(id)
    }
    /// 离开前台时立刻落盘
    func flush() { for (id, t) in saving { t.cancel(); if let d = draft(id) { write(d); mark(id) } }; saving = [:] }
    func sort() { drafts.sort { $0.updated > $1.updated } }
    func delete(_ id: UUID) {
        guard let d = draft(id) else { return }
        forget(id); sync.drafts.remove(d.key); sync.touch()
    }
    private func forget(_ id: UUID) {
        saving[id]?.cancel(); saving[id] = nil
        drafts.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: file(id))
    }
    private func file(_ id: UUID) -> URL { dir.appending(path: "\(id.uuidString).json") }
    private func write(_ d: Draft) { try? JSONEncoder().encode(d).write(to: file(d.id), options: .atomic) }
    private func mark(_ id: UUID) { guard sync.account != nil else { return }; sync.drafts.touch(id.uuidString.lowercased()); sync.touch() }

    // MARK: 账号
    /// 出错时返回要显示的话
    func signIn(_ name: String, _ password: String, invite: String? = nil) async -> String? {
        do {
            let a = try await sync.signIn(name, password, invite: invite)
            flush()
            let was = sync.account
            if was?.uid == a.uid { sync.enter(a); Task { await sync.run() }; return nil }
            // 没登录时写的，归到这个账号里。旧版本用管理员密码连过的，那些字是管理员的，别人的账号不带走
            let mine = was == nil ? drafts.filter { !$0.untouched } : [], journal = sync.journal, theirs = sync.oldPassword != nil && !a.admin
            sync.enter(a)
            drafts = readDrafts()
            for d in mine where draft(d.id) == nil { drafts.append(d); write(d); sync.drafts.touch(d.key) }
            if was == nil {
                if !theirs { sync.absorb(journal) }
                let fm = FileManager.default, r = SiteSync.root
                try? fm.removeItem(at: r.appending(path: "drafts")); try? fm.createDirectory(at: r.appending(path: "drafts"), withIntermediateDirectories: true)
                if !theirs { for f in ["sync.json", "my-glyphs.json", "disabled.json"] { try? fm.removeItem(at: r.appending(path: f)) }; sync.forgetOldPassword() }
            }
            sort(); reload()
            Task { await sync.run() }
            return nil
        } catch { return SiteSync.explain(error as? SyncFailure ?? .server) }
    }
    /// 退出。都传上去了才清掉手机里的，没传完就留着，下次登录接着传
    func signOut() async -> String? {
        flush(); await sync.run()
        let left = sync.waiting, h = sync.home
        await sync.signOut()
        sync.enter(nil); drafts = readDrafts(); reload()
        if !left { try? FileManager.default.removeItem(at: h) }
        return left ? "有些改动还没传上去，先留在这台手机里。重新登录会接着传。" : nil
    }
    /// 旧版本连过网站的：用那个密码登录一次，以后就走账号
    func upgrade() async {
        guard sync.account == nil, let p = sync.oldPassword else { return }
        _ = await signIn("admin", p)
    }
    private func reload() {
        loadHands(); users = sync.journal.userGlyphs
        library = Self.shelf(bones, own: own, sync.journal, version: library.version + 1); refresh()
    }

    // MARK: 稿子的收发
    private func wire() {
        let s = sync.drafts
        s.body = { [weak self] k in UUID(uuidString: k).flatMap { self?.draft($0)?.body } }
        s.put = { [weak self] k, b in
            guard let self, let id = UUID(uuidString: k) else { return }
            var d = Draft(id, b); d.style.hand = d.style.hand?.tidied(bones)
            saving[id]?.cancel(); saving[id] = nil
            if let i = drafts.firstIndex(where: { $0.id == id }) { drafts[i] = d } else { drafts.append(d); sort() }
            write(d)
            if open?.id == id { open?.load(d) }
        }
        s.drop = { [weak self] k in
            guard let self, let id = UUID(uuidString: k) else { return }
            if open?.id == id { notice = "这份稿子在别的设备上删掉了" }
            forget(id)
        }
        s.split = { [weak self] o, n, b in
            guard let self, let was = UUID(uuidString: o), let id = UUID(uuidString: n) else { return }
            let d = Draft(id, b); drafts.append(d); write(d); sort()
            if let p = open, p.id == was { p.id = id; p.move(id) }
            notice = "两台设备都改了“\(String((b.name ?? "").dropLast(4).prefix(10)))”，两份都留着"
        }
        s.trouble = { [weak self] in self?.notice = $0 }
    }

    // MARK: 字库
    func addGlyph(_ c: String, strokes: [[Double]]) {
        let g = UserGlyph(id: "u" + UUID().uuidString.prefix(8).lowercased(), c: c, s: strokes)
        users.append(g); library.insert(g); refresh(); sync.add(g)
    }
    func removeGlyph(_ g: Glyph) {
        users.removeAll { $0.id == g.id }; library.remove(id: g.id, char: g.char); refresh(); sync.remove(g.id)
    }
    func setDisabled(_ g: Glyph, _ off: Bool) {
        library.setDisabled(g.id, off); refresh(); sync.set(g.id, off: off)
    }
    // MARK: 字迹
    func save(_ h: SavedHand) { sync.save(h); loadHands() }
    func removeHand(_ id: String) { sync.removeHand(id); loadHands() }
    private func loadHands() {
        let n = sync.journal.savedHands.map { h in var h = h; h.hand = h.hand.tidied(bones); return h }
        if n != hands { hands = n }
    }

    /// 同步后，把网站上的改动用到字库里
    private func adopt() {
        loadHands()
        let now = sync.journal.userGlyphs, off = sync.journal.disabled, ids = Set(now.map(\.id)), had = Set(users.map(\.id))
        guard ids != had || off != library.disabled else { return }
        var l = library
        for g in users where !ids.contains(g.id) { l.remove(id: g.id, char: g.c) }
        for g in now where !had.contains(g.id) { l.insert(g) }
        for id in l.disabled.symmetricDifference(off) { l.setDisabled(id, off.contains(id)) }
        users = now; library = l; refresh()
    }
    private func refresh() {
        quill.library = library; bench.library = library
        let l = library
        Task { await press.update(l) }
    }
}

enum Sample {
    /// 截图检查用：斜线里有东西的图
    static let shaded = #"""
    衬底和两个区
    @draw 图="衬底"
    rect (4,2) 8 4 fill
    A = box (2,2) "A" w=1.6 h=1.2
    Q = circle (5,1) 0.5
    wire A.e (6,3)
    @end
    后面还有一行字。
    """#
    /// 截图检查用：带图的一页
    static let figure = #"""
    放大电路

    2-1　图示共射放大电路，求静态工作点。
    @draw 图="图 1 共射放大电路"
    Q = npn (4,3)
    R (1,6) (1,3) "R_{B1}"
    R (1,3) (1,0) "R_{B2}"
    wire (1,3) Q.b
    R (4.3,6) Q.c "R_C"
    R Q.e (4.3,0) "R_E"
    wire (1,6) (4.3,6)
    wire (1,0) (4.3,0)
    vcc (2.6,6)
    gnd (2.6,0)
    dot (1,3)
    @end
    $$U_B=\frac{R_{B2}}{R_{B1}+R_{B2}}V_{CC}$$
    画出输出波形：
    @draw
    axes x=0:13 y=-1.6:1.6 xlabel="$t$" ylabel="$u_o$"
    plot sin(x)*exp(-x/9) "$u_o$"
    @end
    学生签名：
    """#

    static let text = #"""
    手迹

    1-1　求函数 $f(x)=x^2\ln x$ 的极值。
    解：定义域为 $x>0$，先求导
    $$f'(x)=2x\ln x+x=x(2\ln x+1)$$
    令 $f'(x)=0$，得 $x_0=\frac{1}{\sqrt{e}}$
    ① 当 $0<x<x_0$ 时，$f'(x)<0$，函数单调减
    ② 当 $x>x_0$ 时，$f'(x)>0$，函数单调增
    $$\Rightarrow \boxed{f(x_0)=-\frac{1}{2e}}$$
    故 $x_0$ 为极小值点。

    1-2　真空中 $\vec{E}=E_m\cos(\omega t-kz)\vec{e}_x$，求平均功率流密度。
    $$\langle\vec{S}\rangle=\frac{1}{T}\int_0^T\vec{E}\times\vec{H}\,dt=\frac{E_m^2}{2\eta_0}\vec{e}_z$$
    """#
}

extension View {
    /// 重命名的小窗口。清空就用回第一行
    func renaming(_ target: Binding<Draft?>, done: @escaping (Draft, String?) -> Void) -> some View { modifier(Renaming(target: target, done: done)) }
}
private struct Renaming: ViewModifier {
    @Binding var target: Draft?
    let done: (Draft, String?) -> Void
    @State private var text = ""
    @State private var open = false
    func body(content: Content) -> some View {
        content
            .onChange(of: target?.id) { _, id in if id != nil { text = target?.title ?? ""; open = true } }
            .alert("重命名", isPresented: $open, presenting: target) { d in
                TextField(d.firstLine, text: $text)
                Button("取消", role: .cancel) { target = nil }
                Button("好") { let n = Draft.tidy(text); done(d, n == d.firstLine && d.name == nil ? nil : n); target = nil }
            } message: { _ in Text("清空的话，就用第一行当名字。") }
            .onChange(of: open) { _, o in if !o { target = nil } }
    }
}
