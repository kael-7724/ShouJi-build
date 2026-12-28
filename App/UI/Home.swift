import SwiftUI

struct Home: View {
    @Environment(Shelf.self) private var shelf
    let book: Lexicon
    @State private var path: [Route] = []
    @State private var query = ""
    @State private var hits: [Hit] = []
    @State private var answered = ""
    @AppStorage("shelf") private var shown = 0

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if query.trimmingCharacters(in: .whitespaces).isEmpty { front } else { results }
            }
            .page().scrollDismissesKeyboard(.immediately)
            .navigationTitle("词典")
            .searchable(text: $query, prompt: "单词、词组或中文")
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .onSubmit(of: .search) { if answered == query, let first = hits.first, first.kind == .exact || first.kind == .form { path.append(.word(first.index, unit: nil)) } }
            .task(id: query) { await look() }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .unit(let id): if let unit = book.unit(id) { UnitScreen(book: book, unit: unit) }
                case .word(let index, let unit): WordPager(book: book, unit: unit.flatMap(book.unit), start: index)
                case .study: StudyScreen(book: book) { path.append(.card($0)) }
                case .card(let index): WordPager(book: book, unit: nil, start: index, isLookup: false)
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
                            Button { if let index = book.index(of: word) { path.append(.word(index, unit: nil)) } } label: {
                                Text(word).font(.serif(17, 500)).lineLimit(1).padding(.horizontal, 14).frame(height: 36).background(Color.tile, in: Capsule())
                            }.buttonStyle(PressStyle())
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 22) { ForEach(0..<2, id: \.self, content: tab); Spacer() }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 180), spacing: 8)], spacing: 8) {
                    ForEach(book.units.filter { $0.b == shown }) { unit in
                        NavigationLink(value: Route.unit(unit.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(unit.n)").font(.serif(26, 600))
                                Text("\(unit.w.count) 词").font(.system(size: 12)).foregroundStyle(Color.soft)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.tile, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        }.buttonStyle(PressStyle()).accessibilityLabel("\(unit.book) Unit \(unit.n)，\(unit.w.count) 词")
                    }
                }
            }
        }
        .foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 40)
    }
    private func tab(_ index: Int) -> some View {
        Button { withAnimation(.snappy(duration: 0.25)) { shown = index }; Haptic.tap() } label: {
            Text(Unit.books[index]).font(.song(20)).foregroundStyle(shown == index ? Color.ink : Color.soft.opacity(0.65)).padding(.vertical, 6)
                .overlay(alignment: .bottom) { if shown == index { Capsule().fill(Color.ink).frame(height: 2) } }
        }.buttonStyle(PressStyle()).accessibilityAddTraits(shown == index ? .isSelected : [])
    }

    @ViewBuilder private var results: some View {
        if hits.isEmpty { if answered == query { Nothing(symbol: "magnifyingglass", text: "没有找到") } }
        else {
            LazyVStack(alignment: .leading, spacing: 0) {
                if hits[0].kind == .near { Text("没有这个词，你要找的可能是").font(.system(size: 13)).foregroundStyle(Color.soft).padding(.bottom, 6) }
                ForEach(hits) { hit in
                    NavigationLink(value: Route.word(hit.index, unit: nil)) { WordRow(entry: book.entries[hit.index], sense: hit.sense) }.buttonStyle(PressStyle())
                    Divider().overlay(Color.line)
                }
            }.padding(.horizontal, 20).padding(.bottom, 40)
        }
    }
}

struct WordRow: View {
    var entry: Entry
    var sense: Sense? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.word).font(.serif(20, 600)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(line).font(.song(14)).foregroundStyle(Color.soft).lineLimit(1)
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

struct UnitScreen: View {
    @Environment(Shelf.self) private var shelf
    let book: Lexicon, unit: Unit
    @State private var asking = false
    private var fresh: [String] { unit.w.map { book.entries[$0].word }.filter { !shelf.owned.contains($0) } }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(unit.w, id: \.self) { index in
                    HStack(spacing: 0) {
                        NavigationLink(value: Route.word(index, unit: unit.id)) { WordRow(entry: book.entries[index]) }.buttonStyle(PressStyle())
                        AddButton(card: book.entries[index].word).padding(.leading, 4)
                    }
                    Divider().overlay(Color.line)
                }
            }.padding(.leading, 20).padding(.trailing, 8).padding(.bottom, 40).column()
        }
        .page().navigationTitle("\(unit.book) Unit \(unit.n)").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("全部添加") { asking = true }.font(.system(size: 15)).disabled(fresh.isEmpty) } }
        .confirmationDialog("把这个单元的 \(fresh.count) 个词都加进单词表？", isPresented: $asking, titleVisibility: .visible) { Button("添加 \(fresh.count) 个") { withAnimation(.snappy) { _ = shelf.deck.add(fresh) }; Haptic.tap() } } message: { Text("已经在表里的不会重复加") }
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
