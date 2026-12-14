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

    @Test func thinkHarderAddsTheFlagOnlyWhenOn() throws {
        let on = try body(CoachChatRequest(threadId: nil, clientMessageId: UUID(), message: "hi", locale: "en", timeZone: "UTC", thinking: true))
        #expect(on["thinking"] as? Bool == true)
        let off = try body(CoachChatRequest(threadId: nil, clientMessageId: UUID(), message: "hi", locale: "en", timeZone: "UTC", thinking: false))
        #expect(off["thinking"] == nil)
    }

    @Test func aPhotoIsSentAsBase64Jpeg() throws {
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0x01])
        let json = try body(CoachChatRequest(
            threadId: nil, clientMessageId: UUID(), message: "form?", locale: "en", timeZone: "UTC",
            attachments: [.image(jpeg: jpeg, thumbnail: nil), .image(jpeg: jpeg, thumbnail: nil)]
        ))
        let images = try #require(json["images"] as? [[String: String]])
        #expect(images.count == 2 && images[0] == ["base64": jpeg.base64EncodedString(), "media_type": "image/jpeg"])
        #expect(json["document"] == nil)
    }

    @Test func aFileIsCutToTheServerLimitAndSentWithItsName() throws {
        let attachment = try #require(CoachAttachment.readDocument(name: "  plan.csv ", text: String(repeating: "a", count: 20_000)))
        guard case .document(let name, let text) = attachment else { Issue.record("not a document"); return }
        #expect(name == "plan.csv" && text.count == CoachAttachment.maxDocumentLength)
        #expect(CoachAttachment.readDocument(name: "empty.txt", text: "  \n ") == nil)
        let json = try body(CoachChatRequest(threadId: nil, clientMessageId: UUID(), message: "m", locale: "en", timeZone: "UTC", attachments: [attachment]))
        #expect((json["document"] as? [String: String])?["name"] == "plan.csv")
    }

    @Test func theServerMarkerBecomesAChip() {
        #expect(CoachMessage.splittingMarker("Check my squat\n[photo]").text == "Check my squat")
        #expect(CoachMessage.splittingMarker("Check my squat\n[photo]").attachments.map(\.kind) == [.photo])
        #expect(CoachMessage.splittingMarker("Compare\n[photos: 3]").attachments.count == 3)
        let file = CoachMessage.splittingMarker("Review\n[file: plan.csv]")
        #expect(file.text == "Review" && file.attachments == [.init(kind: .file, name: "plan.csv", thumbnail: nil)])
        #expect(CoachMessage.splittingMarker("just text\n[not a marker]").attachments.isEmpty)
        #expect(CoachMessage.splittingMarker("x\n[photos: 999]").attachments.isEmpty)
        #expect(CoachMessage.splittingMarker("[photo]").attachments.isEmpty, "a lone marker without text is left alone")
    }

    @Test func theSessionShowsTheChipAndARetryResendsTheAttachment() async {
        let service = ScriptedService([.init(events: [.textDelta("x")], failure: .timeout), .init(events: [.done(threadId: UUID())])])
        let session = CoachSession(service: service)
        session.send("Look", attachments: [.image(jpeg: Data([1, 2, 3]), thumbnail: Data([9]))])
        #expect(session.messages.first?.attachments == [.init(kind: .photo, name: nil, thumbnail: Data([9]))])
        await session.settle()
        session.retry()
        await session.settle()
        #expect(service.requests.count == 2 && service.requests[1].attachments == [.image(jpeg: Data([1, 2, 3]), thumbnail: Data([9]))])
    }

    @Test func cachedMessagesKeepTheirChip() throws {
        let message = CoachMessage(role: .user, text: "hi", attachments: [.init(kind: .file, name: "a.pdf", thumbnail: nil)])
        #expect(try JSONDecoder().decode(CoachMessage.self, from: JSONEncoder().encode(message)) == message)
    }

    @Test func freeAccountsGetTwoPhotosProFour() {
        #expect(CoachAttachment.maxPhotos(for: nil) == 2 && CoachAttachment.maxPhotos(for: .free) == 2)
        #expect(CoachAttachment.maxPhotos(for: .pro) == 4)
    }

    @Test func sentPhotosAreKeptPerMessageAndGoWithTheirConversation() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FileCoachPhotoStore(directory: directory)
        let repository = CoachRepository(remote: FakeRemote(), cache: InMemoryCoachCache(), photos: store)
        let thread = UUID(), message = UUID()
        await repository.remember(threadId: thread, messages: [CoachMessage(id: message, role: .user, text: "look")], title: nil)
        await repository.savePhotos([Data([1]), Data([2])], messageId: message)
        #expect(await repository.photos(messageId: message) == [Data([1]), Data([2])])
        try await repository.delete(threadId: thread)
        #expect(await repository.photos(messageId: message).isEmpty, "deleting the conversation deletes its photos")
        await repository.savePhotos([Data([3])], messageId: message)
        await repository.clear()
        #expect(await repository.photos(messageId: message).isEmpty, "sign-out leaves nothing behind")
    }
}
