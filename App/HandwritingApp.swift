import SwiftUI

@main
struct HandwritingApp: App {
    @State private var studio = Studio()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            HomeView().environment(studio).tint(Tone.ink)
                .task(id: phase) {
                    guard phase == .active else { return }
                    await studio.upgrade()
                    // 开着的时候隔半分钟对一次
                    while !Task.isCancelled { await studio.sync.run(); try? await Task.sleep(for: .seconds(30)) }
                }
        }
        .onChange(of: phase) { _, p in if p != .active { studio.flush() } }
    }
}

/// 截图检查用：启动参数 -screen write / style / glyphs / pad
enum Stage {
    #if DEBUG
    static let mock = ProcessInfo.processInfo.arguments.contains("-mock")
    #endif
    static let name: String? = {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-screen"), i + 1 < a.count { return a[i + 1] }
        #endif
        return nil
    }()
}
