import SwiftUI

@main
struct CiDianApp: App {
    @State private var shelf = Shelf()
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
        }
    }
}

enum Route: Hashable {
    case unit(Int)
    /// A word, and the unit it was opened from, if any: then the neighbours are a swipe away.
    case word(Int, unit: Int?)
    case study
    /// A word opened from the word sheet; it does not count as looked up.
    case card(Int)
}
