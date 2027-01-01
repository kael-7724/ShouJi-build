import SwiftUI

/// Which language is hidden on a page.
enum Cover: Int { case none, english, chinese
    /// The name under which a page remembers what was uncovered.
    func page(_ name: String) -> String { "\(name).\(self)" }
}

/// A solid strip over the text. With `fills` it is as wide as the column, so its length gives nothing away.
struct Covered: ViewModifier {
    var on: Bool, fills = true
    func body(content: Content) -> some View {
        content.opacity(on ? 0 : 1).frame(maxWidth: fills ? .infinity : nil, minHeight: fills ? 30 : nil, alignment: .leading)
            .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.line).opacity(on ? 0.8 : 0) }
            .accessibilityHidden(on)
    }
}

/// Hides the English or the Chinese, floating at the bottom of a page.
struct CoverBar: View {
    @Binding var cover: Cover
    var body: some View { CoverSwitch(cover: $cover).padding(5).glass(Capsule()).padding(.bottom, 8) }
}
/// The two buttons on their own. The dark half of the picture is the half that gets covered:
/// left and right on the word sheet, top and bottom where the Chinese stands under the English.
struct CoverSwitch: View {
    @Binding var cover: Cover
    var isSheet = false
    /// The words stand on the right.
    var flipped = false
    /// Told which cover was there before.
    var changed: (Cover) -> Void = { _ in }
    var body: some View {
        HStack(spacing: 2) {
            if isSheet {
                ForEach(flipped ? [Cover.chinese, .english] : [.english, .chinese], id: \.self) { kind in
                    toggle((kind == .english) != flipped ? "rectangle.lefthalf.filled" : "rectangle.righthalf.filled", kind == .english ? "盖住单词" : "盖住意思", kind)
                }
            } else {
                toggle("rectangle.tophalf.filled", "盖住英文", .english); toggle("rectangle.bottomhalf.filled", "盖住中文", .chinese)
            }
        }
    }
    private func toggle(_ symbol: String, _ name: String, _ kind: Cover) -> some View {
        let on = cover == kind
        return Button { withAnimation(.easeOut(duration: 0.22)) { let was = cover; cover = on ? .none : kind; changed(was) }; Haptic.tap() } label: {
            Image(systemName: symbol).font(.system(size: 19)).foregroundStyle(on ? Color.paper : Color.ink).frame(width: 58, height: 40).background(on ? Color.ink : .clear, in: Capsule())
        }.buttonStyle(PressStyle()).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
