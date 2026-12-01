import CoachKit
import PDFKit
import UIKit
import UniformTypeIdentifiers

/// Turns what the user picked in the composer into something the coach can read: photos are downsized like meal
/// photos; files are read to text on the device (PDF pages, CSV, JSON, plain text). Nothing else leaves the phone.
enum CoachAttachmentReader {
    /// What the file picker offers.
    static let fileTypes: [UTType] = [.pdf, .plainText, .commaSeparatedText, .json, .text]

    enum Failure: Error, Equatable {
        /// The file had no text to read (a scanned PDF, an empty file).
        case unreadable
    }

    /// Off the main thread: downsizing a camera original takes a moment.
    static func image(_ image: UIImage) async -> CoachAttachment? {
        let prepared = await Task.detached(priority: .userInitiated) { FoodImage.prepare(image) }.value
        guard let prepared else { return nil }
        return .image(jpeg: prepared.jpeg, thumbnail: prepared.thumbnail)
    }

    /// Reads a picked file (a security-scoped URL from the file importer).
    static func document(at url: URL) async throws -> CoachAttachment {
        let text = try await Task.detached(priority: .userInitiated) { try readText(url) }.value
        guard let attachment = CoachAttachment.readDocument(name: url.lastPathComponent, text: text) else { throw Failure.unreadable }
        return attachment
    }

    nonisolated static func readText(_ url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true {
            guard let document = PDFDocument(url: url) else { throw Failure.unreadable }
            var pages: [String] = []
            var length = 0
            // Stop once the coach's limit is reached; a long PDF need not be read to the end.
            for index in 0..<document.pageCount where length < CoachAttachment.maxDocumentLength {
                guard let text = document.page(at: index)?.string else { continue }
                pages.append(text)
                length += text.count
            }
            return pages.joined(separator: "\n\n")
        }
        let data = try Data(contentsOf: url)
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }
}
