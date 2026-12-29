import CommonCrypto
import Security
import SwiftUI

/// The keychain, and the slow sum a password goes through.
private enum Vault {
    private static let base: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "fun.kkpcenluv.cidian.account", kSecAttrAccount: "account"]
    static func read() -> Account? {
        var query = base, found: CFTypeRef?; query[kSecReturnData] = true
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(Account.self, from: data)
    }
    static func write(_ account: Account?) {
        SecItemDelete(base as CFDictionary)
        guard let account, let data = try? JSONEncoder().encode(account) else { return }
        var query = base; query[kSecValueData] = data; query[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }
    static func derive(_ password: String, _ salt: String) -> String? {
        let password = Array(password.utf8).map(CChar.init(bitPattern:)), salt = Array(salt.utf8); var out = [UInt8](repeating: 0, count: 32)
        let result = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &out, out.count)
        return result == kCCSuccess ? out.map { String(format: "%02x", $0) }.joined() : nil
    }
}
/// Follows no redirects, so the token never goes to another site.
private final class Straight: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

/// Keeps the word sheet the same on every device signed in to the same account.
@MainActor @Observable final class Sync {
    enum State: Equatable { case idle, working, done(Date), failed(String) }
    private(set) var account: Account?
    /// The site no longer takes the token. Everything is still here; signing in again carries on.
    private(set) var expired = false
    private(set) var state = State.idle
    @ObservationIgnored weak var shelf: Shelf?
    @ObservationIgnored private var later: Task<Void, Never>?
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var again = false
    private let site = Site()
    private let session: URLSession = {
        let set = URLSessionConfiguration.ephemeral; set.timeoutIntervalForResource = 60
        #if DEBUG
        if Pretend.on { set.protocolClasses = [Pretend.self] }
        #endif
        return URLSession(configuration: set, delegate: Straight(), delegateQueue: nil)
    }()

    init() {
        #if DEBUG
        if Pretend.on { return }
        #endif
        account = Vault.read()
    }

    private func send(_ call: URLRequest) async throws -> (Int, Data) {
        do { let (data, response) = try await session.data(for: call); return ((response as? HTTPURLResponse)?.statusCode ?? 0, data) }
        catch {
            if Task.isCancelled { throw CancellationError() }
            let why = switch (error as? URLError)?.code {
            case .notConnectedToInternet, .dataNotAllowed: "没有网，或者没允许“词典”用网络"
            case .timedOut: "等太久没有回应"
            case .cannotFindHost, .dnsLookupFailed: "找不到地址"
            case .secureConnectionFailed: "安全连接没建起来"
            default: "传到一半断了"
            }
            throw Site.Failure.offline("连不上网站：\(why)。过一会儿会自动再试。")
        }
    }
    func signIn(_ name: String, _ password: String) async throws {
        let site = site
        guard let call = await Task.detached(priority: .userInitiated, operation: { site.signIn(name, password, derive: Vault.derive) }).value else { throw Site.Failure.said("这个密码用不了。") }
        let (status, data) = try await send(call), made = try Site.read(Account.self, status, data)
        expired = false; account = made; Vault.write(made); shelf?.enter(made.uid)
        Task { await run() }
    }
    func signOut() {
        guard let gone = account else { return }
        later?.cancel(); running?.cancel(); running = nil; again = false
        account = nil; expired = false; state = .idle; Vault.write(nil)
        Task { _ = try? await send(site.signOut(gone)) }
    }

    /// Something changed here: up it goes in a moment, with whatever else is tapped until then.
    func touch() {
        guard account != nil else { return }
        later?.cancel(); later = Task { try? await Task.sleep(for: .seconds(1.2)); if !Task.isCancelled { await run() } }
    }
    /// While the app is on screen, looks for news every so often. On the way out, what is left goes up at once.
    func watch(_ on: Bool) {
        watching?.cancel(); watching = nil
        if on { watching = Task { while !Task.isCancelled { if shelf?.ledger != nil { await run() }; try? await Task.sleep(for: .seconds(shelf?.ledger == nil ? 0.5 : 20)) } } }
        else if account != nil, shelf?.ledger?.dirty == true {
            later?.cancel(); let app = UIApplication.shared; var pass = UIBackgroundTaskIdentifier.invalid
            pass = app.beginBackgroundTask { app.endBackgroundTask(pass) }
            Task { await run(); app.endBackgroundTask(pass) }
        }
    }
    func run() async {
        if let running { again = true; await running.value; return }
        guard account != nil, !expired, shelf?.ledger != nil else { return }
        let task = Task { await once() }; running = task; await task.value; if running == task { running = nil }
        if again { again = false; if case .failed = state { return }; await run() }
    }
    private func once() async {
        guard let me = account, let ledger = shelf?.ledger else { return }
        if case .done = state, !ledger.dirty {} else { state = .working }
        do {
            let site = site, call = await Task.detached { site.sync(ledger, me) }.value
            var tries = 0, reply: (Int, Data)?
            while reply == nil {
                do { reply = try await send(call) } catch Site.Failure.offline(let why) { tries += 1; if tries > 2 { throw Site.Failure.offline(why) }; try await Task.sleep(for: .seconds(Double(tries) * 0.9)) }
            }
            let (status, data) = reply!, answer = try await Task.detached { try Site.read(Ledger.Answer.self, status, data) }.value
            guard account == me else { return }
            shelf?.take(answer, sent: ledger.dirty ? ledger.journal : nil); state = .done(.now)
        } catch let failure as Site.Failure {
            guard account == me else { return }
            if failure == .signedOut { expired = true }; state = .failed(failure.text)
        } catch { if account == me { state = .idle } }
    }
}

/// Signing in, and afterwards how the syncing is going.
struct AccountSheet: View {
    @Environment(Shelf.self) private var shelf
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var password = ""
    @State private var busy = false
    @State private var problem: String?
    @State private var leaving = false
    @FocusState private var focus: Int?
    private var sync: Sync { shelf.sync }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) { if sync.account != nil, !sync.expired { signed } else { form } }
                    .foregroundStyle(Color.ink).frame(maxWidth: 420).frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 20)
            }
            .page().scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
            .navigationTitle("同步").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") } }
        }
        .onAppear { name = sync.account?.name ?? "" }
    }

    @ViewBuilder private var form: some View {
        Text(sync.expired ? "登录过期了，重新登录就会接着同步" : "用“手迹”的账号登录").font(.system(size: 15)).foregroundStyle(Color.soft).padding(.bottom, 6)
        Group {
            TextField("账号", text: $name).textContentType(.username).focused($focus, equals: 0).submitLabel(.next).onSubmit { focus = 1 }
            SecureField("密码", text: $password).textContentType(.password).focused($focus, equals: 1).submitLabel(.go).onSubmit(go)
        }
        .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(busy).font(.system(size: 16)).padding(.horizontal, 16).frame(height: 50).background(Color.tile, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        Button(action: go) { ZStack { Text("登录").opacity(busy ? 0 : 1); if busy { ProgressView().tint(Color.paper) } } }.buttonStyle(SolidButton()).disabled(!ready && !busy).padding(.top, 4).accessibilityIdentifier("sign in")
        Text(problem ?? "登录后，单词表、忘记标记和选的意思会在手机和平板之间保持一致").font(.system(size: 14)).lineSpacing(4).multilineTextAlignment(.center).foregroundStyle(problem == nil ? Color.soft : Color.ink).padding(.top, 6)
    }
    private var ready: Bool { !busy && !password.isEmpty && !name.trimmingCharacters(in: .whitespaces).isEmpty }
    private func go() {
        guard ready else { return }
        focus = nil; busy = true; problem = nil
        Task {
            do { try await sync.signIn(name, password); password = ""; Haptic.tap() } catch { problem = (error as? Site.Failure)?.text ?? "没登录上，再试一次。" }
            busy = false
        }
    }

    @ViewBuilder private var signed: some View {
        Text(sync.account?.name ?? "").font(.system(size: 22, weight: .semibold)).padding(.bottom, 8)
        VStack(spacing: 0) {
            line("单词表", shelf.deck.cards.count); Rectangle().fill(Color.line).frame(height: 0.5)
            line("忘了", shelf.deck.forgotten.count); Rectangle().fill(Color.line).frame(height: 0.5)
            line("选过意思", shelf.deck.picks.count)
        }.padding(.horizontal, 18).background(Color.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        Group {
            switch sync.state {
            case .idle: Text(" ")
            case .working: Text("正在同步")
            case .done(let time): Text("\(time.formatted(date: .omitted, time: .shortened)) 已同步")
            case .failed(let why): Text(why).foregroundStyle(Color.ink)
            }
        }.font(.system(size: 14)).monospacedDigit().foregroundStyle(Color.soft).multilineTextAlignment(.center).padding(.vertical, 8).accessibilityIdentifier("state")
        Button("立即同步") { Haptic.tap(); Task { await sync.run() } }.buttonStyle(SolidButton()).disabled(sync.state == .working)
        Button { leaving = true } label: { Text("退出登录").font(.system(size: 15)).foregroundStyle(Color.soft).frame(maxWidth: .infinity, minHeight: 48) }.buttonStyle(PressStyle())
            .confirmationDialog("退出后单词表会留在这台设备上，只是不再同步。", isPresented: $leaving, titleVisibility: .visible) { Button("退出登录", role: .destructive) { sync.signOut() } }
    }
    private func line(_ name: String, _ count: Int) -> some View { HStack { Text(name).font(.system(size: 16)); Spacer(); Text("\(count) 词").font(.system(size: 15)).monospacedDigit().foregroundStyle(Color.soft) }.frame(height: 52).accessibilityElement(children: .combine) }
}

#if DEBUG
/// Both sites, played on the device for the interface tests: "nobody" cannot sign in, and a tablet has already marked the first word as forgotten.
final class Pretend: URLProtocol, @unchecked Sendable {
    static let on = ProcessInfo.processInfo.arguments.contains("-pretend")
    nonisolated(unsafe) private static var sheet = Journal()
    nonisolated(unsafe) private static var rev = 0
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream { stream.open(); var part = [UInt8](repeating: 0, count: 65536); while case let n = stream.read(&part, maxLength: part.count), n > 0 { body.append(contentsOf: part[0..<n]) } }
        var status = 200, answer = Data("{}".utf8)
        switch request.url!.path {
        case "/api/login":
            if String(decoding: body, as: UTF8.self).contains("nobody") { status = 401; answer = Data(#"{"error":"账号或密码不对"}"#.utf8) }
            else { answer = Data(#"{"ok":1,"token":"\#(String(repeating: "a", count: 64))","uid":"test","name":"Kael","admin":false}"#.utf8) }
        case "/api/sheet":
            if request.httpMethod == "POST", var sent = try? JSONDecoder().decode(Journal.self, from: body) {
                if Self.rev == 0, let first = sent.deck.cards.first { var deck = sent.deck; deck.forgotten.insert(first); sent.record(deck) }
                sent.merge(Self.sheet); Self.sheet = sent; Self.rev += 1
            }
            struct Out: Encodable { var rev: Int, doc: Journal }
            answer = (try? JSONEncoder().encode(Out(rev: Self.rev, doc: Self.sheet))) ?? answer
        default: break
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer); client?.urlProtocolDidFinishLoading(self)
    }
}
#endif
