import SwiftUI
import UIKit

/// The same colours, type and glass as Gist.
enum Ink {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> UIColor {
        UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
    }
    static let paper = pair(0xF8F6F1, 0x121212), text = pair(0x1F1F1D, 0xE8E6E1), soft = pair(0x6A6761, 0xA3A19C)
    static let tile = pair(0xEEEBE4, 0x1B1B1A), line = pair(0xDEDAD1, 0x2E2E2C)
}
extension Color { static let paper = Color(Ink.paper), ink = Color(Ink.text), soft = Color(Ink.soft), tile = Color(Ink.tile), line = Color(Ink.line) }

enum Face {
    /// Newsreader for English with its optical size set, Noto Serif SC behind it for Chinese.
    static func serif(_ size: CGFloat, weight: CGFloat = 400) -> UIFont { make("Newsreader16pt-Regular", size, weight) }
    /// The same letters in a line box tall enough for Chinese, so titles are not cut off at the top.
    static func headline(_ size: CGFloat, weight: CGFloat = 500) -> UIFont { make("GistHeadline-Regular", size, weight) }
    private static func make(_ name: String, _ size: CGFloat, _ weight: CGFloat) -> UIFont {
        let axes: [Int: CGFloat] = [0x77676874: weight, 0x6F70737A: min(72, max(6, size))] // wght, opsz
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: name,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes,
            .cascadeList: [UIFontDescriptor(fontAttributes: [.name: "NotoSerifSC-Medium"])],
        ])
        return UIFont(descriptor: descriptor, size: size)
    }
    static func songBold(_ size: CGFloat) -> UIFont { UIFont(name: "NotoSerifSC-Bold", size: size) ?? .boldSystemFont(ofSize: size) }
    static func song(_ size: CGFloat) -> UIFont { UIFont(name: "NotoSerifSC-Medium", size: size) ?? .systemFont(ofSize: size) }
}
extension Font {
    static func serif(_ size: CGFloat, _ weight: CGFloat = 500) -> Font { Font(Face.serif(size, weight: weight)) }
    static func headline(_ size: CGFloat, _ weight: CGFloat = 500) -> Font { Font(Face.headline(size, weight: weight)) }
    static func songBold(_ size: CGFloat) -> Font { Font(Face.songBold(size)) }
    static func song(_ size: CGFloat) -> Font { Font(Face.song(size)) }
}

extension View {
    /// Liquid Glass on iOS 26, a quiet material before that.
    @ViewBuilder func glass(_ shape: some InsettableShape, interactive: Bool = false) -> some View {
        if #available(iOS 26, *) { glassEffect(interactive ? .regular.interactive() : .regular, in: shape) }
        else { background(.ultraThinMaterial, in: shape).overlay(shape.strokeBorder(Color.line, lineWidth: 0.5)) }
    }
    func page() -> some View { scrollContentBackground(.hidden).background(Color.paper.ignoresSafeArea()) }
    /// Keeps lines readable on an iPad.
    func column() -> some View { frame(maxWidth: 720).frame(maxWidth: .infinity) }
}

/// The whole label takes the tap: glass and clear shapes let touches through on their own.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).scaleEffect(configuration.isPressed ? 0.965 : 1).animation(.snappy(duration: 0.22), value: configuration.isPressed)
    }
}

/// Filled ink button, the one strong element on a screen.
struct SolidButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.paper).frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(enabled ? 1 : 0.35).scaleEffect(configuration.isPressed ? 0.97 : 1).animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// Wraps chips onto as many lines as they need.
struct Flow: Layout {
    var spacing: CGFloat = 8
    private func rows(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size)); x += size.width + spacing; row = max(row, size.height)
        }
        return (frames, y + row)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { let width = proposal.width ?? 320; return CGSize(width: width, height: rows(width, subviews).height) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, rows(bounds.width, subviews).frames) { view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size)) }
    }
}

struct Nothing: View {
    var symbol: String, text: String
    var body: some View {
        VStack(spacing: 14) { Image(systemName: symbol).font(.system(size: 30, weight: .light)); Text(text).font(.song(16)).multilineTextAlignment(.center) }
            .foregroundStyle(Color.soft).frame(maxWidth: .infinity).padding(.vertical, 110).padding(.horizontal, 40)
    }
}
enum Haptic { @MainActor static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
