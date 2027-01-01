import SwiftUI

/// The list a run of cards goes through, and the name its progress is kept under.
struct DrillList: Identifiable, Hashable {
    var id: String, cards: [String]
    /// The word sheet shows the meanings alone; a unit shows them with their parts of speech.
    var isSheet = false
}

/// One word at a time. A tap turns it over, another passes it; a swipe to either side means it was forgotten.
/// It covers the whole screen, where no swipe can mean "back" as well.
struct DrillScreen: View {
    @Environment(Shelf.self) private var shelf
    @Environment(\.dismiss) private var dismiss
    let book: Lexicon, list: DrillList
    @State private var run = Drill([])
    /// The run before the last card went, for a finger that was too quick.
    @State private var before: Drill?
    @State private var drag: CGSize = .zero
    @State private var leaving = false
    @State private var resetting = false
    @State private var path: [Int] = []
    /// Counts the cards gone by: the same word coming up again at once is still a new card.
    @State private var turn = 0

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                GeometryReader { box in Capsule().fill(Color.line).overlay(alignment: .leading) { Capsule().fill(Color.ink).frame(width: box.size.width * (run.all.isEmpty ? 0 : CGFloat(run.done) / CGFloat(run.all.count))) } }
                    .frame(height: 3).padding(.horizontal, 20).padding(.top, 4).accessibilityHidden(true)
                if let id = run.current, let card = card(id) { pile(card) } else { over }
            }
            .frame(maxWidth: 620).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") }
                ToolbarItem(placement: .principal) { Text("\(run.done) / \(run.all.count)").font(.system(size: 15, weight: .medium)).monospacedDigit().contentTransition(.numericText()).accessibilityIdentifier("passed") }
                ToolbarItem(placement: .topBarTrailing) { Button { resetting = true } label: { Image(systemName: "arrow.counterclockwise") }.disabled(run.isFresh).accessibilityLabel("重置") }
            }
            .toolbarBackground(Color.paper, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
            .navigationDestination(for: Int.self) { WordPager(book: book, source: nil, start: $0, isLookup: false) }
            .confirmationDialog("重置进度，从头再来？", isPresented: $resetting, titleVisibility: .visible) { Button("重置", role: .destructive) { restart() } }
        }
        .tint(.ink)
        .onAppear { if run.all.isEmpty { open() } }
        .onChange(of: shelf.ledger?.journal.drills[list.id]?.v) { _, now in if let now, now != run, !leaving { open(); before = nil; turn += 1 } }
    }

    private func card(_ id: String) -> Card? { book.card(id, pick: shelf.deck.picks[id]) }
    private func open() {
        var run = shelf.drill(list.id) ?? Drill(list.cards)
        let sheet = list.isSheet, owned = shelf.owned, mine = Set(list.cards)
        run.follow(list.cards) { book.card($0) != nil && (sheet ? owned.contains($0) : mine.contains($0)) }
        // A finished run over words this list no longer holds says nothing about the ones it holds now.
        let isOld = run.left.isEmpty && Set(run.all) != mine
        self.run = run.all.isEmpty || isOld ? Drill(list.cards) : run
    }
    private func keep() { shelf.keep(run, for: list.id) }
    private func restart() { before = nil; withAnimation(.easeOut(duration: 0.25)) { run = Drill(list.cards); turn += 1 }; keep(); Haptic.tap() }

    private func tap() {
        guard !leaving else { return }
        Haptic.tap()
        if !run.shown { withAnimation(.easeOut(duration: 0.2)) { run.shown = true }; keep() } else { go(CGSize(width: 0, height: -900)) { $0.pass() } }
    }
    /// The card flies off, and the next one is already lying under it.
    private func go(_ way: CGSize, _ act: @escaping (inout Drill) -> Void) {
        leaving = true
        withAnimation(.easeIn(duration: 0.2)) { drag = way } completion: {
            before = run; act(&run); turn += 1; drag = .zero; leaving = false; keep()
            if run.current == nil { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
    }

    private func pile(_ card: Card) -> some View {
        VStack(spacing: 18) {
            ZStack {
                // What lies underneath, seen while the top card moves.
                if run.left.count > 1 { RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.tile).opacity(0.55).scaleEffect(0.95).offset(y: 14) }
                face(card).id(turn).transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .identity))
                    .offset(drag).rotationEffect(.degrees(drag.height < -200 ? 0 : max(-14, min(14, Double(drag.width) / 22))))
            }
            .animation(.easeOut(duration: 0.16), value: turn)
            HStack(spacing: 8) {
                round("arrow.uturn.backward", "撤回") { if let was = before { before = nil; withAnimation(.easeOut(duration: 0.2)) { run = was; turn += 1 }; keep() } }.opacity(before == nil ? 0.35 : 1).disabled(before == nil)
                round("speaker.wave.2", "朗读") { shelf.speak(card.spoken) }
                round("book", "打开词条") { path = [card.index] }
            }
        }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 10)
    }
    private func face(_ card: Card) -> some View {
        VStack(spacing: 26) {
            Spacer(minLength: 0)
            Text(card.title).font(.serif(46, 600)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.45)
            Text(list.isSheet || card.id.hasPrefix("~") ? card.meaning : book.entries[card.index].brief).font(.song(21)).lineSpacing(7).multilineTextAlignment(.center).minimumScaleFactor(0.6).opacity(run.shown ? 1 : 0)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.ink).padding(.horizontal, 24).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.tile, in: RoundedRectangle(cornerRadius: 28, style: .continuous)).contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .gesture(DragGesture(minimumDistance: 14)
            .onChanged { if !leaving { drag = CGSize(width: $0.translation.width, height: $0.translation.height * 0.12) } }
            .onEnded { end in
                guard !leaving else { return }
                if abs(end.translation.width) > 90 || abs(end.predictedEndTranslation.width) > 240, abs(end.translation.width) > abs(end.translation.height) { Haptic.tap(); go(CGSize(width: end.translation.width > 0 ? 700 : -700, height: 30)) { $0.forget() } }
                else { withAnimation(.snappy) { drag = .zero } }
            })
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityIdentifier("card")
        .accessibilityLabel(run.shown ? "\(card.title)，\(list.isSheet ? card.meaning : book.entries[card.index].brief)" : card.title)
        .accessibilityAction(named: "忘了") { go(CGSize(width: 700, height: 30)) { $0.forget() } }
    }
    private var over: some View {
        VStack(spacing: 30) {
            Image(systemName: "checkmark").font(.system(size: 54, weight: .light))
            Text("全部过关").font(.song(24))
            Button("再来一遍") { restart() }.buttonStyle(SolidButton()).frame(width: 190)
        }.foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
    }
    private func round(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Color.ink).frame(width: 50, height: 50).glass(Circle(), interactive: true) }.buttonStyle(PressStyle()).accessibilityLabel(name)
    }
}

/// Opens the cards of a page.
struct DrillButton: View {
    let action: () -> Void
    var body: some View {
        Button { Haptic.tap(); action() } label: { Image(systemName: "rectangle.stack").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.ink).frame(width: 50, height: 50).glass(Circle(), interactive: true) }.buttonStyle(PressStyle()).accessibilityLabel("卡片")
    }
}
