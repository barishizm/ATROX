@testable import CoachKit
import Foundation
import Testing

@MainActor
@Suite struct CoachAttachmentTests {
    private func body(_ request: CoachChatRequest) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: request.jsonBody) as? [String: Any])
    }

    @Test func aPlainRequestKeepsTheOldBodyShape() throws {
        let json = try body(CoachChatRequest(threadId: nil, clientMessageId: UUID(), message: "hi", locale: "en", timeZone: "UTC"))
        #expect(Set(json.keys) == ["client_message_id", "message", "locale", "time_zone"], "older servers reject unknown keys")
    }

    @Test func aPhotoIsSentAsBase64Jpeg() throws {
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0x01])
        let json = try body(CoachChatRequest(
            threadId: nil, clientMessageId: UUID(), message: "form?", locale: "en", timeZone: "UTC", attachment: .image(jpeg: jpeg, thumbnail: nil)
        ))
        let image = try #require(json["image"] as? [String: String])
        #expect(image == ["base64": jpeg.base64EncodedString(), "media_type": "image/jpeg"])
        #expect(json["document"] == nil)
    }

    @Test func aFileIsCutToTheServerLimitAndSentWithItsName() throws {
        let attachment = try #require(CoachAttachment.readDocument(name: "  plan.csv ", text: String(repeating: "a", count: 20_000)))
        guard case .document(let name, let text) = attachment else { Issue.record("not a document"); return }
        #expect(name == "plan.csv" && text.count == CoachAttachment.maxDocumentLength)
        #expect(CoachAttachment.readDocument(name: "empty.txt", text: "  \n ") == nil)
        let json = try body(CoachChatRequest(threadId: nil, clientMessageId: UUID(), message: "m", locale: "en", timeZone: "UTC", attachment: attachment))
        #expect((json["document"] as? [String: String])?["name"] == "plan.csv")
    }

    @Test func theServerMarkerBecomesAChip() {
        #expect(CoachMessage.splittingMarker("Check my squat\n[photo]").text == "Check my squat")
        #expect(CoachMessage.splittingMarker("Check my squat\n[photo]").attachment?.kind == .photo)
        let file = CoachMessage.splittingMarker("Review\n[file: plan.csv]")
        #expect(file.text == "Review" && file.attachment == .init(kind: .file, name: "plan.csv", thumbnail: nil))
        #expect(CoachMessage.splittingMarker("just text\n[not a marker]").attachment == nil)
        #expect(CoachMessage.splittingMarker("[photo]").attachment == nil, "a lone marker without text is left alone")
    }

    @Test func theSessionShowsTheChipAndARetryResendsTheAttachment() async {
        let service = ScriptedService([.init(events: [.textDelta("x")], failure: .timeout), .init(events: [.done(threadId: UUID())])])
        let session = CoachSession(service: service)
        session.send("Look", attachment: .image(jpeg: Data([1, 2, 3]), thumbnail: Data([9])))
        #expect(session.messages.first?.attachment == .init(kind: .photo, name: nil, thumbnail: Data([9])))
        await session.settle()
        session.retry()
        await session.settle()
        #expect(service.requests.count == 2 && service.requests[1].attachment == .image(jpeg: Data([1, 2, 3]), thumbnail: Data([9])))
    }

    @Test func cachedMessagesKeepTheirChip() throws {
        let message = CoachMessage(role: .user, text: "hi", attachment: .init(kind: .file, name: "a.pdf", thumbnail: nil))
        #expect(try JSONDecoder().decode(CoachMessage.self, from: JSONEncoder().encode(message)) == message)
    }
}
