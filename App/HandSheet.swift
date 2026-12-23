import SwiftUI

/// 造字迹：选骨架、调参数，或者随机来一个
struct HandSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.colorScheme) private var scheme
    @Binding var style: Style
    @State private var sure = false
    @State private var rolls = 0
    @State private var note: String?
    @State private var credits = false
    private static let names = "松风 青石 晚舟 白露 小满 山雀 竹影 冬青 远山 薄荷 星河 栗子 雨巷 云雀 橘灯 半夏 落雪 芒种 清溪 鹿鸣".split(separator: " ").map(String.init)

    private var saved: SavedHand? { studio.hands.first { $0.id == style.handID } }
    private var changed: Bool {
        guard let s = saved else { return true }
        return s.hand != style.hand || s.name != style.handName || s.touch != style.touch
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                mine
                luckButton
                if style.hand != nil { tune }
                footer
            }
            .padding(.top, 30).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        .tint(Tone.ink)
        .sensoryFeedback(.impact(weight: .medium), trigger: rolls)
        .sheet(isPresented: $credits) { CreditsView() }
        .alert(note ?? "", isPresented: .init(get: { note != nil }, set: { if !$0 { note = nil } })) { Button("好") {} }
        .onAppear { if Stage.name == "hand2" { style.wear(Hand(json: #"{"a":"zm","b":"yz","x":0.4,"l":"ka","k":77,"p":{"slant":0.3,"quirk":0.5}}"#), name: "晚舟") } }
    }

    // MARK: 存下来的
    private var mine: some View {
        VStack(alignment: .leading, spacing: 14) {
            row {
                if studio.own { card("我的笔迹", on: style.hand == nil) { style.wear(nil) } sample: { InkLabel(text: "永", em: 34).environment(\.inkHand, nil) } }
                ForEach(studio.hands) { h in
                    card(h.name.isEmpty ? "没取名" : h.name, on: style.hand != nil && style.handID == h.id) { style.wear(h.hand, touch: h.touch, id: h.id, name: h.name) } sample: { InkLabel(text: "永", em: 34).environment(\.inkHand, h.hand) }
                }
                card("新的", on: style.hand != nil && style.handID.isEmpty) { style.wear(Hand().tidied(studio.bones)) } sample: { Image(systemName: "plus").font(.system(size: 20, weight: .medium)) }
            }
            if style.hand != nil {
                HStack(spacing: 10) {
                    TextField("给这种字迹取个名", text: .init(get: { style.handName }, set: { style.handName = String($0.prefix(16)) }))
                        .font(.system(size: 16)).submitLabel(.done).padding(.horizontal, 16).frame(height: 46)
                        .background(Tone.sheet, in: Capsule()).overlay(Capsule().strokeBorder(Tone.hairline))
                    if saved != nil, changed { small("另存", solid: false) { keep(nil) } }
                    small(saved == nil ? "存下来" : "更新", solid: true) { keep(saved?.id) }.disabled(!changed).opacity(changed ? 1 : 0.35)
                }
                .padding(.horizontal, 24)
            }
        }
    }
    private func small(_ t: String, solid: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            Text(t).font(.system(size: 15, weight: .semibold)).foregroundStyle(solid ? Tone.onSolid : Tone.ink).padding(.horizontal, 16).frame(height: 46)
                .background(solid ? Tone.solid : Tone.sheet, in: Capsule()).overlay(Capsule().strokeBorder(solid ? .clear : Tone.hairline)).contentShape(Capsule())
        }.buttonStyle(.plain)
    }
    private func keep(_ id: String?) {
        guard let h = style.hand else { return }
        let n = style.handName.trimmingCharacters(in: .whitespaces), name = n.isEmpty ? Self.names.randomElement()! : n, now = SyncJournal.now
        let i = id ?? "h" + String(Int(now), radix: 36) + String(Int.random(in: 0..<9999), radix: 36)
        studio.save(SavedHand(id: i, name: name, hand: h, touch: style.touch, made: id.flatMap { i in studio.hands.first { $0.id == i }?.made } ?? now))
        style.handID = i; style.handName = name; rolls += 1
    }

    private var luckButton: some View {
        Button(action: luck) {
            Label("随机一个", systemImage: "dice").font(.system(size: 17, weight: .semibold)).foregroundStyle(Tone.onSolid)
                .frame(maxWidth: .infinity).frame(height: 52).background(Tone.solid, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain).padding(.horizontal, 24)
    }
    private func luck() {
        guard let r = Hand.random(studio.bones) else { return }
        style.wear(r.hand, touch: r.touch, name: Self.names.randomElement()!)
        rolls += 1
    }

    // MARK: 细调
    private var tune: some View {
        VStack(alignment: .leading, spacing: 22) {
            group("骨架") { row { ForEach(studio.bones.fonts) { f in card(f.n, on: style.hand?.a == f.id) { style.hand?.a = f.id; if style.hand?.b == f.id { style.hand?.b = ""; style.hand?.x = 0 } } sample: { bone(f.id) } } } }
            group("混入") {
                row {
                    card("不混", on: style.hand?.b.isEmpty ?? true) { style.hand?.b = ""; style.hand?.x = 0 } sample: { EmptyView() }
                    ForEach(studio.bones.fonts.filter { $0.id != style.hand?.a }) { f in
                        card(f.n, on: style.hand?.b == f.id) { style.hand?.b = f.id; if style.hand?.x == 0 { style.hand?.x = 0.5 } } sample: { bone(f.id) }
                    }
                }
                if !(style.hand?.b.isEmpty ?? true) {
                    HStack(spacing: 16) { Text("比例").font(.system(size: 15)); Slider(value: .init(get: { style.hand?.x ?? 0 }, set: { style.hand?.x = $0 }), in: 0...1).accessibilityLabel("混入比例") }.padding(.horizontal, 24)
                }
            }
            knobs("字形", Hand.shapeKnobs)
            knobs("笔画", Hand.strokeKnobs)
            knobs("个性", Hand.selfKnobs)
            Button { style.hand?.k = Int.random(in: 1...2_000_000_000); if (style.hand?.p["quirk"] ?? 0) == 0 { style.hand?.p["quirk"] = 0.5 }; rolls += 1 } label: {
                Text("换一种个性").font(.system(size: 15, weight: .medium)).frame(maxWidth: .infinity).frame(height: 46).overlay(Capsule().strokeBorder(Tone.hairline)).contentShape(Capsule())
            }.buttonStyle(.plain).padding(.horizontal, 24)
            group("字母和数字") {
                row {
                    letter("跟着骨架", "") { Text("跟着骨架").font(.system(size: 14)) }
                    ForEach(studio.bones.letters) { l in
                        letter(l.n, l.id) { InkLabel(text: "Ag2", em: 26).environment(\.inkHand, plain(studio.bones.fonts.first?.id ?? "wk", l.id)) }
                    }
                }
            }
        }
    }
    private func plain(_ a: String, _ l: String = "") -> Hand { var h = Hand(); h.a = a; h.l = l; return h }
    private func bone(_ id: String) -> some View { InkLabel(text: "永", em: 34).environment(\.inkHand, plain(id)) }

    private func knobs(_ t: String, _ K: [Hand.Knob]) -> some View {
        group(t) {
            VStack(spacing: 12) {
                ForEach(K) { n in
                    HStack(spacing: 10) {
                        Text(n.name).font(.system(size: 15)).frame(width: 34, alignment: .leading)
                        Text(n.low).font(.system(size: 12)).foregroundStyle(Tone.quiet).frame(width: 28, alignment: .leading)
                        Slider(value: .init(get: { style.hand?.p[n.id] ?? 0 }, set: { style.hand?.p[n.id] = ($0 * 20).rounded() / 20 }), in: (n.oneSided ? 0 : -1)...1).accessibilityLabel("\(n.name)，\(n.low)到\(n.high)")
                        Text(n.high).font(.system(size: 12)).foregroundStyle(Tone.quiet).frame(width: 28, alignment: .trailing)
                    }
                }
            }.padding(.horizontal, 24)
        }
    }

    // MARK: 收尾
    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if style.hand != nil {
                line("参数归零") { style.hand?.p = [:] }
                line("复制字迹码") { if let h = style.hand { UIPasteboard.general.string = HandCode.make(name: style.handName, hand: h, touch: style.touch); note = "字迹码已复制，发给朋友粘贴就能用" } }
            }
            line("粘贴字迹码") {
                guard let s = UIPasteboard.general.string, let c = HandCode.read(s) else { note = "剪贴板里没有字迹码"; return }
                style.wear(c.hand.tidied(studio.bones), touch: c.touch, name: c.name); rolls += 1
            }
            if let s = saved {
                line(sure ? "再点一下，删除“\(s.name)”" : "删除") {
                    if sure { studio.removeHand(s.id); style.handID = ""; sure = false } else { sure = true; Task { try? await Task.sleep(for: .seconds(3)); sure = false } }
                }
            }
            line("字体来源") { credits = true }
        }
        .padding(.horizontal, 24)
    }
    private func line(_ t: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).font(.system(size: 15)).foregroundStyle(Tone.quiet).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
    private func group<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) { Text(t).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 24); c() }
    }
    private func row<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        ScrollView(.horizontal) { LazyHStack(alignment: .top, spacing: 10) { c() }.padding(.horizontal, 24).padding(.vertical, 2) }.scrollIndicators(.hidden).fixedSize(horizontal: false, vertical: true)
    }
    private func card<C: View>(_ name: String, on: Bool, _ f: @escaping () -> Void, @ViewBuilder sample: () -> C) -> some View {
        Button(action: f) {
            VStack(spacing: 7) {
                ZStack { Tone.sheet; sample() }.frame(width: 62, height: 62).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? Tone.ink : Tone.hairline, lineWidth: on ? 2 : 1))
                Text(name).font(.system(size: 12, weight: on ? .semibold : .regular)).foregroundStyle(on ? Tone.ink : Tone.quiet).lineLimit(1).frame(maxWidth: 66)
            }
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
    private func letter<C: View>(_ name: String, _ id: String, @ViewBuilder _ c: () -> C) -> some View {
        let on = style.hand?.l == id
        return Button { style.hand?.l = id } label: {
            c().padding(.horizontal, 14).frame(height: 50).background(Tone.sheet, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Tone.ink : Tone.hairline, lineWidth: on ? 2 : 1))
        }.buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private extension Hand {
    init?(json: String) { guard let h = try? JSONDecoder().decode(Hand.self, from: Data(json.utf8)) else { return nil }; self = h }
}

private struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss
    private let text = (try? String(contentsOf: Bundle.main.bundleURL.appending(path: "hand/credits.txt"), encoding: .utf8)) ?? ""
    var body: some View {
        NavigationStack {
            ScrollView { Text(text).font(.system(size: 13)).foregroundStyle(Tone.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(22) }
                .background(Tone.ground.ignoresSafeArea()).navigationTitle("字体来源").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") } }
        }
    }
}
