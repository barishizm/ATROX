import AVFoundation
import NaturalLanguage
import Observation

/// Reads a coach answer aloud, one message at a time: for people who cannot read the screen, or would rather listen.
@MainActor
@Observable
final class SpeechReader {
    /// The message being read, if any.
    private(set) var speakingID: UUID?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var delegate: Delegate?
    /// The utterance now playing, so a late "finished" of an earlier one cannot clear a newer message.
    @ObservationIgnored private var current: ObjectIdentifier?

    init() {
        let delegate = Delegate { [weak self] finished in
            guard let self, finished == current else { return }
            stop()
        }
        self.delegate = delegate
        synthesizer.delegate = delegate
    }

    func isSpeaking(_ id: UUID) -> Bool { speakingID == id }

    /// Starts reading `text`, or stops when this message is already being read. Another message stops first.
    func toggle(id: UUID, text: String, locale: Locale) {
        if speakingID == id {
            stop()
            return
        }
        stop()
        let spoken = Self.plainText(text)
        guard !spoken.isEmpty else { return }
        let audio = AVAudioSession.sharedInstance()
        // Plays even with the silent switch on, like any app the user asked to speak; other audio is lowered meanwhile.
        try? audio.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? audio.setActive(true)
        let utterance = AVSpeechUtterance(string: spoken)
        utterance.voice = Self.bestVoice(for: Self.language(of: spoken) ?? locale.language.languageCode?.identifier ?? "en")
        speakingID = id
        current = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    func stop() {
        guard speakingID != nil || synthesizer.isSpeaking else { return }
        speakingID = nil
        current = nil
        synthesizer.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// The language the answer is written in: the coach answers in the user's language, which need not be the app's.
    nonisolated static func language(of text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.dominantLanguage?.rawValue
    }

    /// The best installed voice for `language`: premium, then enhanced, then the default one. Better voices are
    /// downloaded by the user in Settings > Accessibility > Spoken Content > Voices; an app cannot fetch them.
    static func bestVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let region = Locale.current.region?.identifier
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.split(separator: "-").first.map(String.init) == language
                && !$0.voiceTraits.contains(.isNoveltyVoice)
        }
        let best = candidates.max { lhs, rhs in
            rank(lhs, region: region) < rank(rhs, region: region)
        }
        return best ?? AVSpeechSynthesisVoice(language: language)
    }

    private static func rank(_ voice: AVSpeechSynthesisVoice, region: String?) -> Int {
        let quality = switch voice.quality {
        case .premium: 2
        case .enhanced: 1
        default: 0
        }
        let sameRegion = region.map { voice.language.hasSuffix("-\($0)") } ?? false
        return quality * 2 + (sameRegion ? 1 : 0)
    }

    /// The answer as it should sound: Markdown marks, table pipes and code fences are not read out.
    nonisolated static func plainText(_ markdown: String) -> String {
        MarkdownBlocks.parse(markdown).map { block -> String in
            switch block {
            case .paragraph(let text), .heading(let text): inline(text)
            case .bullets(let items), .numbered(let items): items.map(inline).joined(separator: "\n")
            case .table(let header, let rows): ([header] + rows).map { $0.map(inline).joined(separator: ", ") }.joined(separator: "\n")
            case .code(let code): code
            }
        }
        .joined(separator: "\n\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func inline(_ text: String) -> String {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard let attributed = try? AttributedString(markdown: text, options: options) else { return text }
        return String(attributed.characters)
    }

    /// The synthesizer reports on its own queue; the reader only needs to hear that reading ended.
    private final class Delegate: NSObject, AVSpeechSynthesizerDelegate, Sendable {
        private let finished: @MainActor @Sendable (ObjectIdentifier) -> Void

        init(finished: @escaping @MainActor @Sendable (ObjectIdentifier) -> Void) { self.finished = finished }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            let id = ObjectIdentifier(utterance)
            Task { @MainActor in finished(id) }
        }
    }
}
