import Foundation

/// What the user attaches to one message: a photo (sent to the model and seen once), or a file whose text the app read.
public enum CoachAttachment: Sendable, Equatable {
    /// `jpeg` is the upload (already downsized); `thumbnail` is the preview kept on this device for the history.
    case image(jpeg: Data, thumbnail: Data?)
    /// `text` is what the app read from the file, already cut to `CoachAttachment.maxDocumentLength`.
    case document(name: String, text: String)

    /// The server's caps (`supabase/functions/_shared/schema.ts`).
    public static let maxDocumentLength = 12_000
    public static let maxImageBytes = 1_500_000
    public static let maxNameLength = 120
    /// Photos per message (the server checks the same): free accounts 2, Pro 4.
    public static func maxPhotos(for tier: CoachQuota.Tier?) -> Int { tier == .pro ? 4 : 2 }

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

    public var isPhoto: Bool {
        if case .image = self { return true }
        return false
    }

    /// `images` (every photo) and `document` (the first file) of the request body.
    static func json(_ attachments: [CoachAttachment]) -> [String: Any] {
        var body: [String: Any] = [:]
        let images: [[String: String]] = attachments.compactMap {
            guard case .image(let jpeg, _) = $0 else { return nil }
            return ["base64": jpeg.base64EncodedString(), "media_type": "image/jpeg"]
        }
        if !images.isEmpty { body["images"] = images }
        for case .document(let name, let text) in attachments {
            body["document"] = ["name": name, "text": text]
            break
        }
        return body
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
    /// Splits it off so the bubble shows the text and the photos or file, not the raw marker. (`[photos: 3]` for more.)
    static func splittingMarker(_ text: String) -> (text: String, attachments: [Attachment]) {
        guard let newline = text.lastIndex(of: "\n") else { return (text, []) }
        let line = text[text.index(after: newline)...]
        let body = String(text[..<newline])
        let photo = Attachment(kind: .photo, name: nil, thumbnail: nil)
        if line == "[photo]" { return (body, [photo]) }
        if line.hasPrefix("[photos: "), line.hasSuffix("]"), let count = Int(line.dropFirst("[photos: ".count).dropLast()),
           (1...8).contains(count) {
            return (body, Array(repeating: photo, count: count))
        }
        if line.hasPrefix("[file: "), line.hasSuffix("]") {
            let name = line.dropFirst("[file: ".count).dropLast()
            return (body, [Attachment(kind: .file, name: String(name), thumbnail: nil)])
        }
        return (text, [])
    }
}
