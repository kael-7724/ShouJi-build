import SwiftUI

/// The list a run of cards goes through, and the name its progress is kept under.
struct DrillList: Identifiable, Hashable {
    var id: String, cards: [String]
    /// The word sheet shows the meanings alone; a unit shows them with their parts of speech.
    var isSheet = false
}

/// One word at a time. A tap turns it over, another passes it; a swipe to either side means it was forgotten.
/// It covers the whole screen, where no swipe can mean "back" as well. The stage draws everything that moves.
struct DrillScreen: View {
    @Environment(Shelf.self) private var shelf
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    let book: Lexicon, list: DrillList
    @State private var run = Drill([])
    /// The run before the last card went, for a finger that was too quick.
    @State private var before: Drill?
    @State private var resetting = false
    @State private var path: [Int] = []
    @State private var stage = Stage<Path>()
    @State private var table: CGRect = .zero
    /// The words dance; otherwise they are printed large and stand still.
    @AppStorage("lively") private var lively = true
    /// Where the printed card lies while a finger pulls it.
    @State private var slide = 0.0
    @State private var leaving = false
    @State private var turn = 0
    /// The finger has moved too far for a tap; nil while no finger is down.
    @State private var dragging: Bool?
    /// True while a finger is down; the system takes it back even when it cuts a touch short.
    @GestureState private var isTouching = false
    /// Starts the clock again after the stage came to rest.
    @State private var beat = 0

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { box in
                let edge = box.safeAreaInsets, screen = CGSize(width: box.size.width + edge.leading + edge.trailing, height: box.size.height + edge.top + edge.bottom), width = min(box.size.width - 24, 1100)
                let card = CGRect(x: (screen.width - width) / 2, y: edge.top + 24, width: width, height: max(200, box.size.height - 24 - 98))
                ZStack {
                    Color.paper
                    if !lively { printed } else { TimelineView(.animation(minimumInterval: nil, paused: calm && stage.isResting && beat >= 0)) { time in
                        Canvas { context, _ in var painter = Painter(context: context); stage.paint(&painter, at: time.date.timeIntervalSinceReferenceDate) }
                    }.allowsHitTesting(false).accessibilityHidden(true) }
                    if let card = self.card { touch.frame(width: table.width, height: table.height).position(x: table.midX, y: table.midY); tools(card).position(x: screen.width / 2, y: screen.height - edge.bottom - 35) }
                    else if !run.all.isEmpty { Button("再来一遍") { restart() }.buttonStyle(SolidButton()).frame(width: 190).position(x: screen.width / 2, y: screen.height - edge.bottom - 46); Text("全部过关").opacity(0.01).position(x: screen.width / 2, y: table.midY) }
                }
                .frame(width: screen.width, height: screen.height).offset(x: -edge.leading, y: -edge.top)
                .onChange(of: card, initial: true) { _, now in lay(now) }
            }
            .background(Color.paper.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") }
                ToolbarItem(placement: .principal) { Text("\(run.done) / \(run.all.count)").font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText()).accessibilityIdentifier("passed") }
                ToolbarItem(placement: .topBarTrailing) { Button { resetting = true } label: { Image(systemName: "arrow.counterclockwise") }.disabled(run.isFresh).accessibilityLabel("重置") }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(for: Int.self) { WordPager(book: book, source: nil, start: $0, isLookup: false) }
            .confirmationDialog("重置进度，从头再来？", isPresented: $resetting, titleVisibility: .visible) { Button("重置", role: .destructive) { restart() } }
        }
        .tint(.ink)
        .onChange(of: shelf.ledger?.journal.drills[list.id]?.v) { _, now in if let now, now != run { open(); before = nil; stage.clear(at: clock); deal() } }
    }

    private var clock: Double { Date().timeIntervalSinceReferenceDate }
    private var card: Card? { run.current.flatMap { book.card($0, pick: shelf.deck.picks[$0]) } }
    private func meaning(_ card: Card) -> String { list.isSheet || card.id.hasPrefix("~") ? card.meaning : book.entries[card.index].brief }

    // MARK: the run

    private func open() {
        var run = shelf.drill(list.id) ?? Drill(list.cards)
        let sheet = list.isSheet, owned = shelf.owned, mine = Set(list.cards)
        run.follow(list.cards) { book.card($0) != nil && (sheet ? owned.contains($0) : mine.contains($0)) }
        // A finished run over words this list no longer holds says nothing about the ones it holds now.
        let isOld = run.left.isEmpty && Set(run.all) != mine
        self.run = run.all.isEmpty || isOld ? Drill(list.cards) : run
    }
    private func keep() { shelf.keep(run, for: list.id) }
    private func restart() { stage.clear(at: clock); before = nil; run = Drill(list.cards); keep(); deal(); Haptic.tap() }
    private func undo() { guard let was = before else { return }; stage.clear(at: clock); before = nil; run = was; keep(); deal(); Haptic.tap() }
    private func tap(_ spot: CGPoint) {
        guard card != nil, !leaving else { return }; Haptic.tap()
        if !lively {
            withAnimation(.easeOut(duration: 0.2)) { if run.shown { before = run; run.pass(); turn += 1 } else { run.shown = true } }
            keep(); if run.current == nil { UINotificationFeedbackGenerator().notificationOccurred(.success) }; return
        }
        if !run.shown { run.shown = true; stage.reveal(x: spot.x, y: spot.y, at: clock); beat += 1; keep() }
        else { before = run; stage.pass(at: clock); withAnimation(.snappy) { run.pass() }; keep(); deal() }
    }
    private func forget(_ side: Double) {
        guard card != nil, !leaving else { return }; Haptic.tap()
        guard lively else {
            leaving = true; withAnimation(.easeIn(duration: 0.2)) { slide = side * table.width * 1.3 } completion: { before = run; run.forget(); turn += 1; slide = 0; leaving = false; keep() }
            return
        }
        before = run; stage.lose(side: side, at: clock); run.forget(); keep(); deal()
    }
    /// The same card, printed or dancing.
    private func change() { Haptic.tap(); lively.toggle(); deal() }

    // MARK: the stage

    private func gloss(_ card: Card) -> Lettering<Path> { Letters.set(meaning(card), wide: table.width - 2 * Stage<Path>.edge, high: table.height * 0.38, from: min(190, table.width * 0.23)) }
    /// The card on top of the run, or the end of it.
    private func deal() {
        guard lively else { turn += 1; return }
        stage.calm = calm; stage.part = run.all.isEmpty ? 0 : Double(run.done) / Double(run.all.count); stage.hasMore = run.left.count > 1; beat += 1
        if let card { stage.deal(Lines.words(card.title), gloss(card), isTurned: run.shown, at: clock) }
        else { stage.finish(Letters.set("全部 过关", wide: table.width - 30, high: table.height * 0.62, from: table.width * 0.5), at: clock); UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }
    private func lay(_ now: CGRect) {
        table = now; stage.cx = now.midX; stage.cy = now.midY; stage.w = now.width; stage.h = now.height; stage.barX = now.minX; stage.barY = now.minY - 14; stage.barW = now.width
        if run.all.isEmpty { open(); deal() } else if let card { stage.refit(gloss(card)); beat += 1 }
    }

    // MARK: the printed card

    @ViewBuilder private var printed: some View {
        Capsule().fill(Color.line).overlay(alignment: .leading) { Capsule().fill(Color.ink).frame(width: table.width * (run.all.isEmpty ? 0 : Double(run.done) / Double(run.all.count))) }.frame(width: table.width, height: 8).position(x: table.midX, y: table.minY - 14)
        if let card {
            let sheet = RoundedRectangle(cornerRadius: 34, style: .continuous)
            if run.left.count > 1 { sheet.fill(Color.tile.opacity(0.6)).frame(width: table.width * 0.94, height: table.height * 0.96).position(x: table.midX, y: table.midY + 24) }
            page(card).frame(width: table.width, height: table.height).background(Color.tile, in: sheet).overlay(sheet.strokeBorder(Color.line, lineWidth: 1)).id(turn).transition(.asymmetric(insertion: .opacity, removal: .identity))
                .rotationEffect(.degrees(max(-14, min(14, slide / 22)))).offset(x: slide).position(x: table.midX, y: table.midY)
        } else if !run.all.isEmpty { Plain(text: Letters.set("全部 过关", wide: table.width - 30, high: table.height * 0.62, from: table.width * 0.42, style: .song)).frame(width: table.width).position(x: table.midX, y: table.midY) }
    }
    /// The word and a sentence it stands in, large. Once it is turned over, the meaning and the translation join them.
    private func page(_ card: Card) -> some View {
        let w = table.width - 40, h = Double(table.height), lines = Lines.words(card.title).joined(separator: " "), shown = run.shown
        let sample: Sample? = book.lead(card.id, pick: shelf.deck.picks[card.id]).flatMap { at in shelf.samples[book.entries[at.index].word].flatMap { $0.indices.contains(at.number) ? $0[at.number] : nil } }
        let word = Letters.set(lines, wide: w, high: h * (shown ? 0.28 : sample == nil ? 0.8 : 0.5), from: shown ? max(150, w * 0.24) : max(230, w * 0.36), least: 24, style: .serif, most: shown ? 1.5 : 2.7)
        let gloss = shown ? Letters.set(meaning(card), wide: w, high: h * (sample == nil ? 0.5 : 0.28), from: max(88, w * 0.11), least: 18, style: .song, most: 1.2) : nil
        return VStack(spacing: 20) {
            Plain(text: word).frame(maxHeight: shown ? nil : .infinity)
            if let gloss { Plain(text: gloss) }
            if let sample {
                // As large as the sentence leaves room for.
                let rest = gloss.map { h - 134 - word.height - $0.height } ?? (h - 84) / 2.25 - 8, long = 0.72 * Double(sample.english.count) + (shown ? 1.15 * Double(sample.chinese.count) : 0), size = max(14, 0.94 * min((shown ? 34 : 40) * (w > 700 ? 1.5 : 1), (w * max(1, rest) / long).squareRoot()))
                Rectangle().fill(Color.line).frame(height: 0.7)
                VStack(alignment: .leading, spacing: 12) {
                    marked(sample.english, .serif(size, 400), .serif(size, 700)).lineSpacing(size * 0.12)
                    if shown { marked(sample.chinese, .song(size * 0.82), .songBold(size * 0.82)).lineSpacing(size * 0.2) }
                }.minimumScaleFactor(0.5).frame(maxWidth: .infinity, maxHeight: shown ? .infinity : rest, alignment: .leading)
            } else if shown { Spacer(minLength: 0) }
        }.padding(.horizontal, 20).padding(.vertical, 22)
    }
    private func marked(_ text: String, _ plain: Font, _ bold: Font) -> Text { Sample.pieces(text).reduce(Text("")) { $0 + Text($1.text).font($1.marked ? bold : plain).foregroundColor($1.marked ? .ink : .soft) } }

    private var touch: some View {
        Color.clear.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .updating($isTouching) { _, on, _ in on = true }
                .onChanged { at in
                    let move = at.translation; if dragging == nil { dragging = false; beat += 1 }; stage.touch(true, x: table.minX + at.location.x)
                    if dragging == false, hypot(move.width, move.height) > 12 { dragging = true }
                    if dragging == true { if lively { stage.drag(move.width, move.height * 0.25) } else if !leaving { slide = move.width } }
                }
                .onEnded { at in
                    let was = dragging; dragging = nil; stage.touch(false); let move = at.translation.width, far = at.predictedEndTranslation.width
                    if was != true { tap(CGPoint(x: table.minX + at.location.x, y: table.minY + at.location.y)) }
                    else if abs(move) > 90 || abs(far) > 240, abs(move) > abs(at.translation.height), move * far > 0 { forget(move > 0 ? 1 : -1) }
                    else { stage.release(); withAnimation(.snappy) { slide = 0 } }
                })
            .onChange(of: isTouching) { _, now in if !now, dragging != nil { dragging = nil; stage.touch(false); stage.release(); if !leaving { withAnimation(.snappy) { slide = 0 } } } }
            .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityIdentifier("card")
            .accessibilityLabel(card.map { run.shown ? "\($0.title)，\(meaning($0))" : $0.title } ?? "")
            .accessibilityAction { tap(CGPoint(x: table.midX, y: table.midY)) }.accessibilityAction(named: "忘了") { forget(1) }
    }
    private func tools(_ card: Card) -> some View {
        HStack(spacing: 8) {
            round("arrow.uturn.backward", "撤回") { undo() }.disabled(before == nil)
            Button(action: change) { ToolFace(symbol: "sparkles", on: lively) }.buttonStyle(PressStyle()).accessibilityLabel("动效").accessibilityAddTraits(lively ? .isSelected : [])
            round("speaker.wave.2", "朗读") { shelf.speak(card.spoken) }
            round("book", "打开词条") { path = [card.index] }
        }
    }
    private func round(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View { Button(action: action) { ToolFace(symbol: symbol) }.buttonStyle(PressStyle()).accessibilityLabel(name) }
    private struct ToolFace: View {
        @Environment(\.isEnabled) private var enabled
        let symbol: String
        var on = false
        var body: some View {
            let face = Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(on ? Color.paper : Color.ink.opacity(enabled ? 1 : 0.3)).frame(width: 50, height: 50)
            if on { face.background(Color.ink, in: Circle()) } else { face.glass(Circle(), interactive: true) }
        }
    }
}

/// Opens the cards of a page.
struct DrillButton: View {
    let action: () -> Void
    var body: some View {
        Button { Haptic.tap(); action() } label: { Image(systemName: "rectangle.stack").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.ink).frame(width: 50, height: 50).glass(Circle(), interactive: true) }.buttonStyle(PressStyle()).accessibilityLabel("卡片")
    }
}
