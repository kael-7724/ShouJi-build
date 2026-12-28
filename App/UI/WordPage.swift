import SwiftUI

/// One word, or a unit's words side by side to swipe through.
struct WordPager: View {
    @Environment(Shelf.self) private var shelf
    let book: Lexicon, source: Source?, start: Int
    var isLookup = true
    @State private var current: Int?
    private var words: [Int] { source?.words(in: book) ?? [start] }
    private var place: Int { words.firstIndex(of: current ?? start) ?? 0 }

    var body: some View {
        Group {
            if source == nil { WordPage(entry: book.entries[start], parts: book.parts(of: start), linksUnits: true) }
            else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(words, id: \.self) { index in WordPage(entry: book.entries[index], parts: book.parts(of: index), linksUnits: false).containerRelativeFrame(.horizontal) }
                    }.scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging).scrollPosition(id: $current).scrollIndicators(.hidden)
            }
        }
        .page().navigationBarTitleDisplayMode(.inline)
        // Side by side pages would otherwise get a tinted bar above them.
        .toolbarBackground(Color.paper, for: .navigationBar).toolbarBackground(source == nil ? .automatic : .visible, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { AddButton(card: book.entries[words[place]].word) } }
        .toolbar { if source != nil { ToolbarItem(placement: .principal) { Text("\(place + 1) / \(words.count)").font(.system(size: 14)).monospacedDigit().foregroundStyle(Color.soft) } } }
        .onAppear { if current == nil { current = start }; if source == nil, isLookup { shelf.remember(book.entries[start].word) } }
    }
}

struct WordPage: View {
    @Environment(Shelf.self) private var shelf
    let entry: Entry, parts: [Family], linksUnits: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack(alignment: .center, spacing: 14) {
                    Text(entry.word).font(.serif(40, 600)).lineLimit(2).minimumScaleFactor(0.6).textSelection(.enabled).accessibilityIdentifier("word")
                    Spacer(minLength: 0)
                    Button { shelf.speak(entry.spoken); Haptic.tap() } label: { Image(systemName: "speaker.wave.2").font(.system(size: 18)).frame(width: 48, height: 48).glass(Circle(), interactive: true) }.buttonStyle(PressStyle()).accessibilityLabel("朗读")
                }
                ForEach(entry.g, id: \.self, content: listing)
                if !parts.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) { Text("词根词缀").font(.system(size: 13)).foregroundStyle(Color.soft); Rectangle().fill(Color.line).frame(height: 1) }
                        Flow {
                            ForEach(parts) { part in
                                NavigationLink(value: Route.list(.family(part.id))) {
                                    HStack(alignment: .firstTextBaseline, spacing: 7) { Text(short(part)).font(.serif(17, 600)); Text(part.meaning).font(.system(size: 12)).foregroundStyle(Color.soft) }.lineLimit(1).padding(.horizontal, 13).frame(height: 36).background(Color.tile, in: Capsule())
                                }.buttonStyle(PressStyle()).accessibilityLabel("\(part.form)，\(part.meaning)")
                            }
                        }
                    }
                }
            }
            .foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 60).column()
        }
    }

    /// Of "con- / com- / col-" only the one this word begins with.
    private func short(_ part: Family) -> String {
        let forms = part.form.components(separatedBy: " / "), word = entry.spoken
        let hit = forms.filter { form in
            let bare = form.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            switch part.kind { case .prefix: return word.hasPrefix(bare); case .root: return word.contains(bare); case .suffix: return word.hasSuffix(bare) }
        }.max { $0.count < $1.count }
        return hit ?? forms[0]
    }

    private func listing(_ listing: Listing) -> some View {
        let meanings = listing.s.filter { $0.phrase == nil }, phrases = listing.s.filter { $0.phrase != nil }
        return VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(listing.u, id: \.self) { place in
                        let name = "\(Unit.books[place[0]]) Unit \(place[1])"
                        if linksUnits { NavigationLink(value: Route.list(.unit(place[0] * 100 + place[1]))) { chip(name) }.buttonStyle(PressStyle()) } else { chip(name) }
                    }
                    Text(listing.isUnseen ? "真题未考" : "真题 \(listing.countText) 次").font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.soft).padding(.leading, 4)
                }
                if listing.isAdded { Text("词表里这个词没有释义，下面是补充的").font(.system(size: 13)).foregroundStyle(Color.soft) }
            }
            if !meanings.isEmpty { VStack(alignment: .leading, spacing: 18) { ForEach(Array(meanings.enumerated()), id: \.offset) { row($0.element, listing) } } }
            if !phrases.isEmpty {
                VStack(alignment: .leading, spacing: 18) {
                    if !meanings.isEmpty { HStack(spacing: 12) { Text("词组").font(.system(size: 13)).foregroundStyle(Color.soft); Rectangle().fill(Color.line).frame(height: 1) } }
                    ForEach(Array(phrases.enumerated()), id: \.offset) { row($0.element, listing) }
                }
            }
        }
    }
    private func chip(_ name: String) -> some View { Text(name).font(.system(size: 13, weight: .medium)).padding(.horizontal, 11).frame(height: 28).background(Color.tile, in: Capsule()) }

    /// Meanings the list prints in bold stay in full ink, the rare ones step back.
    private func row(_ sense: Sense, _ listing: Listing) -> some View {
        let strong = sense.isKey || listing.isUnseen
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            if sense.phrase == nil { Text(sense.part).font(.serif(16, 400)).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.6).frame(width: 44, alignment: .leading) }
            VStack(alignment: .leading, spacing: 4) {
                if let phrase = sense.phrase { Text((sense.part.isEmpty ? "" : sense.part + " ") + phrase).font(.serif(20, 600)) }
                Text(sense.text.isEmpty ? sense.context : sense.text).font(.song(sense.phrase == nil ? 19 : 17)).lineSpacing(3)
                if !sense.context.isEmpty, !sense.text.isEmpty { Text(sense.context).font(.song(14)).foregroundStyle(Color.soft).lineSpacing(3) }
            }.foregroundStyle(strong ? Color.ink : Color.soft).textSelection(.enabled)
            Spacer(minLength: 14)
            if let amount = listing.amount(sense) { Text(amount).font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.soft) }
        }.accessibilityElement(children: .combine)
    }
}
