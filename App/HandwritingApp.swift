import SwiftUI

@main
struct HandwritingApp: App {
    @State private var studio = Studio()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            HomeView().environment(studio).tint(Tone.ink)
        }
        .onChange(of: phase) { _, p in if p != .active { studio.flush() } else { Task { await studio.sync.run() } } }
    }
}

/// 截图检查用：启动参数 -screen write / style / glyphs / pad
enum Stage {
    static let name: String? = {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-screen"), i + 1 < a.count { return a[i + 1] }
        #endif
        return nil
    }()
}
