import AVFoundation
import SwiftUI

/// What the whole app shares: the word list, the words looked up lately, and the voice.
@MainActor @Observable final class Shelf {
    private(set) var book: Lexicon?
    private(set) var recent: [String] = UserDefaults.standard.stringArray(forKey: "recent") ?? []
    @ObservationIgnored private let voice = AVSpeechSynthesizer()
    @ObservationIgnored private var speaker: AVSpeechSynthesisVoice?

    func open() async {
        guard book == nil else { return }
        let loaded = await Task.detached(priority: .userInitiated) { () -> Lexicon? in
            func file(_ name: String, _ type: String) -> Data? { Bundle.main.url(forResource: name, withExtension: type).flatMap { try? Data(contentsOf: $0) } }
            guard let words = file("words", "json"), let lexicon = file("lexicon", "txt"), let exceptions = file("exceptions", "txt") else { return nil }
            return try? Lexicon(json: words, lemmas: Lemmatizer(lexicon: String(decoding: lexicon, as: UTF8.self), exceptions: String(decoding: exceptions, as: UTF8.self)))
        }.value
        withAnimation(.easeOut(duration: 0.3)) { book = loaded }
    }

    func remember(_ word: String) {
        guard recent.first != word else { return }
        recent = Array(([word] + recent.filter { $0 != word }).prefix(20))
        UserDefaults.standard.set(recent, forKey: "recent")
    }
    func forgetAll() { withAnimation(.snappy) { recent = [] }; UserDefaults.standard.removeObject(forKey: "recent") }

    func speak(_ text: String) {
        voice.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .duckOthers)
        if speaker == nil { speaker = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-US" }.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "en-US") }
        let line = AVSpeechUtterance(string: text); line.voice = speaker; line.rate = 0.46
        voice.speak(line)
    }
}
