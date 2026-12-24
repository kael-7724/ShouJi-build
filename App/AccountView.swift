import SwiftUI

/// 账号：没登录时是登录和注册，登录以后看同步得怎么样
struct AccountView: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    /// 第一次打开时：可以先不登录
    var welcome = false
    @State private var name = ""
    @State private var password = ""
    @State private var again = ""
    @State private var invite = ""
    @State private var registering = false
    @State private var busy = false
    @State private var problem: String?
    @State private var leaving = false
    @State private var mark: Hand?
    @FocusState private var focus: Field?
    private enum Field: Hashable { case name, password, again, invite }

    private var signedIn: Bool { studio.sync.account != nil && !studio.sync.expired }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    WrittenMark(text: "手迹", em: 84, hand: $mark).padding(.top, 26).padding(.bottom, 30)
                    if signedIn { info } else { form }
                }
                .frame(maxWidth: 420).frame(maxWidth: .infinity).padding(.horizontal, 26).padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
            .background(Tone.ground.ignoresSafeArea())
            .navigationTitle(signedIn ? "账号" : "").navigationBarTitleDisplayMode(.inline)
            .toolbar { if !welcome || signedIn { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") } } }
        }
        .onAppear {
            if mark == nil { mark = Hand.random(studio.bones)?.hand }
            if let a = studio.sync.account { name = a.name }
        }
        .interactiveDismissDisabled(busy)
    }

    // MARK: 登录
    private var form: some View {
        VStack(spacing: 12) {
            if studio.sync.expired { Text("登录过期了。稿子都还在，重新登录就接着同步。").font(.system(size: 15)).foregroundStyle(Tone.quiet).multilineTextAlignment(.center).padding(.bottom, 8) }
            row { TextField(registering ? "给自己起个账号名" : "账号", text: $name).textContentType(.username).focused($focus, equals: .name).submitLabel(.next).onSubmit { focus = .password } }
            row { SecureField(registering ? "密码，至少 8 位" : "密码", text: $password).textContentType(registering ? .newPassword : .password).focused($focus, equals: .password).submitLabel(registering ? .next : .go).onSubmit { if registering { focus = .again } else { go() } } }
            if registering {
                row { SecureField("再输一遍密码", text: $again).textContentType(.newPassword).focused($focus, equals: .again).submitLabel(.next).onSubmit { focus = .invite } }
                row { TextField("邀请码", text: $invite).focused($focus, equals: .invite).submitLabel(.go).onSubmit(go) }
            }
            Button(action: go) {
                ZStack { Text(registering ? "注册" : "登录").opacity(busy ? 0 : 1); if busy { ProgressView().tint(Tone.onSolid) } }
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(Tone.onSolid).frame(maxWidth: .infinity).frame(height: 56).background(Tone.solid, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(.plain).disabled(busy || !ready).opacity(ready ? 1 : 0.35).padding(.top, 6)
            Text(problem ?? " ").font(.system(size: 15)).foregroundStyle(Tone.ink).multilineTextAlignment(.center).frame(minHeight: 24).accessibilityHidden(problem == nil)
            quiet(registering ? "已有账号？去登录" : "没有账号？用邀请码注册") { withAnimation(.snappy(duration: 0.3)) { registering.toggle(); problem = nil } }
            if welcome { quiet("先不登录") { dismiss() } }
            Text("登录以后，稿子、补写的字和字迹会在手机、平板和网站之间保持一致。").font(.system(size: 13)).foregroundStyle(Tone.quiet).multilineTextAlignment(.center).padding(.top, 14)
        }
        .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(busy)
    }
    private var ready: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && (!registering || !again.isEmpty && !invite.isEmpty) }
    private func go() {
        guard ready, !busy else { return }
        problem = nil
        if registering {
            if password.count < 8 { problem = "密码至少 8 位。"; return }
            if password != again { problem = "两次密码不一样。"; return }
        }
        focus = nil; busy = true
        Task {
            problem = await studio.signIn(name, password, invite: registering ? invite : nil)
            busy = false
            if problem == nil { password = ""; again = ""; invite = ""; registering = false; if welcome { dismiss() } }
        }
    }
    private func row<C: View>(@ViewBuilder _ c: () -> C) -> some View { c().font(.system(size: 17)).padding(.horizontal, 24).frame(height: 56).background(Tone.sheet, in: Capsule()).overlay(Capsule().strokeBorder(Tone.hairline)) }
    private func quiet(_ t: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Text(t).font(.system(size: 15)).foregroundStyle(Tone.quiet).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle()) }.buttonStyle(.plain) }

    // MARK: 登录以后
    private var info: some View {
        let s = studio.sync
        return VStack(spacing: 14) {
            Text(s.account?.name ?? "").font(.system(size: 22, weight: .semibold)).padding(.bottom, 6)
            VStack(spacing: 0) {
                line("稿子", "\(studio.drafts.count) 份"); Divider().padding(.leading, 20)
                line("补写的字", "\(s.journal.glyphCount) 个"); Divider().padding(.leading, 20)
                line("字迹", "\(s.journal.savedHands.count) 种")
            }
            .background(Tone.sheet, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            status(s).frame(minHeight: 44)
            HStack(spacing: 14) {
                Button { leaving = true } label: { Text("退出登录").font(.system(size: 17, weight: .medium)).foregroundStyle(Tone.ink).frame(width: 128, height: 54).contentShape(Capsule()) }.buttonStyle(.plain).glass(Capsule()).disabled(busy)
                Button { Task { await s.run() } } label: { Text("立即同步").font(.system(size: 17, weight: .semibold)).foregroundStyle(Tone.reverse).frame(maxWidth: .infinity).frame(height: 54).contentShape(Capsule()) }.buttonStyle(.plain).glass(Capsule(), solid: true)
            }
        }
        .confirmationDialog("退出后，这台手机上看不到这个账号的稿子。重新登录就都回来。", isPresented: $leaving, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { busy = true; Task { problem = await studio.signOut(); busy = false } }
            Button("取消", role: .cancel) {}
        }
    }
    private func line(_ a: String, _ b: String) -> some View { HStack { Text(a); Spacer(); Text(b).foregroundStyle(Tone.quiet).monospacedDigit() }.font(.system(size: 16)).padding(.horizontal, 20).frame(height: 54).accessibilityElement(children: .combine) }
    @ViewBuilder private func status(_ s: SiteSync) -> some View {
        Group {
            switch s.state {
            case .off: Text(" ")
            case .working: HStack(spacing: 8) { ProgressView().controlSize(.small); Text(s.progress ?? "正在同步").monospacedDigit() }
            case .done(let d): Text("\(d.formatted(date: .omitted, time: .shortened)) 已同步。" + (s.forgetful ? "这台手机存不了登录，下次打开要重新登录。" : ""))
            case .failed(let m): Text(m).foregroundStyle(Tone.ink)
            }
        }
        .font(.system(size: 14)).foregroundStyle(Tone.quiet).multilineTextAlignment(.center)
    }
}
