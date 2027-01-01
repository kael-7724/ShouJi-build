import SwiftUI

@main
struct CiDianApp: App {
    @State private var shelf = Shelf()
    @Environment(\.scenePhase) private var phase
    init() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: Face.headline(34), .foregroundColor: Ink.text]
        bar.titleTextAttributes = [.font: Face.headline(18), .foregroundColor: Ink.text]
    }
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color.paper.ignoresSafeArea()
                if let book = shelf.book { Home(book: book).transition(.opacity) }
                else { Image("Mark").resizable().frame(width: 64, height: 64).foregroundStyle(Color.ink) }
            }
            .environment(shelf).tint(.ink).task { await shelf.open() }
            .onChange(of: phase, initial: true) { _, now in if now != .active { DeckFile.finish(); Places.finish() }; if now != .inactive { shelf.sync.watch(now == .active) } }
        }
    }
}

enum Route: Hashable {
    case list(Source)
    /// A word, and the list it was opened from, if any: then the neighbours are a swipe away.
    case word(Int, from: Source?)
    case study
    /// A word opened from the word sheet; it does not count as looked up.
    case card(Int)
}
/// Where a list of words comes from.
enum Source: Hashable {
    case unit(Int), family(Int)
    /// The name this list goes by in what the app remembers.
    func name(in book: Lexicon) -> String { switch self { case .unit(let id): "unit.\(id)"; case .family(let id): "family.\(book.families[id].name)" } }
    init?(name: String, in book: Lexicon) {
        if name.hasPrefix("unit."), let id = Int(name.dropFirst(5)), book.unit(id) != nil { self = .unit(id) }
        else if name.hasPrefix("family."), let id = book.families.firstIndex(where: { $0.name == name.dropFirst(7) }) { self = .family(id) }
        else { return nil }
    }
    func words(in book: Lexicon) -> [Int] {
        switch self {
        case .unit(let id): book.unit(id)?.w ?? []
        case .family(let id): book.families.indices.contains(id) ? book.families[id].words : []
        }
    }
}
