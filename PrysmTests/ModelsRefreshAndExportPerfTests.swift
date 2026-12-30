//
//  ModelsRefreshAndExportPerfTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

@MainActor
struct ModelsRefreshAndExportPerfTests {
    @Test("ModelUnavailabilityReason exposes retry eligibility and distinct status symbols")
    func testUnavailabilityRetryAndSymbols() {
        #expect(ModelUnavailabilityReason.modelNotReady.showsRetryCheck == true)
        #expect(ModelUnavailabilityReason.unknown.showsRetryCheck == true)
        #expect(ModelUnavailabilityReason.deviceNotEligible.showsRetryCheck == false)
        #expect(ModelUnavailabilityReason.appleIntelligenceNotEnabled.showsRetryCheck == false)

        let reasons: [ModelUnavailabilityReason] = [
            .deviceNotEligible,
            .appleIntelligenceNotEnabled,
            .modelNotReady,
            .unknown
        ]
        let symbols = reasons.map(\.statusSymbol)
        #expect(symbols.allSatisfy { !$0.isEmpty })
        #expect(Set(symbols).count == reasons.count)
    }

    @Test("Single-pass ConversationExport markdown, plainText, and ASCII fast-path fileName preserve exact formatting")
    func testSinglePassExportAndFileName() {
        let created = Date(timeIntervalSince1970: 1_700_000_000)
        let formattedDate = created.formatted(date: .long, time: .shortened)
        var chat = StoredChat(
            id: UUID(),
            created: created,
            messages: [
                StoredMessage(id: "1", role: .user, text: "Show Swift code"),
                StoredMessage(id: "2", role: .assistant, text: "```swift\nlet a = 1")
            ]
        )
        chat.title = "  ..Swift/Notes: 2026?  "
        let export = ConversationExport(chat: chat)

        #expect(export.fileName == "Swift-Notes- 2026.md")
        #expect(
            export.markdown == """
            #   ..Swift/Notes: 2026?  

            \(formattedDate)

            **You**

            Show Swift code

            **Prysm**

            ```swift
            let a = 1
            ```

            """
        )
        #expect(
            export.plainText == """
              ..Swift/Notes: 2026?  
            \(formattedDate)

            You:
            Show Swift code

            Prysm:
            ```swift
            let a = 1

            """
        )

        var longChat = StoredChat(id: UUID(), created: created, messages: [])
        longChat.title = String(repeating: "a", count: 300)
        let longExport = ConversationExport(chat: longChat)
        #expect(longExport.fileName.utf8.count == 243) // 240 ASCII bytes + ".md"
        #expect(longExport.fileName.hasSuffix(".md"))

        var fallbackChat = StoredChat(id: UUID(), created: created, messages: [])
        fallbackChat.title = "...///..."
        #expect(ConversationExport(chat: fallbackChat).fileName == "Chat.md")
    }
}
