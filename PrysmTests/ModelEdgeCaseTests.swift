//
//  ModelEdgeCaseTests.swift
//  PrysmTests
//

import Foundation
import Testing
@testable import Prysm

@MainActor
struct ModelEdgeCaseTests {
    // MARK: - MarkdownRenderer & CodeFence

    @Test("Tilde code fences parse identically to backtick fences and can wrap backticks")
    func testTildeFences() {
        let md = """
        Intro
        ~~~swift
        # not a heading
        - not a list
        ~~~
        ~~~~md
        ```sh
        echo hi
        ```
        ~~~
        still inside 4-tilde fence
        ~~~~
        After
        """

        #expect(MarkdownRenderer.parseBlocks(from: md) == [
            .text("Intro"),
            .codeBlock(language: "swift", code: "# not a heading\n- not a list"),
            .codeBlock(language: "md", code: "```sh\necho hi\n```\n~~~\nstill inside 4-tilde fence"),
            .text("After")
        ])
    }

    @Test("MarkdownRenderer handles CRLF line endings, unclosed tilde fences, and blank input")
    func testCRLFAndEmptyInput() {
        #expect(MarkdownRenderer.parseBlocks(from: "").isEmpty)
        #expect(MarkdownRenderer.parseBlocks(from: "   \r\n\t\r\n").isEmpty)

        let crlf = "# Title\r\n- Item\r\n~~~py\r\nprint(1)"
        #expect(MarkdownRenderer.parseBlocks(from: crlf) == [
            .heading(level: 1, text: "Title"),
            .listItem(level: 0, marker: "•", text: "Item"),
            .codeBlock(language: "py", code: "print(1)")
        ])
    }

    // MARK: - ConversationExport

    @Test("ConversationExport closes unclosed tilde and CRLF code fences")
    func testExportClosesTildeAndCRLFFences() {
        let chat = StoredChat(
            id: UUID(),
            created: Date(timeIntervalSince1970: 1_700_000_000),
            messages: [
                StoredMessage(id: "0", role: .assistant, text: "~~~~md\r\n```\r\nlet x = 1"),
                StoredMessage(id: "1", role: .user, text: "Next")
            ]
        )
        let export = ConversationExport(chat: chat)
        #expect(export.markdown.contains("~~~~md\r\n```\r\nlet x = 1\n~~~~\n\n**You**\n\nNext"))
    }

    @Test("ConversationExport caps long multi-byte titles within APFS filename byte limits")
    func testExportFileNameByteBudget() {
        var longChat = StoredChat(
            id: UUID(),
            created: Date(timeIntervalSince1970: 1_700_000_000),
            messages: [StoredMessage(id: "0", role: .user, text: "Hi")]
        )
        longChat.title = String(repeating: "é", count: 200)
        let export = ConversationExport(chat: longChat)
        #expect(export.fileName.hasSuffix(".md"))
        #expect(export.fileName != "Chat.md")
        #expect(export.fileName.decomposedStringWithCanonicalMapping.utf8.count <= 255)

        var controlChat = longChat
        controlChat.title = "\u{0007}\n\r/::"
        #expect(ConversationExport(chat: controlChat).fileName == "Chat.md")
    }

    // MARK: - ScrollFollowing

    @Test("ScrollFollowing respects the 60pt end threshold, gesture priority, and resume")
    func testScrollFollowingEdgeCases() {
        var following = ScrollFollowing()
        let atBoundary = ScrollFollowing.Position(visibleEnd: 941, contentHeight: 1000, containerHeight: 600)
        let pastBoundary = ScrollFollowing.Position(visibleEnd: 940, contentHeight: 1000, containerHeight: 600)
        #expect(atBoundary.isAtEnd)
        #expect(!pastBoundary.isAtEnd)

        following.isBeingScrolled = true
        #expect(!following.shouldScroll)
        following.update(from: atBoundary, to: pastBoundary)
        #expect(!following.isFollowing)

        // Scrolling slightly downward without reaching the end keeps following disengaged.
        let slightlyLower = ScrollFollowing.Position(visibleEnd: 940, contentHeight: 1100, containerHeight: 600)
        following.isBeingScrolled = false
        following.update(from: pastBoundary, to: slightlyLower)
        #expect(!following.isFollowing)
        #expect(!following.shouldScroll)

        // Explicit resume re-engages following immediately.
        following.resume()
        #expect(following.isFollowing)
        #expect(following.shouldScroll)
    }

    // MARK: - ChatDaySection & StoredChat.title

    @Test("ChatDaySection groups chats by calendar day preserving newest-first order")
    func testChatDaySectionGrouping() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))

        let dayTwoLate = Date(timeIntervalSince1970: 1_700_172_000)
        let dayTwoEarly = Date(timeIntervalSince1970: 1_700_136_000)
        let dayOne = Date(timeIntervalSince1970: 1_700_050_000)

        let c1 = StoredChat(id: UUID(), created: dayTwoLate, messages: [StoredMessage(id: "1", role: .user, text: "Newest")])
        let c2 = StoredChat(id: UUID(), created: dayTwoEarly, messages: [StoredMessage(id: "2", role: .user, text: "Earlier same day")])
        let c3 = StoredChat(id: UUID(), created: dayOne, messages: [StoredMessage(id: "3", role: .user, text: "Prior day")])

        let sections = ChatDaySection.sections(for: [c1, c2, c3], calendar: calendar)
        #expect(sections.count == 2)
        #expect(sections[0].chats.map(\.id) == [c1.id, c2.id])
        #expect(sections[1].chats.map(\.id) == [c3.id])
        #expect(!sections[0].title.isEmpty)
    }

    @Test("StoredChat.title collapses whitespace, falls back to Untitled Chat, and truncates long prompts")
    func testStoredChatTitleEdgeCases() {
        #expect(StoredChat.title(for: []) == "Untitled Chat")
        #expect(StoredChat.title(for: [StoredMessage(id: "1", role: .user, text: " \n\t ")]) == "Untitled Chat")
        #expect(
            StoredChat.title(for: [
                StoredMessage(id: "1", role: .assistant, text: "Greeting"),
                StoredMessage(id: "2", role: .user, text: "  Multi\n\tline   question  ")
            ]) == "Multi line question"
        )

        let longPrompt = String(repeating: "a", count: 100)
        let title = StoredChat.title(for: [StoredMessage(id: "1", role: .user, text: longPrompt)])
        #expect(title.hasSuffix("…"))
        #expect(title.count == 81)
    }

    // MARK: - InstructionsDraft

    @Test("InstructionsDraft trims whitespace on save and round-trips through isolated UserDefaults")
    func testInstructionsDraftPersistence() throws {
        let suiteName = "com.andrewbierman.prysm.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(InstructionsDraft.load(from: defaults) == InstructionsDraft(useCustomInstructions: false, instructions: ""))

        let draft = InstructionsDraft(useCustomInstructions: true, instructions: "  Be concise.\n ")
        draft.save(to: defaults)
        #expect(
            InstructionsDraft.load(from: defaults)
                == InstructionsDraft(useCustomInstructions: true, instructions: "Be concise.")
        )
    }

    // MARK: - ModelUnavailabilityReason & TabSelection

    @Test("ModelUnavailabilityReason exposes consistent settings eligibility and fallback copy")
    func testModelUnavailabilityReason() {
        #expect(ModelUnavailabilityReason.from(nil) == nil)
        #expect(ModelUnavailabilityReason.descriptionText(for: nil) == ModelUnavailabilityReason.unavailableDescriptionText)

        let cases: [ModelUnavailabilityReason] = [
            .deviceNotEligible,
            .appleIntelligenceNotEnabled,
            .modelNotReady,
            .unknown
        ]
        for reason in cases {
            #expect(!reason.descriptionText.isEmpty)
            #expect(ModelUnavailabilityReason.descriptionText(for: reason) == reason.descriptionText)
            #expect(reason.showsOpenSettings == (reason == .appleIntelligenceNotEnabled))
        }
    }

    @Test("TabSelection cases have unique raw values and non-empty metadata")
    func testTabSelectionMetadata() {
        let tabs = TabSelection.allCases
        #expect(Set(tabs.map(\.rawValue)).count == tabs.count)
        for tab in tabs {
            #expect(!tab.displayName.isEmpty)
            #expect(!tab.systemImage.isEmpty)
            #expect(!tab.description.isEmpty)
        }
    }
}
