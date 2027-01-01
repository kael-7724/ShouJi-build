import SwiftUI

struct Home: View {
    @Environment(Shelf.self) private var shelf
    let book: Lexicon
    @State private var path: [Route] = []
    @State private var query = ""
    @State private var hits: [Hit] = []
    @State private var answered = ""
    @AppStorage("shelf") private var shown = 0
    @State private var showsAccount = false
    /// Hides the roots or what they mean on their overview.
    @AppStorage("family.cover") private var cover = Cover.none

    /// Opens on the word sheet or the list the app was last left on.
    init(book: Lexicon) {
        self.book = book; let last = UserDefaults.standard.string(forKey: "last") ?? ""
        _path = State(initialValue: last == "study" ? [.study] : Source(name: last, in: book).map { [.list($0)] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if query.trimmingCharacters(in: .whitespaces).isEmpty { front } else { results }
            }
            .page().scrollDismissesKeyboard(.immediately)
            .navigationTitle("词典")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showsAccount = true } label: { Image(systemName: shelf.sync.expired ? "person.badge.clock" : "person") }.accessibilityLabel(shelf.sync.account == nil ? "登录同步" : "账号") } }
            .sheet(isPresented: $showsAccount) { AccountSheet().environment(shelf).tint(.ink).presentationBackground(Color.paper).presentationDragIndicator(.visible) }
            .searchable(text: $query, prompt: "单词、词组或中文")
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .onSubmit(of: .search) { if answered == query, let first = hits.first, first.kind == .exact || first.kind == .form { path.append(.word(first.index, from: nil)) } }
            .task(id: query) { await look() }
            .onChange(of: path) { _, now in
                let last = now.lazy.compactMap { route -> String? in switch route { case .study: "study"; case .list(let source): source.name(in: book); default: nil } }.last
                UserDefaults.standard.set(last ?? "", forKey: "last")
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .list(let source): ListScreen(book: book, source: source) { path.append($0) }
                case .word(let index, let source): WordPager(book: book, source: source, start: index)
                case .study: StudyScreen(book: book) { path.append(.card($0)) }
                case .card(let index): WordPager(book: book, source: nil, start: index, isLookup: false)
                }
            }
        }
    }

    private func look() async {
        let asked = query, book = book
        let found = await Task.detached(priority: .userInitiated) { book.search(asked) }.value
        if !Task.isCancelled { hits = found; answered = asked }
    }

    private var front: some View {
        VStack(alignment: .leading, spacing: 30) {
            NavigationLink(value: Route.study) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("背单词").font(.song(22))
                        Text(shelf.deck.cards.isEmpty ? "还没有单词" : "\(shelf.deck.cards.count) 词 · \(shelf.deck.pages) 批" + (shelf.deck.forgotten.isEmpty ? "" : " · 忘了 \(shelf.deck.forgotten.count)")).font(.system(size: 13)).monospacedDigit().opacity(0.7)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(Color.paper).padding(.horizontal, 18).padding(.vertical, 16).background(Color.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }.buttonStyle(PressStyle()).accessibilityIdentifier("study")
            if !shelf.recent.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("最近查过").font(.system(size: 13)).foregroundStyle(Color.soft)
                        Spacer()
                        Button { shelf.forgetAll(); Haptic.tap() } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.soft).frame(width: 40, height: 28, alignment: .trailing) }.buttonStyle(PressStyle()).accessibilityLabel("清空最近查过")
                    }
                    Flow {
                        ForEach(shelf.recent.filter { book.index(of: $0) != nil }, id: \.self) { word in
                            Button { if let index = book.index(of: word) { path.append(.word(index, from: nil)) } } label: {
                                Text(word).font(.serif(17, 500)).lineLimit(1).padding(.horizontal, 14).frame(height: 36).background(Color.tile, in: Capsule())
                            }.buttonStyle(PressStyle())
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 16) {
                ScrollView(.horizontal) { HStack(spacing: 20) { ForEach(0..<5, id: \.self, content: tab) }.padding(.horizontal, 20) }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal).padding(.horizontal, -20)
                if shown < 2 { unitGrid } else { CoverSwitch(cover: $cover) { shelf.places.cover($0.page("families")) }; familyGrid }
            }
        }
        .foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 40)
    }
    private var unitGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 180), spacing: 8)], spacing: 8) {
            ForEach(book.units.filter { $0.b == shown }) { unit in
                NavigationLink(value: Route.list(.unit(unit.id))) {
                    tile { Text("\(unit.n)").font(.serif(26, 600)); Text("\(unit.w.count) 词").font(.system(size: 12)).foregroundStyle(Color.soft) }
                }.buttonStyle(PressStyle()).accessibilityLabel("\(unit.book) Unit \(unit.n)，\(unit.w.count) 词")
            }
        }
    }
    private var familyGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 8)], spacing: 8) {
            ForEach(book.families.filter { $0.kind.rawValue == shown - 2 }) { family in
                let hidden = cover != .none && !shelf.peeks(family.name, in: cover.page("families"))
                Button { if hidden { withAnimation(.easeOut(duration: 0.18)) { shelf.places.flip(family.name, in: cover.page("families")) } } else { path.append(.list(.family(family.id))) } } label: {
                    tile {
                        Text(family.brief).font(.serif(19, 600)).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .leading).modifier(Covered(on: hidden && cover == .english, fills: false))
                        HStack(spacing: 6) { Text(family.meaning).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).modifier(Covered(on: hidden && cover == .chinese, fills: false)); Text("\(family.words.count)").monospacedDigit() }.font(.system(size: 12)).foregroundStyle(Color.soft)
                    }
                }.buttonStyle(PressStyle()).accessibilityLabel(!hidden ? "\(family.form)，\(family.meaning)，\(family.words.count) 词" : cover == .english ? "英文盖住了，\(family.meaning)" : "\(family.form)，中文盖住了")
            }
        }
    }
    private func tile(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2, content: content).padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.tile, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
    private func tab(_ index: Int) -> some View {
        Button { withAnimation(.snappy(duration: 0.25)) { shown = index }; Haptic.tap() } label: {
            Text((Unit.books + Family.Kind.allCases.map(\.name))[index]).font(.song(19)).foregroundStyle(shown == index ? Color.ink : Color.soft.opacity(0.65)).padding(.vertical, 6)
                .overlay(alignment: .bottom) { if shown == index { Capsule().fill(Color.ink).frame(height: 2) } }
        }.buttonStyle(PressStyle()).accessibilityAddTraits(shown == index ? .isSelected : [])
    }

    @ViewBuilder private var results: some View {
        if hits.isEmpty { if answered == query { Nothing(symbol: "magnifyingglass", text: "没有找到") } }
        else {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(hits) { hit in
                    NavigationLink(value: Route.word(hit.index, from: nil)) { WordRow(entry: book.entries[hit.index], sense: hit.sense) }.buttonStyle(PressStyle())
                    Divider().overlay(Color.line)
                }
            }.padding(.horizontal, 20).padding(.bottom, 40)
        }
    }
}

struct WordRow: View {
    var entry: Entry
    var sense: Sense? = nil
    var hidesEnglish = false, hidesChinese = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.word).font(.serif(20, 600)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: hidesEnglish ? 130 : nil, alignment: .leading).modifier(Covered(on: hidesEnglish, fills: false))
                Text(line).font(.song(14)).foregroundStyle(Color.soft).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).modifier(Covered(on: hidesChinese, fills: false))
            }
            Spacer(minLength: 0)
            Text(entry.amount).font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.soft)
        }.padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private var line: String {
        guard let sense else { return entry.brief }
        return (sense.phrase.map { $0 + "  " } ?? (sense.part.isEmpty ? "" : sense.part + " ")) + (sense.text.isEmpty ? sense.context : sense.text)
    }
}

/// A unit of the list, or the words of one root.
struct ListScreen: View {
    @Environment(Shelf.self) private var shelf
    let book: Lexicon, source: Source, open: (Route) -> Void
    @State private var asking = false
    /// Only this page's own hide-and-check; it has nothing to do with the words being learned.
    @AppStorage("list.cover") private var cover = Cover.none
    @State private var drilling: DrillList?
    @State private var top: String?
    /// The list is laid out again once its place is known: only a new scroll view takes it over.
    @State private var turn = 0
    /// The name this list goes by in what the app remembers.
    private var page: String { source.name(in: book) }
    private var words: [Int] { source.words(in: book) }
    private var fresh: [String] { words.map { book.entries[$0].word }.filter { !shelf.owned.contains($0) } }
    private var title: (name: String, note: String?) {
        switch source {
        case .unit(let id): (book.unit(id).map { "\($0.book) Unit \($0.n)" } ?? "", nil)
        case .family(let id): (book.families[id].form, book.families[id].meaning)
        }
    }
    var body: some View {
        let fresh = fresh
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(words.map { book.entries[$0].word }, id: \.self) { word in
                    let index = book.index(of: word)!
                    VStack(spacing: 0) { HStack(spacing: 0) {
                        let hidden = cover != .none && !shelf.peeks(word, in: cover.page(page))
                        Button {
                            guard cover != .none else { open(.word(index, from: source)); return }
                            withAnimation(.easeOut(duration: 0.18)) { shelf.places.flip(word, in: cover.page(page)) }
                        } label: { WordRow(entry: book.entries[index], hidesEnglish: hidden && cover == .english, hidesChinese: hidden && cover == .chinese) }.buttonStyle(PressStyle())
                            .contextMenu { if cover != .none { Button("打开词条", systemImage: "book") { open(.word(index, from: source)) } }; Button("朗读", systemImage: "speaker.wave.2") { shelf.speak(book.entries[index].spoken) } }
                        AddButton(card: word).padding(.leading, 4)
                    }; Divider().overlay(Color.line) }.padding(.leading, 20).padding(.trailing, 8)
                }
            }.scrollTargetLayout().padding(.bottom, 40).column()
        }
        .scrollPosition(id: $top, anchor: .top).id(turn)
        .onAppear { if turn == 0 { top = shelf.places.rows[page]; turn = 1 } }.onChange(of: top) { _, now in if let now, turn > 0 { shelf.places.rows[page] = now } }
        .fullScreenCover(item: $drilling) { DrillScreen(book: book, list: $0).environment(shelf) }
        .page().navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 8) { CoverSwitch(cover: $cover) { shelf.places.cover($0.page(page)) }.padding(5).glass(Capsule()); DrillButton { drilling = DrillList(id: page, cards: words.map { book.entries[$0].word }) } }.padding(.bottom, 8)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(title.name).font(.headline(18)).lineLimit(1).minimumScaleFactor(0.5)
                    if let note = title.note { Text(note).font(.system(size: 11)).foregroundStyle(Color.soft) }
                }.frame(maxWidth: 190)
            }
            ToolbarItem(placement: .topBarTrailing) { Button("全部添加") { asking = true }.font(.system(size: 15)).disabled(fresh.isEmpty) }
        }
        .confirmationDialog("把这里的 \(fresh.count) 个词都加进单词表？", isPresented: $asking, titleVisibility: .visible) { Button("添加 \(fresh.count) 个") { withAnimation(.snappy) { _ = shelf.deck.add(fresh) }; Haptic.tap() } }
    }
}

/// One tap puts a word on the sheet, another takes it off.
struct AddButton: View {
    @Environment(Shelf.self) private var shelf
    let card: String
    var body: some View {
        let inside = shelf.owned.contains(card)
        Button { if inside { shelf.deck.remove(card) } else { shelf.deck.add([card]) }; Haptic.tap() } label: {
            Image(systemName: inside ? "checkmark" : "plus").font(.system(size: 16, weight: .medium)).foregroundStyle(inside ? Color.soft : Color.ink).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 48)
        }.buttonStyle(PressStyle()).accessibilityLabel(inside ? "\(card) 已在单词表" : "添加 \(card)")
    }
}
