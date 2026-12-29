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

    private func makeUTCCalendar() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        return calendar
    }

    private func makeDate(
        calendar: Calendar,
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0
    ) throws -> Date {
        try #require(
            calendar.date(
                from: DateComponents(
                    timeZone: calendar.timeZone,
                    year: year,
                    month: month,
                    day: day,
                    hour: hour,
                    minute: minute,
                    second: second
                )
            )
        )
    }

    @Test("ChatDaySection groups chats by calendar day preserving newest-first order")
    func testChatDaySectionGrouping() throws {
        let calendar = try makeUTCCalendar()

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

    @Test("ChatDaySection handles empty input and a single chat")
    func testChatDaySectionEmptyAndSingleChat() throws {
        let calendar = try makeUTCCalendar()

        #expect(ChatDaySection.sections(for: [], calendar: calendar).isEmpty)

        let timestamp = try makeDate(calendar: calendar, year: 2025, month: 3, day: 10, hour: 14, minute: 30)
        let expectedDay = try makeDate(calendar: calendar, year: 2025, month: 3, day: 10)
        let chat = StoredChat(
            id: UUID(),
            created: timestamp,
            messages: [StoredMessage(id: "1", role: .user, text: "Solo chat")]
        )

        let sections = ChatDaySection.sections(for: [chat], calendar: calendar)
        #expect(sections.count == 1)
        #expect(sections[0].day == expectedDay)
        #expect(sections[0].id == expectedDay)
        #expect(sections[0].chats == [chat])
        #expect(sections[0] == ChatDaySection(day: expectedDay, chats: [chat]))
        #expect(sections[0] != ChatDaySection(day: expectedDay, chats: []))
    }

    @Test("ChatDaySection preserves newest-first ordering across multiple days and midnight boundaries")
    func testChatDaySectionMultiDayNewestFirstOrdering() throws {
        let calendar = try makeUTCCalendar()

        let day4Start = try makeDate(calendar: calendar, year: 2025, month: 3, day: 10)
        let day3Start = try makeDate(calendar: calendar, year: 2025, month: 3, day: 9)
        let day2Start = try makeDate(calendar: calendar, year: 2025, month: 3, day: 7)
        let day1Start = try makeDate(calendar: calendar, year: 2025, month: 2, day: 28)

        let d4Late = StoredChat(
            id: UUID(),
            created: try makeDate(calendar: calendar, year: 2025, month: 3, day: 10, hour: 23, minute: 59, second: 59),
            messages: [StoredMessage(id: "1", role: .user, text: "Day 4 late")]
        )
        let d4Midnight = StoredChat(
            id: UUID(),
            created: day4Start,
            messages: [StoredMessage(id: "2", role: .user, text: "Day 4 midnight")]
        )
        let d3BeforeMidnight = StoredChat(
            id: UUID(),
            created: try makeDate(calendar: calendar, year: 2025, month: 3, day: 9, hour: 23, minute: 59, second: 59),
            messages: [StoredMessage(id: "3", role: .user, text: "Day 3 end")]
        )
        let d2Late = StoredChat(
            id: UUID(),
            created: try makeDate(calendar: calendar, year: 2025, month: 3, day: 7, hour: 21, minute: 0),
            messages: [StoredMessage(id: "4", role: .user, text: "Day 2 late")]
        )
        let d2Mid = StoredChat(
            id: UUID(),
            created: try makeDate(calendar: calendar, year: 2025, month: 3, day: 7, hour: 15, minute: 0),
            messages: [StoredMessage(id: "5", role: .user, text: "Day 2 mid")]
        )
        let d2Early = StoredChat(
            id: UUID(),
            created: try makeDate(calendar: calendar, year: 2025, month: 3, day: 7, hour: 8, minute: 0),
            messages: [StoredMessage(id: "6", role: .user, text: "Day 2 early")]
        )
        let d1PriorMonth = StoredChat(
            id: UUID(),
            created: try makeDate(calendar: calendar, year: 2025, month: 2, day: 28, hour: 12, minute: 0),
            messages: [StoredMessage(id: "7", role: .user, text: "Prior month")]
        )

        let scrambled = [d2Mid, d1PriorMonth, d4Midnight, d3BeforeMidnight, d2Late, d4Late, d2Early]
        let newestFirst = scrambled.sorted { $0.updated > $1.updated }

        let sections = ChatDaySection.sections(for: newestFirst, calendar: calendar)
        let sectionDays = sections.map(\.day)

        #expect(sections.count == 4)
        #expect(sectionDays == [day4Start, day3Start, day2Start, day1Start])
        #expect(sections.map(\.id) == sectionDays)
        for index in 1..<sectionDays.count {
            #expect(sectionDays[index - 1] > sectionDays[index])
        }
        #expect(sections[0].chats.map(\.id) == [d4Late.id, d4Midnight.id])
        #expect(sections[1].chats.map(\.id) == [d3BeforeMidnight.id])
        #expect(sections[2].chats.map(\.id) == [d2Late.id, d2Mid.id, d2Early.id])
        #expect(sections[3].chats.map(\.id) == [d1PriorMonth.id])
    }

    @Test("ChatDaySection buckets by updated date, deduplicates interleaved days, and respects calendar time zone")
    func testChatDaySectionUpdatedDateInterleavedAndTimeZone() throws {
        let utc = try makeUTCCalendar()

        let day1Created = try makeDate(calendar: utc, year: 2025, month: 3, day: 1, hour: 10, minute: 0)
        let day2Date = try makeDate(calendar: utc, year: 2025, month: 3, day: 2, hour: 12, minute: 0)
        let day3Early = try makeDate(calendar: utc, year: 2025, month: 3, day: 3, hour: 9, minute: 0)
        let day3Late = try makeDate(calendar: utc, year: 2025, month: 3, day: 3, hour: 18, minute: 0)

        var revivedChat = StoredChat(
            id: UUID(),
            created: day1Created,
            messages: [StoredMessage(id: "1", role: .user, text: "Revived older chat")]
        )
        revivedChat.updated = day3Late

        let middleChat = StoredChat(
            id: UUID(),
            created: day2Date,
            messages: [StoredMessage(id: "2", role: .user, text: "Day 2 chat")]
        )
        let day3Chat = StoredChat(
            id: UUID(),
            created: day3Early,
            messages: [StoredMessage(id: "3", role: .user, text: "Day 3 morning")]
        )

        // Even when chats from the same day are interleaved, only one section is emitted per day.
        let interleavedSections = ChatDaySection.sections(
            for: [revivedChat, middleChat, day3Chat],
            calendar: utc
        )
        #expect(interleavedSections.count == 2)
        #expect(interleavedSections[0].day == utc.startOfDay(for: day3Late))
        #expect(interleavedSections[0].chats.map(\.id) == [revivedChat.id, day3Chat.id])
        #expect(interleavedSections[1].day == utc.startOfDay(for: day2Date))
        #expect(interleavedSections[1].chats.map(\.id) == [middleChat.id])

        // Two UTC timestamps across UTC midnight fall on the same local day in UTC-5.
        let afterUTCMidnight = try makeDate(calendar: utc, year: 2025, month: 3, day: 15, hour: 1, minute: 0)
        let beforeUTCMidnight = try makeDate(calendar: utc, year: 2025, month: 3, day: 14, hour: 22, minute: 0)
        let lateUTCChat = StoredChat(id: UUID(), created: afterUTCMidnight, messages: [])
        let earlierUTCChat = StoredChat(id: UUID(), created: beforeUTCMidnight, messages: [])

        #expect(ChatDaySection.sections(for: [lateUTCChat, earlierUTCChat], calendar: utc).count == 2)

        var utcMinusFive = Calendar(identifier: .gregorian)
        utcMinusFive.timeZone = try #require(TimeZone(secondsFromGMT: -5 * 3600))
        let localSections = ChatDaySection.sections(for: [lateUTCChat, earlierUTCChat], calendar: utcMinusFive)
        #expect(localSections.count == 1)
        #expect(localSections[0].chats.map(\.id) == [lateUTCChat.id, earlierUTCChat.id])
    }

    @Test("ChatDaySection.title formats Today, Yesterday, and older dates with relative formatting")
    func testChatDaySectionTitleRelativeFormatting() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.startOfDay(for: try #require(calendar.date(byAdding: .day, value: -1, to: today)))
        let olderDay = calendar.startOfDay(for: try #require(calendar.date(byAdding: .day, value: -10, to: today)))

        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let fixedMidday = try makeDate(calendar: gregorian, year: 2023, month: 11, day: 14, hour: 12)
        let fixedDay = calendar.startOfDay(for: fixedMidday)

        let todayChat = StoredChat(id: UUID(), created: today, messages: [])
        let yesterdayChat = StoredChat(id: UUID(), created: yesterday, messages: [])
        let olderChat = StoredChat(id: UUID(), created: olderDay, messages: [])

        let sections = ChatDaySection.sections(
            for: [todayChat, yesterdayChat, olderChat],
            calendar: calendar
        )
        #expect(sections.count == 3)
        #expect(sections.map(\.day) == [today, yesterday, olderDay])

        let relativeFormatter = DateFormatter()
        relativeFormatter.locale = Locale.current
        relativeFormatter.timeZone = calendar.timeZone
        relativeFormatter.dateStyle = .long
        relativeFormatter.timeStyle = .none
        relativeFormatter.doesRelativeDateFormatting = true

        let absoluteFormatter = DateFormatter()
        absoluteFormatter.locale = Locale.current
        absoluteFormatter.timeZone = calendar.timeZone
        absoluteFormatter.dateStyle = .long
        absoluteFormatter.timeStyle = .none
        absoluteFormatter.doesRelativeDateFormatting = false

        let todayTitle = sections[0].title
        let yesterdayTitle = sections[1].title
        let olderTitle = sections[2].title
        let fixedTitle = ChatDaySection(day: fixedDay, chats: []).title

        #expect(!todayTitle.isEmpty)
        #expect(!yesterdayTitle.isEmpty)
        #expect(!olderTitle.isEmpty)
        #expect(todayTitle == relativeFormatter.string(from: today))
        #expect(yesterdayTitle == relativeFormatter.string(from: yesterday))
        #expect(olderTitle == relativeFormatter.string(from: olderDay))
        #expect(olderTitle == absoluteFormatter.string(from: olderDay))
        #expect(fixedTitle == absoluteFormatter.string(from: fixedDay))
        #expect(todayTitle != yesterdayTitle)
        #expect(todayTitle != olderTitle)
        #expect(yesterdayTitle != olderTitle)

        // Repeated lookups reuse the cached formatter consistently across dates.
        #expect(ChatDaySection(day: today, chats: []).title == todayTitle)
        #expect(ChatDaySection(day: yesterday, chats: []).title == yesterdayTitle)

        let isStandardEnglishLocale =
            Locale.current.language.languageCode?.identifier == "en"
            && !Locale.current.identifier.localizedCaseInsensitiveContains("POSIX")
        if isStandardEnglishLocale {
            #expect(todayTitle == "Today")
            #expect(yesterdayTitle == "Yesterday")
            #expect(todayTitle != absoluteFormatter.string(from: today))
            #expect(yesterdayTitle != absoluteFormatter.string(from: yesterday))
            #expect(olderTitle != "Today")
            #expect(olderTitle != "Yesterday")
            if calendar.identifier == .gregorian {
                #expect(fixedTitle.contains("2023"))
                #expect(fixedTitle.contains("November"))
            }
        }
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

    // MARK: - CacheStorageCalculator

    @Test("CacheStorageCalculator sums nested regular files, skips hidden files, and clamps negative counts")
    func testCacheStorageCalculatorEdgeCases() throws {
        let fileManager = FileManager.default
        let tempRoot = fileManager.temporaryDirectory
            .appendingPathComponent("PrysmModelEdgeCaseCache-\(UUID().uuidString)", isDirectory: true)
        let nestedDirectory = tempRoot.appendingPathComponent("nested/sub", isDirectory: true)
        try fileManager.createDirectory(at: nestedDirectory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: tempRoot) }

        try Data(repeating: 0x11, count: 1_024).write(to: tempRoot.appendingPathComponent("top.bin"))
        try Data(repeating: 0x22, count: 512).write(to: nestedDirectory.appendingPathComponent("child.bin"))
        try Data(repeating: 0x33, count: 256).write(to: tempRoot.appendingPathComponent(".hidden"))

        let emptyCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        let measured = CacheStorageCalculator.currentCacheByteCount(
            urlCache: emptyCache,
            temporaryDirectory: tempRoot,
            fileManager: fileManager
        )
        #expect(measured == 1_536)

        let missingDirectory = tempRoot.appendingPathComponent("missing", isDirectory: true)
        #expect(
            CacheStorageCalculator.currentCacheByteCount(
                urlCache: emptyCache,
                temporaryDirectory: missingDirectory,
                fileManager: fileManager
            ) == 0
        )
        CacheStorageCalculator.clearTemporaryDirectory(missingDirectory, fileManager: fileManager)

        CacheStorageCalculator.clearTemporaryDirectory(tempRoot, fileManager: fileManager)
        #expect(
            CacheStorageCalculator.currentCacheByteCount(
                urlCache: emptyCache,
                temporaryDirectory: tempRoot,
                fileManager: fileManager
            ) == 0
        )

        #expect(CacheStorageCalculator.formattedByteCount(-1) == CacheStorageCalculator.formattedByteCount(0))
        #expect(CacheStorageCalculator.formattedByteCount(Int64.min) == CacheStorageCalculator.formattedByteCount(0))
        #expect(
            CacheStorageCalculator.formattedByteCount(0)
                == ByteCountFormatter.string(fromByteCount: 0, countStyle: .file)
        )
        #expect(
            CacheStorageCalculator.formattedByteCount(1_536)
                == ByteCountFormatter.string(fromByteCount: 1_536, countStyle: .file)
        )
        #expect(
            CacheStorageCalculator.formattedByteCount(1_048_576)
                == ByteCountFormatter.string(fromByteCount: 1_048_576, countStyle: .file)
        )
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
