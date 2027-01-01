import SwiftUI
import UIKit

/// The word sheet: words on one side, meanings on the other, a hundred at a time.
struct StudyScreen: View {
    @Environment(Shelf.self) private var shelf
    let book: Lexicon, open: (Int) -> Void
    /// The batch on screen; -1 is everything forgotten.
    @AppStorage("study.page") private var page = 0
    @AppStorage("study.hide") private var cover = Cover.none
    /// Which side the words and the circles stand on.
    @AppStorage("study.wordRight") private var wordRight = false
    @AppStorage("study.markRight") private var markRight = false
    @State private var drilling: DrillList?
    @State private var rows: [Card] = []
    @State private var top: String?
    /// Changes with every new set of rows, so the sheet starts from its top again.
    @State private var turn = 0
    @State private var width: CGFloat = 360
    @State private var importing = false
    @State private var clearing = false
    /// Choosing which meanings to learn, word after word.
    @State private var picking = false

    var body: some View {
        VStack(spacing: 0) {
            if !shelf.deck.cards.isEmpty { strip }
            sheet
        }
        .background(Color.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { if !rows.isEmpty { controls } }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(page < 0 ? "忘了的词" : Deck.name(page)).font(.headline(18))
                    if !rows.isEmpty { Text("\((rows.firstIndex { $0.id == top } ?? 0) + 1) / \(rows.count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.soft).accessibilityIdentifier("place") }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { importing = true } label: { Image(systemName: "plus") }.accessibilityLabel("添加单词")
                Menu {
                    Button(wordRight ? "单词放左边" : "单词放右边", systemImage: "arrow.left.arrow.right") { withAnimation(.easeOut(duration: 0.25)) { wordRight.toggle() }; Haptic.tap() }
                    Button(markRight ? "标记放左边" : "标记放右边", systemImage: markRight ? "circle.lefthalf.filled" : "circle.righthalf.filled") { withAnimation(.easeOut(duration: 0.25)) { markRight.toggle() }; Haptic.tap() }
                    Divider()
                    Button("复制这些单词", systemImage: "doc.on.doc") { UIPasteboard.general.string = rows.map(\.title).joined(separator: "\n"); Haptic.tap() }.disabled(rows.isEmpty)
                    Button("清空忘记标记", systemImage: "circle.slash") { clearing = true }.disabled(shelf.deck.forgotten.isEmpty)
                } label: { Image(systemName: "ellipsis") }.accessibilityLabel("更多")
            }
        }
        .toolbarBackground(Color.paper, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $importing, onDismiss: { load(keeping: true) }) { ImportSheet(book: book).environment(shelf).tint(.ink).presentationBackground(Color.paper).presentationDragIndicator(.visible) }
        .confirmationDialog("清空全部 \(shelf.deck.forgotten.count) 个忘记标记？", isPresented: $clearing, titleVisibility: .visible) { Button("清空", role: .destructive) { withAnimation(.snappy) { shelf.deck.forgotten = [] }; if page < 0 { show(0) } } }
        .onAppear { load(keeping: !rows.isEmpty) }
        .fullScreenCover(item: $drilling) { DrillScreen(book: book, list: $0).environment(shelf) }
        .onChange(of: shelf.news) { arrived() }
        .onChange(of: top) { _, now in if let now { shelf.places.rows[name] = now } }
    }

    // MARK: rows

    /// The name this batch goes by in what the app remembers.
    private var name: String { "study.\(page)" }

    private func load(keeping: Bool = false) {
        if page >= shelf.deck.pages { page = max(0, shelf.deck.pages - 1) }
        let cards = page < 0 ? shelf.deck.weak : shelf.deck.page(page)
        // Unmarking a word in the forgotten list leaves it in place until the list is opened again.
        if keeping, page < 0 { rows.removeAll { !shelf.owned.contains($0.id) }; return }
        rows = cards.compactMap { book.card($0, pick: shelf.deck.picks[$0]) }
        // Every batch opens where it was last left.
        if !keeping { let left = shelf.places.rows[name]; turn += 1; top = rows.contains { $0.id == left } ? left : rows.first?.id }
    }
    /// Another device changed something. The word at the top stays there if it is still in this batch.
    private func arrived() {
        if page >= shelf.deck.pages { load(); return }
        let next = (page < 0 ? rows.map(\.id).filter(shelf.owned.contains) : shelf.deck.page(page)).compactMap { book.card($0, pick: shelf.deck.picks[$0]) }
        guard next != rows else { return }
        let here = top; rows = next; turn += 1; top = next.contains { $0.id == here } ? here : next.first?.id
    }
    /// Same place, other rows: their heights differ, so the sheet is laid out anew around the word at the top.
    private func pick(_ on: Bool, at card: String? = nil) {
        let here = card ?? top ?? rows.first?.id
        withAnimation(.easeOut(duration: 0.2)) {
            picking = on
            rows = rows.compactMap { book.card($0.id, pick: shelf.deck.picks[$0.id]) }
            turn += 1; top = here
        }
        Haptic.tap()
    }
    private func show(_ index: Int) {
        // The batch already on screen: back to its top.
        if index == page { shelf.places.rows[name] = nil }
        withAnimation(.easeOut(duration: 0.2)) { page = index; load() }; Haptic.tap()
    }

    @ViewBuilder private var sheet: some View {
        if rows.isEmpty {
            ScrollView { Nothing(symbol: page < 0 ? "circle" : "square.and.pencil", text: page < 0 ? "没有忘了的词" : "还没有单词") }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { card in
                        if picking { PickRow(card: card, bits: book.bits(card.id)) { open(card.index) } } else {
                        SheetRow(card: card, isForgotten: shelf.deck.forgotten.contains(card.id), hidesWord: cover == .english && !peeks(card), hidesMeaning: cover == .chinese && !peeks(card), wordWidth: min(width, 720) * 0.4 - 24, wordRight: wordRight, markRight: markRight,
                                 mark: { mark(card) }, tap: { tap(card) })
                            .contextMenu {
                                Button("朗读", systemImage: "speaker.wave.2") { shelf.speak(card.spoken) }
                                Button("打开词条", systemImage: "book") { open(card.index) }
                                Button("选意思", systemImage: "checklist") { pick(true, at: card.id) }
                                Button("移出单词表", systemImage: "minus.circle", role: .destructive) { withAnimation(.snappy) { shelf.deck.remove(card.id); rows.removeAll { $0.id == card.id } } }
                            }
                        }
                    }
                }.scrollTargetLayout().column()
                if page >= 0, page + 1 < shelf.deck.pages {
                    Button { show(page + 1) } label: { HStack(spacing: 6) { Text(Deck.name(page + 1)); Image(systemName: "arrow.right") }.font(.system(size: 15, weight: .medium)).foregroundStyle(Color.ink).padding(.horizontal, 20).frame(height: 44).background(Color.tile, in: Capsule()) }
                        .buttonStyle(PressStyle()).padding(.vertical, 26).accessibilityIdentifier("next")
                } else { Color.clear.frame(height: 40) }
            }
            .scrollDismissesKeyboard(.immediately).scrollPosition(id: $top, anchor: .top).id(turn).transition(.opacity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
    }
    private func mark(_ card: Card) {
        withAnimation(.snappy(duration: 0.2)) { if shelf.deck.forgotten.remove(card.id) == nil { shelf.deck.forgotten.insert(card.id) } }
        Haptic.tap()
    }
    private func tap(_ card: Card) {
        guard cover != .none else { open(card.index); return }
        withAnimation(.easeOut(duration: 0.18)) { shelf.places.flip(card.id, in: cover.page("study")) }
    }
    private func peeks(_ card: Card) -> Bool { shelf.peeks(card.id, in: cover.page("study")) }

    // MARK: controls

    private var strip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    chip(-1) { HStack(spacing: 6) { Image(systemName: "circle.fill").font(.system(size: 9)); Text("忘了 \(shelf.deck.forgotten.count)").font(.system(size: 14, weight: .medium)).monospacedDigit().contentTransition(.numericText()) } }.accessibilityLabel("忘了的词，\(shelf.deck.forgotten.count) 个")
                    ForEach(0..<shelf.deck.pages, id: \.self) { index in chip(index) { Text("\(index + 1)").font(.serif(18, 600)) }.accessibilityLabel(Deck.name(index)) }
                }.padding(.horizontal, 16).padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .onAppear { reader.scrollTo(page, anchor: .center) }
            .onChange(of: page) { _, now in withAnimation(.snappy) { reader.scrollTo(now, anchor: .center) } }
        }
    }
    private func chip(_ index: Int, @ViewBuilder label: () -> some View) -> some View {
        let on = page == index
        return Button { show(index) } label: {
            label().foregroundStyle(on ? Color.paper : Color.ink).padding(.horizontal, 14).frame(minWidth: 44, minHeight: 36).background(on ? Color.ink : Color.tile, in: Capsule())
        }.buttonStyle(PressStyle()).id(index).accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var controls: some View {
        if picking {
            Button { pick(false) } label: { HStack(spacing: 7) { Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)); Text("选好了").font(.system(size: 15, weight: .medium)) }.foregroundStyle(Color.ink).padding(.horizontal, 24).frame(height: 50).glass(Capsule(), interactive: true) }
                .buttonStyle(PressStyle()).accessibilityLabel("选好了").padding(.bottom, 8)
        } else {
            HStack(spacing: 7) {
                round("checklist", "选意思") { pick(true) }
                CoverSwitch(cover: $cover, isSheet: true, flipped: wordRight) { was in shelf.places.cover(was.page("study"), rows.map(\.id)) }.padding(5).glass(Capsule())
                round("shuffle", "打乱全部单词") { withAnimation(.easeOut(duration: 0.25)) { shelf.deck.shuffle(); shelf.places.clear("study."); load() }; Haptic.tap() }
                DrillButton { drilling = DrillList(id: name, cards: rows.map(\.id), isSheet: true) }
            }.padding(.bottom, 8)
        }
    }
    private func round(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Color.ink).frame(width: 50, height: 50).glass(Circle(), interactive: true) }.buttonStyle(PressStyle()).accessibilityLabel(name)
    }
}

/// A word with every meaning as something to tap, and room for the user's own.
struct PickRow: View {
    @Environment(Shelf.self) private var shelf
    let card: Card, bits: [Bit], open: () -> Void
    @State private var writing = false
    @State private var draft = ""
    /// The user's own meaning being changed; nil while writing a new one.
    @State private var old: String?
    @FocusState private var focused: Bool
    var body: some View {
        let pick = shelf.deck.picks[card.id] ?? Pick()
        VStack(alignment: .leading, spacing: 10) {
            Button(action: open) {
                HStack(spacing: 6) { Text(card.title).font(.serif(21, 600)).foregroundStyle(Color.ink).multilineTextAlignment(.leading); Image(systemName: "chevron.right").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.soft); Spacer(minLength: 0) }.frame(minHeight: 34)
            }.buttonStyle(PressStyle()).accessibilityLabel("\(card.title)，打开词条")
            Flow(spacing: 7) {
                ForEach(Array(bits.enumerated()), id: \.element.id) { index, bit in
                    if !bit.part.isEmpty, index == 0 || bits[index - 1].part != bit.part { Text(bit.part).font(.serif(16, 400)).foregroundStyle(Color.soft).frame(height: 36).padding(.leading, index == 0 ? 0 : 5) }
                    chip(bit.text, on: pick.bits.contains(bit.id)) { shelf.deck.toggle(bit.id, for: card.id); Haptic.tap() }
                }
                ForEach(pick.words, id: \.self) { word in chip(word, on: true) { write(over: word) } }
                Button { write(over: nil) } label: { Image(systemName: "pencil").font(.system(size: 15)).foregroundStyle(Color.ink).frame(width: 44, height: 36).overlay(Capsule().strokeBorder(Color.line)) }.buttonStyle(PressStyle()).accessibilityLabel("自己写 \(card.title)")
            }
            if writing {
                HStack(spacing: 10) {
                    TextField("自己写意思", text: $draft).font(.song(16)).focused($focused).submitLabel(.done).onSubmit(keep).accessibilityIdentifier("own")
                    Button(action: keep) { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).frame(width: 40, height: 40) }.buttonStyle(PressStyle()).accessibilityLabel("写好了")
                }
                .padding(.leading, 14).padding(.trailing, 4).frame(minHeight: 46).overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.ink, lineWidth: 1))
                .onChange(of: focused) { _, now in if !now { keep() } }
            }
        }
        .foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 0.5).padding(.leading, 20) }
        .onDisappear { if writing { shelf.deck.write(draft, for: card.id, over: old); writing = false } }
    }
    private func chip(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.song(16)).foregroundStyle(on ? Color.paper : Color.ink).multilineTextAlignment(.leading).padding(.horizontal, 13).padding(.vertical, 5).frame(minHeight: 36).background(on ? Color.ink : Color.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }.buttonStyle(PressStyle()).accessibilityLabel("\(card.title) \(text)").accessibilityAddTraits(on ? .isSelected : [])
    }
    private func write(over word: String?) { if writing { shelf.deck.write(draft, for: card.id, over: old) }; old = word; draft = word ?? ""; withAnimation(.snappy(duration: 0.2)) { writing = true }; focused = true }
    private func keep() { guard writing else { return }; shelf.deck.write(draft, for: card.id, over: old); withAnimation(.snappy(duration: 0.2)) { writing = false } }
}

struct SheetRow: View {
    var card: Card, isForgotten: Bool, hidesWord: Bool, hidesMeaning: Bool, wordWidth: CGFloat, wordRight: Bool, markRight: Bool
    var mark: () -> Void, tap: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            if !markRight { circle }
            Button(action: tap) {
                HStack(spacing: 12) {
                    if wordRight { meaning; word } else { word; meaning }
                }.foregroundStyle(Color.ink).padding(.vertical, 10).padding(markRight ? .leading : .trailing, 16).frame(minHeight: 54)
            }
            .buttonStyle(PressStyle()).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel(hidesWord ? "单词盖住了，\(card.meaning)" : hidesMeaning ? "\(card.title)，意思盖住了" : "\(card.title)，\(card.meaning)")
            if markRight { circle }
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 0.5).padding(.leading, 16) }
    }
    private var word: some View { Text(card.title).font(.serif(20, 600)).lineLimit(2).minimumScaleFactor(0.65).multilineTextAlignment(.leading).modifier(Covered(on: hidesWord)).frame(width: wordWidth, alignment: .leading) }
    private var meaning: some View { Text(card.meaning).font(.song(15)).lineSpacing(2).lineLimit(3).multilineTextAlignment(.leading).modifier(Covered(on: hidesMeaning)).frame(maxWidth: .infinity, alignment: .leading) }
    private var circle: some View {
        Button(action: mark) {
            Image(systemName: isForgotten ? "circle.fill" : "circle").font(.system(size: 19, weight: .light)).foregroundStyle(isForgotten ? Color.ink : Color.soft.opacity(0.7)).contentTransition(.symbolEffect(.replace)).frame(width: 48).frame(maxHeight: .infinity)
        }.buttonStyle(PressStyle()).accessibilityLabel(isForgotten ? "取消标记 \(card.title)" : "标记忘了 \(card.title)")
    }
}

/// Paste anything; the words the dictionary knows can go onto the sheet.
struct ImportSheet: View {
    @Environment(Shelf.self) private var shelf
    @Environment(\.dismiss) private var dismiss
    let book: Lexicon
    @State private var text = ""
    @State private var reading = Reading()
    @State private var chosen: Set<String> = []
    @FocusState private var typing: Bool
    private var fresh: [Reading.Item] { reading.found.filter { !shelf.owned.contains($0.id) } }

    var body: some View {
        let fresh = fresh, old = reading.found.count - fresh.count
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $text).focused($typing).font(.system(size: 16)).scrollContentBackground(.hidden).autocorrectionDisabled().textInputAutocapitalization(.never).padding(.horizontal, 10).padding(.vertical, 8).accessibilityIdentifier("import")
                        if text.isEmpty { Text("粘贴单词或一段文字").font(.system(size: 16)).foregroundStyle(Color.soft).padding(.horizontal, 15).padding(.vertical, 16).allowsHitTesting(false) }
                    }.frame(height: 150).background(Color.tile, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    HStack {
                        PasteButton(payloadType: String.self) { items in Task { @MainActor in text = items.joined(separator: "\n"); typing = false } }.labelStyle(.titleAndIcon).buttonBorderShape(.capsule).tint(Color.ink)
                        Spacer()
                        if !text.isEmpty { Button("清空") { text = "" }.font(.system(size: 15)).foregroundStyle(Color.soft) }
                    }
                    if !fresh.isEmpty {
                        VStack(spacing: 0) {
                            HStack {
                                Text("认出 \(fresh.count) 个新词").font(.system(size: 13)).foregroundStyle(Color.soft)
                                Spacer()
                                Button(chosen.count == fresh.count ? "全不选" : "全选") { chosen = chosen.count == fresh.count ? [] : Set(fresh.map(\.id)); Haptic.tap() }.font(.system(size: 14, weight: .medium))
                            }.padding(.bottom, 6)
                            LazyVStack(spacing: 0) { ForEach(fresh, content: row) }
                        }
                    }
                    if !text.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            if old > 0 { Text("\(old) 个已经在单词表里") }
                            if !reading.unknown.isEmpty { Text("词典里没有 \(reading.unknown.count) 个：\(reading.unknown.prefix(200).joined(separator: "、"))").textSelection(.enabled) }
                        }.font(.system(size: 13)).lineSpacing(4).foregroundStyle(Color.soft)
                    }
                }.foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 30).column()
            }
            .page().scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button("添加 \(chosen.count) 个") { shelf.deck.add(fresh.map(\.id).filter(chosen.contains)); UINotificationFeedbackGenerator().notificationOccurred(.success); dismiss() }
                    .buttonStyle(SolidButton()).disabled(chosen.isEmpty).padding(.horizontal, 20).padding(.vertical, 10).column().background(Color.paper).accessibilityIdentifier("confirm")
            }
            .navigationTitle("添加单词").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("关闭") } }
        }
        .task(id: text) {
            try? await Task.sleep(for: .milliseconds(200))
            let asked = text, book = book
            let found = await Task.detached(priority: .userInitiated) { book.read(asked) }.value
            guard !Task.isCancelled else { return }
            reading = found; chosen = Set(found.found.filter { !$0.isMinor && !shelf.owned.contains($0.id) }.map(\.id))
        }
    }
    private func row(_ item: Reading.Item) -> some View {
        let on = chosen.contains(item.id), card = book.card(item.id)
        return Button { if chosen.remove(item.id) == nil { chosen.insert(item.id) }; Haptic.tap() } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 19, weight: .light)).foregroundStyle(on ? Color.ink : Color.soft)
                Text(card?.title ?? "").font(.serif(18, 600)).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 8)
                Text(card.map { item.id.hasPrefix("~") ? $0.meaning : book.entries[$0.index].recall(parts: true) } ?? "").font(.song(13)).foregroundStyle(Color.soft).lineLimit(1)
            }.padding(.vertical, 10).overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 0.5) }
        }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }
}
