import SwiftUI
import Observation
import Security

/// 网站密码放在钥匙串里
private enum Vault {
    private static let base: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.kael.shouji.site", kSecAttrAccount: "password"]
    static func read() -> String? {
        var q = base, r: CFTypeRef?
        q[kSecReturnData] = true
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    @discardableResult static func write(_ s: String?) -> Bool {
        SecItemDelete(base as CFDictionary)
        guard let s else { return true }
        var q = base
        q[kSecValueData] = Data(s.utf8)
        q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}

/// 不跟随跳转，免得把密码带到别的网站
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest q: URLRequest, completionHandler done: @escaping (URLRequest?) -> Void) { done(nil) }
}

/// 和网页版互通补写的字
@MainActor @Observable
final class SiteSync {
    enum State: Equatable { case off, working, done(Date), failed(String) }
    private(set) var state: State = .off
    private(set) var journal: SyncJournal
    /// 钥匙串用不了时，密码只在这次打开期间有效
    private(set) var forgetful = false
    var address: String { didSet { UserDefaults.standard.set(address, forKey: "site") } }
    var connected: Bool { password != nil }

    @ObservationIgnored var changed: () -> Void = {}
    private var password: String?
    @ObservationIgnored private var later: Task<Void, Never>?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
    private static let file = URL.documentsDirectory.appending(path: "sync.json")

    /// users、disabled：还没有同步记录时，把已有的内容登记进来
    init(users: [UserGlyph], disabled: Set<String>) {
        address = UserDefaults.standard.string(forKey: "site") ?? "shouji.kkpcenluv.fun"
        if let d = try? Data(contentsOf: Self.file), let j = try? JSONDecoder().decode(SyncJournal.self, from: d) { journal = j } else {
            var j = SyncJournal()
            for (i, g) in users.enumerated() { j.add(g, at: Double(i + 1)) }
            for id in disabled { j.set(id, off: true, at: 1) }
            journal = j
        }
        password = Vault.read()
    }

    // MARK: 本机的改动
    func add(_ g: UserGlyph) { journal.add(g); touch() }
    func remove(_ id: String) { journal.remove(id); touch() }
    func set(_ id: String, off: Bool) { journal.set(id, off: off); touch() }
    func save(_ h: SavedHand) { journal.save(h); touch() }
    func removeHand(_ id: String) { journal.removeHand(id); touch() }
    private func save() { try? JSONEncoder().encode(journal).write(to: Self.file, options: .atomic) }
    private func touch() {
        save()
        later?.cancel()
        later = Task { try? await Task.sleep(for: .seconds(1.2)); if !Task.isCancelled { await run() } }
    }

    // MARK: 连接
    func connect(_ p: String) async {
        password = p
        await run()
        if case .done = state { forgetful = !Vault.write(p) } else { password = Vault.read() }
    }
    func disconnect() { later?.cancel(); password = nil; Vault.write(nil); state = .off }

    private func send(_ q: URLRequest) async throws -> Data {
        do {
            let (d, r) = try await session.data(for: q)
            try SyncServer.check((r as? HTTPURLResponse)?.statusCode ?? 0)
            return d
        } catch let e as SyncFailure { throw e } catch { throw SyncFailure.offline }
    }

    func run() async {
        guard let password else { return }
        if running { again = true; return }
        running = true
        defer { running = false; if again { again = false; Task { await run() } } }
        state = .working
        do {
            guard let site = SyncServer(address: address, password: password) else { throw SyncFailure.address }
            for k in SyncKind.allCases {
                for p in journal.pending(k) {
                    _ = try await send(site.request("\(k.rawValue)/\(p.id)", put: p.body))
                    journal.confirm(k, p.id, at: p.at)
                }
                let d = try await send(site.request(k.rawValue))
                do { try journal.merge(k, d) } catch { throw SyncFailure.server }
            }
            save(); changed()
            state = self.password == nil ? .off : .done(Date())
        } catch {
            save()
            state = .failed(Self.explain(error as? SyncFailure ?? .server))
        }
    }
    private static func explain(_ e: SyncFailure) -> String {
        switch e {
        case .password: "密码不对。"
        case .busy: "网站暂时忙不过来，过一会儿会自动再试。"
        case .server: "网站返回的内容不对，检查一下网址。"
        case .offline: "连不上网站。联网后会自动再试。"
        case .address: "网址不对，要以 https 开头。"
        }
    }
}

struct SyncView: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @FocusState private var typing: Bool

    var body: some View {
        @Bindable var sync = studio.sync
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("补写的字和存下来的字迹，会在 App 和网站之间保持一致。文稿不会上传。")
                    .font(.system(size: 15)).foregroundStyle(Tone.quiet).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    field("网址") { TextField("shouji.kkpcenluv.fun", text: $sync.address).keyboardType(.URL).disabled(sync.connected) }
                    if !sync.connected {
                        Divider().padding(.leading, 70)
                        field("密码") { SecureField("管理员密码", text: $password).textContentType(.password).focused($typing).submitLabel(.go).onSubmit(connect) }
                    }
                }
                .background(Tone.sheet, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                status(sync)
                Spacer(minLength: 0)
                if sync.connected {
                    HStack(spacing: 14) {
                        Button("断开") { sync.disconnect(); password = "" }.font(.system(size: 17, weight: .medium)).foregroundStyle(Tone.ink)
                            .frame(width: 104, height: 54).contentShape(Capsule()).buttonStyle(.plain).glass(Capsule())
                        main("立即同步") { Task { await sync.run() } }
                    }
                } else { main("连接", action: connect).disabled(password.isEmpty).opacity(password.isEmpty ? 0.35 : 1) }
            }
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 14)
            .background(Tone.ground.ignoresSafeArea())
            .navigationTitle("和网站同步").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") } }
        }
        .presentationDetents([.medium, .large])
    }

    private func connect() {
        guard !password.isEmpty else { return }
        typing = false
        let p = password
        Task { await studio.sync.connect(p); if studio.sync.connected { password = "" } }
    }
    private func field<C: View>(_ name: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 14) { Text(name).frame(width: 38, alignment: .leading); c() }.font(.system(size: 16)).padding(.horizontal, 18).frame(height: 54)
    }
    private func main(_ t: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(t).font(.system(size: 17, weight: .semibold)).foregroundStyle(Tone.reverse).frame(maxWidth: .infinity).frame(height: 54).contentShape(Capsule()) }
            .buttonStyle(.plain).glass(Capsule(), solid: true)
    }
    @ViewBuilder private func status(_ s: SiteSync) -> some View {
        Group {
            switch s.state {
            case .off: if s.connected { Text("已连接。") }
            case .working: HStack(spacing: 8) { ProgressView().controlSize(.small); Text("正在同步") }
            case .done(let d): Text("\(d.formatted(date: .omitted, time: .shortened)) 已同步，共 \(s.journal.userGlyphs.count) 个补写的字，\(s.journal.savedHands.count) 种字迹。" + (s.forgetful ? "这台手机存不了密码，下次打开要重新输入。" : ""))
            case .failed(let m): Text(m).foregroundStyle(Tone.ink)
            }
        }
        .font(.system(size: 14)).foregroundStyle(Tone.quiet)
    }
}
