import SwiftUI

struct StyleSheet: View {
    @Binding var style: Style
    private static let inks = [("1c1d22", "黑"), ("2c3448", "蓝黑"), ("26367f", "蓝"), ("b3263a", "红")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("排版").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Button("随机搭配") { style.layout = .random() }.font(.system(size: 14)).foregroundStyle(Tone.quiet).frame(height: 32)
                    }
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) { ForEach(PageLayout.presets, id: \.name) { p in layout(p.name, p.layout) } }.padding(.horizontal, 24).padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden).padding(.horizontal, -24)
                }
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Paper.allCases, id: \.self) { p in paper(p) }
                    Spacer(minLength: 0)
                    HStack(spacing: 4) { ForEach(Self.inks, id: \.0) { ink($0.0, $0.1) } }.padding(.top, 8)
                }
                VStack(spacing: 14) {
                    dial("潦草", $style.mess, 0...2)
                    dial("字号", $style.size, 20...44)
                    dial("行距", $style.lead, 1.2...2.4)
                    dial("字距", $style.gap, -0.12...0.3)
                    dial("笔粗", $style.bold, 0...2)
                    dial("笔锋", $style.tip, 0...2)
                    dial("连笔", $style.link, 0...2)
                    dial("页边", $style.margin, 30...120)
                }
                HStack { Text("图放哪").font(.system(size: 15)); Spacer(); Picker("图放哪", selection: $style.figureSide) { Text("单独一块").tag(false); Text("嵌在右边").tag(true) }.pickerStyle(.segmented).frame(width: 220) }
                HStack { Text("图题").font(.system(size: 15)); Spacer(); Picker("图题", selection: $style.caption) { Text("不要").tag(0); Text("写了才有").tag(1); Text("都编号").tag(2) }.pickerStyle(.segmented).frame(width: 220) }
                Toggle("页码", isOn: $style.pageNumber).font(.system(size: 15)).tint(Tone.on)
                Button("恢复默认") { var d = Style(); d.seed = style.seed; style = d }
                    .font(.system(size: 15)).foregroundStyle(Tone.quiet)
            }
            .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .tint(Tone.ink)
    }

    private func layout(_ name: String, _ l: PageLayout) -> some View {
        let on = style.layout.id == l.id
        return Button { style.layout = l } label: {
            VStack(spacing: 6) {
                LayoutThumb(layout: l).frame(width: 46, height: 60).background(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? Tone.ink : Tone.hairline, lineWidth: on ? 2 : 1))
                Text(name).font(.system(size: 12, weight: on ? .semibold : .regular)).foregroundStyle(on ? Tone.ink : Tone.quiet)
            }
        }
        .buttonStyle(.plain).accessibilityLabel("\(name)排版").accessibilityAddTraits(on ? .isSelected : [])
    }

    private func paper(_ p: Paper) -> some View {
        let on = style.paper == p, name = p == .blank ? "白纸" : p == .ruled ? "横线" : "方格"
        return Button { style.paper = p } label: {
            VStack(spacing: 6) {
                Canvas { g, s in
                    var q = Path()
                    if p != .blank { for y in stride(from: 10.0, to: s.height, by: 8) { q.move(to: CGPoint(x: 0, y: y)); q.addLine(to: CGPoint(x: s.width, y: y)) } }
                    if p == .grid { for x in stride(from: 6.0, to: s.width, by: 8) { q.move(to: CGPoint(x: x, y: 0)); q.addLine(to: CGPoint(x: x, y: s.height)) } }
                    g.stroke(q, with: .color(.black.opacity(0.28)), lineWidth: 0.6)
                }
                .frame(width: 42, height: 54).background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(on ? Tone.ink : Tone.hairline, lineWidth: on ? 2 : 1))
                Text(name).font(.system(size: 12, weight: on ? .semibold : .regular)).foregroundStyle(on ? Tone.ink : Tone.quiet)
            }
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func ink(_ hex: String, _ name: String) -> some View {
        let on = style.ink == hex
        return Button { style.ink = hex } label: {
            Circle().fill(Color(uiColor: UIColor(hex: hex))).frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.7))
                .padding(4).overlay(Circle().strokeBorder(on ? Tone.ink : .clear, lineWidth: 1.8))
                .frame(width: 36, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("\(name)墨水").accessibilityAddTraits(on ? .isSelected : [])
    }

    private func dial(_ name: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        HStack(spacing: 16) {
            Text(name).font(.system(size: 15)).frame(width: 34, alignment: .leading)
            Slider(value: v, in: r).accessibilityLabel(name)
        }
    }
}

/// 版式小图：直接按参数画几条线
private struct LayoutThumb: View {
    let layout: PageLayout
    var body: some View {
        Canvas { g, _ in
            var p = Path()
            func h(_ x: Double, _ y: Double, _ w: Double) { p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + w, y: y)) }
            func v(_ x: Double) { p.move(to: CGPoint(x: x, y: 5)); p.addLine(to: CGPoint(x: x, y: 55)) }
            let Y = layout, l = 6 + Y.left / 18, r = 40 - Y.right / 18, w = r - l
            if Y.rail == .left { v(l - 2.5) }
            if Y.rail == .right { v(r + 2.5) }
            if Y.columns > 1 {
                v(23)
                for i in 0..<8 { for x in [6.0, 27] { h(x, 9 + Double(i) * 6, i % 3 == 2 ? 7 : 13) } }
            } else {
                var y = 8.0
                if Y.title != .none { h(Y.title == .mid ? l + w * 0.3 : l, y, w * 0.4); y += 7 }
                for q in 0..<2 {
                    if q == 1 { y += Y.gap * 3; if Y.rule { h(l, y - 1, w); y += 5 } }
                    switch Y.head {
                    case .box: p.addRect(CGRect(x: l, y: y - 2.5, width: 6, height: 5))
                    case .circle: p.addEllipse(in: CGRect(x: l, y: y - 3, width: 6, height: 6))
                    default: h(l, y, 5)
                    }
                    h(l + 8, y, w - 8); y += 6
                    let s = Y.hang * 3 + Y.indent * 2 + Y.drift * 0.9
                    h(l + s, y, w - s); y += 6
                    h(Y.formula == .mid ? l + w * 0.25 : l + Y.hang * 3 + (Y.formula == .far ? 9 : 4) + Y.drift * 1.8, y, w * 0.5); y += 7
                }
            }
            g.stroke(p, with: .color(.black.opacity(0.85)), lineWidth: 1.4)
        }
    }
}
