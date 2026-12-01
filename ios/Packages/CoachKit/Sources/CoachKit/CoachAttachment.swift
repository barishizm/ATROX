import Foundation

/// What the user attaches to one message: a photo (sent to the model and seen once), or a file whose text the app read.
public enum CoachAttachment: Sendable, Equatable {
    /// `jpeg` is the upload (already downsized); `thumbnail` stays on this device for the bubble.
    case image(jpeg: Data, thumbnail: Data?)
    /// `text` is what the app read from the file, already cut to `CoachAttachment.maxDocumentLength`.
    case document(name: String, text: String)

    /// The server's caps (`supabase/functions/_shared/schema.ts`).
    public static let maxDocumentLength = 12_000
    public static let maxImageBytes = 1_500_000
    public static let maxNameLength = 120

    /// Text cut to the server's limit; nil when nothing readable is left.
    public static func readDocument(name: String, text: String) -> CoachAttachment? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNameLength))
        guard !clean.isEmpty, !title.isEmpty else { return nil }
        return .document(name: title, text: String(clean.prefix(maxDocumentLength)))
    }

    /// What the bubble shows (and what the cache keeps): never the upload itself.
    public var summary: CoachMessage.Attachment {
        switch self {
        case .image(_, let thumbnail): CoachMessage.Attachment(kind: .photo, name: nil, thumbnail: thumbnail)
        case .document(let name, _): CoachMessage.Attachment(kind: .file, name: name, thumbnail: nil)
        }
    }

    var json: (key: String, value: [String: String]) {
        switch self {
        case .image(let jpeg, _): ("image", ["base64": jpeg.base64EncodedString(), "media_type": "image/jpeg"])
        case .document(let name, let text): ("document", ["name": name, "text": text])
        }
    }
}

public extension CoachMessage {
    /// A photo or a file shown with the user's message.
    struct Attachment: Sendable, Codable, Equatable {
        public enum Kind: String, Sendable, Codable { case photo, file }
        public let kind: Kind
        public let name: String?
        /// Only on the device that sent it; messages loaded from the server have none.
        public let thumbnail: Data?

        public init(kind: Kind, name: String?, thumbnail: Data?) {
            self.kind = kind
            self.name = name
            self.thumbnail = thumbnail
        }
    }

    /// The server stores a marker line (`[photo]` or `[file: name]`) after the user's text instead of the attachment.
    /// Splits it off so the bubble shows the text and a chip, not the raw marker.
    static func splittingMarker(_ text: String) -> (text: String, attachment: Attachment?) {
        guard let newline = text.lastIndex(of: "\n") else { return (text, nil) }
        let line = text[text.index(after: newline)...]
        let body = String(text[..<newline])
        if line == "[photo]" { return (body, Attachment(kind: .photo, name: nil, thumbnail: nil)) }
        if line.hasPrefix("[file: "), line.hasSuffix("]") {
            let name = line.dropFirst("[file: ".count).dropLast()
            return (body, Attachment(kind: .file, name: String(name), thumbnail: nil))
        }
        return (text, nil)
    }
}
