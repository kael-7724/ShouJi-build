import SwiftUI
import Observation
import Security
import CommonCrypto

/// 钥匙串
enum Vault {
    private static func base(_ k: String) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.kael.shouji.site", kSecAttrAccount: k] }
    static func read(_ k: String) -> Data? {
        var q = base(k), r: CFTypeRef?
        q[kSecReturnData] = true
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }
    @discardableResult static func write(_ k: String, _ d: Data?) -> Bool {
        SecItemDelete(base(k) as CFDictionary)
        guard let d else { return true }
        var q = base(k)
        q[kSecValueData] = d
        q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    /// 密码算 60 万次，和网页版登录时一样
    static func derive(_ password: String, _ salt: String) -> String? {
        let p = Array(password.utf8).map(CChar.init(bitPattern:)), s = Array(salt.utf8)
        var out = [UInt8](repeating: 0, count: 32)
        let r = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), p, p.count, s, s.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &out, out.count)
        return r == kCCSuccess ? out.map { String(format: "%02x", $0) }.joined() : nil
    }
}

/// 不跟随跳转，免得把令牌带到别的网站
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest q: URLRequest, completionHandler done: @escaping (URLRequest?) -> Void) { done(nil) }
}

/// 账号，和跟着账号走的东西：稿子、补写的字、字迹。每个账号在手机上有自己的文件夹，换账号不会混
@MainActor @Observable
final class SiteSync {
    enum State: Equatable { case off, working, done(Date), failed(String) }
    private(set) var state: State = .off
    /// 要传的多时，传到第几个了
    private(set) var progress: String?
    private(set) var account: Account?
    /// 登录过期了：东西都还在，重新登录就接着传
    private(set) var expired = false
    /// 钥匙串用不了时，只在这次打开期间有效
    private(set) var forgetful = false
    private(set) var journal: SyncJournal
    @ObservationIgnored private(set) var drafts: DraftSync
    /// 正在改版面时先不收，免得改到一半被换掉
    @ObservationIgnored var hold = false { didSet { if !hold, oldValue { touch() } } }
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored var rewire: () -> Void = {}

    @ObservationIgnored private var later: Task<Void, Never>?
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var again = false
    @ObservationIgnored private var session = SiteSync.connect()
    private static func connect() -> URLSession {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForResource = 60 // 网很差时也别一直等
        #if DEBUG
        if Stage.mock { c.protocolClasses = [MockSite.self] }
        #endif
        return URLSession(configuration: c, delegate: NoRedirect(), delegateQueue: nil)
    }
    private static let address: String = {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-site"), i + 1 < a.count { return a[i + 1] }
        #endif
        return "shouji.kkpcenluv.fun"
    }()
    private static var server: SyncServer? {
        #if DEBUG
        SyncServer(address: address, allowPlain: true)
        #else
        SyncServer(address: address)
        #endif
    }

    // MARK: 文件夹
    static let root = URL.documentsDirectory
    static func home(_ a: Account?) -> URL { a.map { root.appending(path: "acct/\($0.uid)") } ?? root }
    var home: URL { Self.home(account) }
    private static func read<T: Decodable>(_ u: URL) -> T? { (try? Data(contentsOf: u)).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    private static func open(_ a: Account?) -> (SyncJournal, DraftSync) {
        let h = home(a); try? FileManager.default.createDirectory(at: h.appending(path: "drafts"), withIntermediateDirectories: true)
        let f = h.appending(path: "ledger.json")
        return (read(h.appending(path: "sync.json")) ?? SyncJournal(), DraftSync(read(f) ?? .init()) { try? JSONEncoder().encode($0).write(to: f, options: .atomic) })
    }

    init() {
        #if DEBUG
        if Stage.mock { MockSite.fresh() }
        #endif
        let a = Vault.read("account").flatMap { try? JSONDecoder().decode(Account.self, from: $0) }
        let o = Self.open(a)
        account = a; journal = o.0; drafts = o.1
        // 很早的版本把字单独存着
        if a == nil, !FileManager.default.fileExists(atPath: Self.root.appending(path: "sync.json").path) {
            let g: [UserGlyph] = Self.read(Self.root.appending(path: "my-glyphs.json")) ?? [], off: Set<String> = Self.read(Self.root.appending(path: "disabled.json")) ?? []
            for (i, g) in g.enumerated() { journal.add(g, at: Double(i + 1)) }
            for id in off where !id.contains("-") { journal.set(id, off: true, at: 1) }
        }
    }
    /// 旧版本是只填管理员密码连上的
    var oldPassword: String? { Vault.read("password").flatMap { String(data: $0, encoding: .utf8) } }
    func forgetOldPassword() { Vault.write("password", nil) }

    // MARK: 本机的改动
    func add(_ g: UserGlyph) { journal.add(g); store(); touch() }
    func remove(_ id: String) { journal.remove(id); store(); touch() }
    func set(_ id: String, off: Bool) { journal.set(id, off: off); store(); touch() }
    func save(_ h: SavedHand) { journal.save(h); store(); touch() }
    func removeHand(_ id: String) { journal.removeHand(id); store(); touch() }
    func absorb(_ o: SyncJournal) { journal.absorb(o); store() }
    private func store() { try? JSONEncoder().encode(journal).write(to: home.appending(path: "sync.json"), options: .atomic) }
    /// 稍等一下再传，连着改的并成一次
    func touch() {
        guard account != nil else { return }
        later?.cancel()
        later = Task { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled { await run() } }
    }
    var waiting: Bool { drafts.waiting > 0 || journal.waiting }

    // MARK: 账号
    private func send(_ q: URLRequest) async throws -> (Int, Data) {
        do { let (d, r) = try await session.data(for: q); return ((r as? HTTPURLResponse)?.statusCode ?? 0, d) } catch { why = Self.reason(error); throw SyncFailure.offline }
    }
    /// 上一次连不上是为什么
    @ObservationIgnored private var why = ""
    private static func reason(_ e: Error) -> String {
        let c = (e as? URLError)?.code ?? .unknown
        return switch c {
        case .notConnectedToInternet, .dataNotAllowed: "手机没有网，或者没允许“手迹”用网络"
        case .timedOut: "等太久没有回应"
        case .networkConnectionLost: "传到一半断了"
        case .cannotFindHost, .dnsLookupFailed: "找不到网站地址"
        case .secureConnectionFailed: "安全连接没建起来"
        default: "代号 \((e as NSError).code)"
        }
    }
    func signIn(_ name: String, _ password: String, invite: String?) async throws -> Account {
        guard let s = Self.server else { throw SyncFailure.address }
        let made = await Task.detached(priority: .userInitiated) { s.signIn(name, password, invite: invite, derive: Vault.derive) }.value
        guard let q = made else { throw SyncFailure.server }
        var n = 0
        while true {
            do { let (c, d) = try await send(q); return try SyncServer.signedIn(c, d) }
            catch SyncFailure.offline {
                // 登录断了可以再试；注册不行，免得注册两遍
                n += 1; guard invite == nil, n < 3 else { throw SyncFailure.said("连不上网站：\(why)。") }
                let used = session; session = Self.connect(); used.finishTasksAndInvalidate(); try? await Task.sleep(for: .seconds(1))
            }
        }
    }
    /// 换到这个账号的文件夹。nil 是没登录
    func enter(_ a: Account?) {
        later?.cancel(); running?.cancel()
        let same = a != nil && a?.uid == account?.uid
        account = a; expired = false; state = .off
        let ok = Vault.write("account", a.flatMap { try? JSONEncoder().encode($0) }); forgetful = a != nil && !ok
        if !same { let o = Self.open(a); journal = o.0; drafts = o.1; rewire() }
    }
    func signOut() async {
        guard let a = account, let s = Self.server else { return }
        _ = try? await send(s.request("POST", "logout", token: a.token, body: Data("{}".utf8)))
    }

    // MARK: 同步
    func run() async {
        if let r = running { again = true; await r.value; return }
        guard account != nil, !expired, !hold else { return }
        let t = Task { await once() }
        running = t; await t.value; running = nil
        // 失败了就停一停，让人看清原因；半分钟后会自动再试
        if again { again = false; if case .failed = state { return }; await run() }
    }
    private func call(_ a: Account, _ s: SyncServer, _ m: String, _ p: String, _ b: Data?) async throws -> (Int, Data) {
        // 传到一半换了账号，就停下，别把东西写到新账号里
        guard account == a else { throw CancellationError() }
        // 断一次不算数：换条新连接再试，最多四次。同一份东西传两遍，网站会认出来
        var q = s.request(m, p, token: a.token, body: b), n = 0, r = (0, Data())
        while true {
            q.timeoutInterval = n == 0 ? 12 : 20
            let used = session
            do { r = try await send(q); break } catch {
                n += 1; guard account == a else { throw CancellationError() }
                guard n < 4 else { throw error }
                if session === used { session = Self.connect(); used.finishTasksAndInvalidate() }
                if progress == nil { progress = "网络不稳，正在重试" }
                try? await Task.sleep(for: .seconds(Double(n) * 0.8))
                guard account == a else { throw CancellationError() }
            }
        }
        if progress == "网络不稳，正在重试" { progress = nil }
        guard account == a else { throw CancellationError() }
        if r.0 == 401 { throw SyncFailure.signedOut }
        return r
    }
    private func once() async {
        guard let a = account, let s = Self.server else { return }
        state = .working; defer { progress = nil }
        do {
            // 稿子最要紧，先传
            drafts.net = { [unowned self] m, p, b in try await call(a, s, m, p, b) }
            try await drafts.run()
            for k in SyncKind.allCases {
                // 先看网站上有什么，已经有的就不再传
                let (c, d) = try await call(a, s, "GET", k.rawValue, nil); try SyncServer.check(c, d)
                do { try journal.merge(k, d) } catch { throw SyncFailure.server }
                store(); changed()
                try await upload(k, a, s)
            }
            store()
            state = .done(Date())
        } catch is CancellationError { state = .off } catch {
            guard account == a else { return }
            store()
            let e = error as? SyncFailure ?? .server
            if e == .signedOut { expired = true }
            state = .failed(e == .offline ? "连不上网站：\(why)。过一会儿会自动再试。" : Self.explain(e))
        }
    }
    /// 几条一起传，传好一批存一次；中途断了，下次接着传剩下的
    private func upload(_ k: SyncKind, _ a: Account, _ s: SyncServer) async throws {
        let all = journal.pending(k); var done = 0
        while done < all.count {
            if all.count > 5 { progress = "正在上传\(k == .hands ? "字迹" : "补写的字") \(done)/\(all.count)" }
            let batch = all[done..<min(done + 6, all.count)]
            try await withThrowingTaskGroup(of: Void.self) { g in
                for p in batch { g.addTask { @MainActor in
                    let (c, d) = try await self.call(a, s, "PUT", "\(k.rawValue)/\(p.id)", p.body); try SyncServer.check(c, d)
                    self.journal.confirm(k, p.id, at: p.at)
                } }
                try await g.waitForAll()
            }
            done += batch.count; store()
        }
    }
    static func explain(_ e: SyncFailure) -> String {
        switch e {
        case .signedOut: "登录过期了，重新登录就会接着同步。"
        case .busy: "网站暂时忙不过来，过一会儿会自动再试。"
        case .server, .address: "网站的回应不对，过一会儿再试。"
        case .offline: "连不上网站。联网后会自动再试。"
        case .said(let s): s.hasSuffix("。") ? s : s + "。"
        }
    }
}

#if DEBUG
/// 测试用的假网站，规则和 worker.js 一样。只在带 -mock 启动时用，正式版里没有
final class MockSite: URLProtocol {
    private static let lock = NSLock()
    private static var clock = 1
    private static var docs: [String: (rev: Int, v: Data?)] = ["0b7e7d1e-0000-4000-8000-000000000001": (1, Data(#"{"v":1,"text":"网站上写的\n$x^2$","updated":1798000000000}"#.utf8))]
    private static var glyphs: [String: Data] = [:]
    static func fresh() {
        Vault.write("account", nil); Vault.write("password", nil)
        for n in ["drafts", "acct", "sync.json", "ledger.json"] { try? FileManager.default.removeItem(at: URL.documentsDirectory.appending(path: n)) }
        UserDefaults.standard.set(false, forKey: "welcomed")
        var j = SyncJournal(); for i in 1...400 { j.add(UserGlyph(id: "u\(i)", c: "一", s: [[0.1, 0.5, 1, 0.9, 0.5, 1]]), at: Double(i)) }
        try? JSONEncoder().encode(j).write(to: URL.documentsDirectory.appending(path: "sync.json"))
        for p in j.pending(.glyphs) where p.at <= 390 { glyphs[p.id] = p.body }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    private func body() -> Data {
        guard let s = request.httpBodyStream else { return request.httpBody ?? Data() }
        s.open(); defer { s.close() }
        var d = Data(), b = [UInt8](repeating: 0, count: 65536)
        while true { let n = s.read(&b, maxLength: b.count); if n <= 0 { break }; d.append(b, count: n) }
        return d
    }
    private static var count = 0
    override func startLoading() {
        // 每五次断一次线
        Self.lock.lock(); Self.count += 1; let cut = Self.count % 5 == 0 && request.url?.path.hasPrefix("/api/log") == false; Self.lock.unlock()
        if cut { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)); return }
        Thread.sleep(forTimeInterval: 0.15)
        Self.lock.lock(); defer { Self.lock.unlock() }
        let u = request.url!, id = u.lastPathComponent, c = URLComponents(url: u, resolvingAgainstBaseURL: false), m = request.httpMethod ?? "GET"
        func n(_ k: String) -> Int { c?.queryItems?.first { $0.name == k }.flatMap { Int($0.value ?? "") } ?? 0 }
        func doc(_ id: String, _ x: (rev: Int, v: Data?)) -> String { "{\"id\":\"\(id)\",\"rev\":\(x.rev),\"data\":\(x.v.map { String(decoding: $0, as: UTF8.self) } ?? "null")}" }
        var code = 200, out = "{\"ok\":1}"
        if u.path == "/api/login" {
            // 顺便对一下密码算得和网页一不一样：林Test / pass-word-123
            let b = (try? JSONSerialization.jsonObject(with: body())) as? [String: String]
            if b?["key"] == "e8c8fbf4d9545819624af45280149b4fff29e6d2cfa4cddca78c25cae8763e2f" { out = "{\"token\":\"\(String(repeating: "a", count: 64))\",\"uid\":\"mock\",\"name\":\"林Test\",\"admin\":false}" } else { code = 401; out = "{\"error\":\"账号或密码不对\"}" }
        } else if request.value(forHTTPHeaderField: "Authorization") == nil { code = 401 }
        else if u.path == "/api/drafts" { out = "{\"docs\":[\(Self.docs.filter { $0.value.rev > n("since") }.sorted { $0.value.rev < $1.value.rev }.map(doc).joined(separator: ","))],\"rev\":\(Self.clock),\"more\":false}" }
        else if u.path.hasPrefix("/api/drafts/") {
            let v = m == "DELETE" ? nil : body()
            if let o = Self.docs[id], o.rev != n("base"), o.v != v { code = 409; out = "{\"doc\":\(doc(id, o))}" } else { Self.clock += 1; Self.docs[id] = (Self.clock, v); out = "{\"rev\":\(Self.clock)}" }
        } else if u.path == "/api/glyphs" { out = "{\"docs\":[\(Self.glyphs.map { "{\"id\":\"\($0.key)\",\"data\":\(String(decoding: $0.value, as: UTF8.self))}" }.joined(separator: ","))]}" }
        else if u.path.hasPrefix("/api/glyphs/") { Self.glyphs[id] = body() }
        else if m == "GET" { out = "{\"docs\":[]}" }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: u, statusCode: code, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(out.utf8)); client?.urlProtocolDidFinishLoading(self)
    }
}
#endif
