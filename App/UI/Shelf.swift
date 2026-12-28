import AVFoundation
import SwiftUI

/// What the whole app shares: the word list, the words looked up lately, and the voice.
@MainActor @Observable final class Shelf {
    private(set) var book: Lexicon?
    /// The words being learned.
    var deck = Deck() { didSet { guard deck != oldValue else { return }; owned = Set(deck.cards); if ready { DeckFile.save(deck) } } }
    private(set) var owned: Set<String> = []
    @ObservationIgnored private var ready = false
    private(set) var recent: [String] = UserDefaults.standard.stringArray(forKey: "recent") ?? []

    func open() async {
        guard book == nil else { return }
        let loaded = await Task.detached(priority: .userInitiated) { () -> Lexicon? in
            func file(_ name: String, _ type: String) -> Data? { Bundle.main.url(forResource: name, withExtension: type).flatMap { try? Data(contentsOf: $0) } }
            guard let words = file("words", "json"), let lexicon = file("lexicon", "txt"), let exceptions = file("exceptions", "txt") else { return nil }
            return try? Lexicon(json: words, roots: file("roots", "json"), lemmas: Lemmatizer(lexicon: String(decoding: lexicon, as: UTF8.self), exceptions: String(decoding: exceptions, as: UTF8.self)))
        }.value
        if let saved = DeckFile.load() { deck = saved; ready = true }
        else if let loaded, let url = Bundle.main.url(forResource: "batch", withExtension: "txt"), let first = try? String(contentsOf: url, encoding: .utf8) {
            ready = true
            deck.add(first.split(whereSeparator: \.isNewline).compactMap { loaded.match(String($0), forms: false) })
        } else { ready = true }
        withAnimation(.easeOut(duration: 0.3)) { book = loaded }
    }

    func remember(_ word: String) {
        guard recent.first != word else { return }
        recent = Array(([word] + recent.filter { $0 != word }).prefix(20))
        UserDefaults.standard.set(recent, forKey: "recent")
    }
    func forgetAll() { withAnimation(.snappy) { recent = [] }; UserDefaults.standard.removeObject(forKey: "recent") }

    func speak(_ text: String) { Voice.shared.say(text) }
}

enum DeckFile {
    private static let url = URL.applicationSupportDirectory.appending(path: "deck.json")
    private static let queue = DispatchQueue(label: "cidian.deck", qos: .utility)
    static func load() -> Deck? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let deck = try? JSONDecoder().decode(Deck.self, from: data) { return deck }
        // Never write over marks that could not be read.
        try? FileManager.default.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json"))
        return nil
    }
    static func save(_ deck: Deck) {
        queue.async {
            try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try? JSONEncoder().encode(deck).write(to: url, options: .atomic)
        }
    }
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
