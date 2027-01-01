import AVFoundation
import SwiftUI

/// What the whole app shares: the word list, the words looked up lately, and the voice.
@MainActor @Observable final class Shelf {
    private(set) var book: Lexicon?
    /// The words being learned.
    var deck = Deck() {
        didSet {
            guard deck != oldValue else { return }
            owned = Set(deck.cards)
            guard !arriving, var next = ledger else { return }
            next.journal.record(deck); next.dirty = true; ledger = next; sync.touch()
        }
    }
    /// The same sheet with the time of every change; this is what is kept and synced.
    private(set) var ledger: Ledger? { didSet { if let ledger, ledger != oldValue { DeckFile.save(ledger) } } }
    /// Grows when something came in from another device.
    private(set) var news = 0
    let sync = Sync()
    @ObservationIgnored private var arriving = false
    @ObservationIgnored private var first: [String] = []
    private(set) var owned: Set<String> = []
    /// Sentences for every meaning of a word; they arrive a moment after the words.
    private(set) var samples: [String: [Sample?]] = [:]
    /// What the meanings of each word grow out of.
    private(set) var cores: [String: [Core]] = [:]
    private(set) var recent: [String] = UserDefaults.standard.stringArray(forKey: "recent") ?? []

    func open() async {
        guard book == nil else { return }
        let loaded = await Task.detached(priority: .userInitiated) { () -> Lexicon? in
            func file(_ name: String, _ type: String) -> Data? { Bundle.main.url(forResource: name, withExtension: type).flatMap { try? Data(contentsOf: $0) } }
            guard let words = file("words", "json"), let lexicon = file("lexicon", "txt"), let exceptions = file("exceptions", "txt") else { return nil }
            return try? Lexicon(json: words, roots: file("roots", "json"), lemmas: Lemmatizer(lexicon: String(decoding: lexicon, as: UTF8.self), exceptions: String(decoding: exceptions, as: UTF8.self)))
        }.value
        if let loaded, let url = Bundle.main.url(forResource: "batch", withExtension: "txt"), let text = try? String(contentsOf: url, encoding: .utf8) {
            var deck = Deck(); deck.add(text.split(whereSeparator: \.isNewline).compactMap { loaded.match(String($0), forms: false) }); first = deck.cards
        }
        if let saved = DeckFile.load() { keep(saved) }
        else {
            var fresh = Ledger(journal: Journal(start: first))
            if let old = DeckFile.old() { fresh.journal.record(old) }
            keep(fresh)
        }
        sync.shelf = self
        cores = await Task.detached(priority: .userInitiated) { Bundle.main.url(forResource: "cores", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? Core.read($0) } ?? [:] }.value
        withAnimation(.easeOut(duration: 0.3)) { book = loaded }
        samples = await Task.detached(priority: .userInitiated) { Bundle.main.url(forResource: "examples", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? Sample.read($0) } ?? [:] }.value
    }

    private func keep(_ next: Ledger) {
        ledger = next
        let shown = next.journal.deck
        if shown != deck { arriving = true; deck = shown; arriving = false; news += 1 }
    }

    /// The run through that list, as it was left.
    func drill(_ list: String) -> Drill? { ledger?.journal.drills[list]?.v }
    func keep(_ drill: Drill, for list: String) {
        guard var next = ledger else { return }
        next.journal.record(drill, for: list); guard next != ledger else { return }
        next.dirty = true; ledger = next; sync.touch(after: 6)
    }
    /// What is uncovered and where each page was left; for this device only.
    @ObservationIgnored var places = Places.load() { didSet { if places != oldValue { places.save(); if places.peeks != uncovered { uncovered = places.peeks } } } }
    /// Kept apart, so that scrolling draws nothing again.
    private var uncovered: [String: Set<String>] = Places.load().peeks
    func peeks(_ row: String, in page: String) -> Bool { uncovered[page]?.contains(row) ?? false }
    func enter(_ uid: String) { if var next = ledger { next.enter(uid, start: first); keep(next) } }
    func take(_ answer: Ledger.Answer, sent: Int64?) { if var next = ledger { next.take(answer, sent: sent); keep(next) } }

    func remember(_ word: String) {
        guard recent.first != word else { return }
        recent = Array(([word] + recent.filter { $0 != word }).prefix(20))
        UserDefaults.standard.set(recent, forKey: "recent")
    }
    func forgetAll() { withAnimation(.snappy) { recent = [] }; UserDefaults.standard.removeObject(forKey: "recent") }

    func speak(_ text: String) { Voice.shared.say(text) }
}

extension Places {
    private static let url = URL.applicationSupportDirectory.appending(path: "places.json")
    private static let writer = Writer<Places>(url)
    static func load() -> Places { (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Places.self, from: $0) } ?? Places() }
    func save() { Self.writer.save(self) }
    static func finish() { writer.finish() }
}

/// Puts the newest state on the disk. While one is being written only the latest of those that follow is kept,
/// so quick tapping never builds up a queue that closing the app would cut off.
final class Writer<Value: Encodable & Sendable>: @unchecked Sendable {
    private let url: URL, queue = DispatchQueue(label: "cidian.writer", qos: .userInitiated), lock = NSLock()
    private var waiting: Value?
    init(_ url: URL) { self.url = url }
    func save(_ value: Value) {
        let isFirst = lock.withLock { let was = waiting == nil; waiting = value; return was }
        if isFirst { queue.async { self.write() } }
    }
    private func write() {
        guard let value = lock.withLock({ let value = waiting; waiting = nil; return value }) else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
    /// Waits until everything is written: the app is being left.
    func finish() { queue.sync { write() } }
}

enum DeckFile {
    private static let url = URL.applicationSupportDirectory.appending(path: "sheet.json")
    private static let writer = Writer<Ledger>(url)
    /// The sheet as version 1.1 kept it.
    static func old() -> Deck? { (try? Data(contentsOf: .applicationSupportDirectory.appending(path: "deck.json"))).flatMap { try? JSONDecoder().decode(Deck.self, from: $0) } }
    static func load() -> Ledger? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let ledger = try? JSONDecoder().decode(Ledger.self, from: data) { return ledger }
        // Never write over marks that could not be read.
        try? FileManager.default.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json"))
        return nil
    }
    static func save(_ ledger: Ledger) { writer.save(ledger) }
    static func finish() { writer.finish() }
}

/// Speaks on a queue of its own: asking the system for its voices can take seconds the first time, and must not hold up the screen.
final class Voice: @unchecked Sendable {
    static let shared = Voice()
    private let queue = DispatchQueue(label: "cidian.voice", qos: .userInitiated)
    private var synthesizer: AVSpeechSynthesizer?
    private var speaker: AVSpeechSynthesisVoice?
    func say(_ text: String) {
        queue.async { [self] in
            if synthesizer == nil {
                synthesizer = AVSpeechSynthesizer()
                speaker = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-US" }.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "en-US")
                try? AVAudioSession.sharedInstance().setCategory(.playback, options: .duckOthers)
            }
            synthesizer?.stopSpeaking(at: .immediate)
            let line = AVSpeechUtterance(string: text); line.voice = speaker; line.rate = 0.46
            synthesizer?.speak(line)
        }
    }
}
