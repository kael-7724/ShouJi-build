import SwiftUI

/// Which language is hidden on a page.
enum Cover: Int { case none, english, chinese }

/// A solid strip over the text. With `fills` it is as wide as the column, so its length gives nothing away.
struct Covered: ViewModifier {
    var on: Bool, fills = true
    func body(content: Content) -> some View {
        content.opacity(on ? 0 : 1).frame(maxWidth: fills ? .infinity : nil, minHeight: fills ? 30 : nil, alignment: .leading)
            .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.line).opacity(on ? 0.8 : 0) }
            .accessibilityHidden(on)
    }
}

/// 盖住英文 / 盖住中文, floating at the bottom of a page.
struct CoverBar: View {
    @Binding var cover: Cover
    var body: some View { CoverSwitch(cover: $cover).padding(5).glass(Capsule()).padding(.bottom, 8) }
}
/// The same two buttons on their own.
struct CoverSwitch: View {
    @Binding var cover: Cover
    var body: some View { HStack(spacing: 2) { toggle("盖住英文", .english); toggle("盖住中文", .chinese) } }
    private func toggle(_ name: String, _ kind: Cover) -> some View {
        let on = cover == kind
        return Button { withAnimation(.easeOut(duration: 0.22)) { cover = on ? .none : kind }; Haptic.tap() } label: {
            Text(name).font(.system(size: 15, weight: .medium)).foregroundStyle(on ? Color.paper : Color.ink).padding(.horizontal, 17).frame(height: 40).background(on ? Color.ink : .clear, in: Capsule())
        }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }
}
