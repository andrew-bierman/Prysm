//
//  ChatDaySection.swift
//  Prysm
//

import Foundation

/// The chats last changed on one day.
struct ChatDaySection: Equatable, Identifiable {
    /// The start of the day.
    let day: Date
    let chats: [StoredChat]

    var id: Date { day }

    /// Keeps the order of `chats`, which are newest first.
    static func sections(for chats: [StoredChat], calendar: Calendar = .current) -> [ChatDaySection] {
        var days: [Date] = []
        var chatsByDay: [Date: [StoredChat]] = [:]
        for chat in chats {
            let day = calendar.startOfDay(for: chat.updated)
            if chatsByDay[day] == nil { days.append(day) }
            chatsByDay[day, default: []].append(chat)
        }
        return days.map { ChatDaySection(day: $0, chats: chatsByDay[$0] ?? []) }
    }

    private static var cachedFormatter: (locale: Locale, timeZone: TimeZone, formatter: DateFormatter)?

    /// "Today" and "Yesterday" where they apply, and otherwise a date.
    var title: String {
        let locale = Locale.current
        let timeZone = Calendar.current.timeZone
        if let cached = Self.cachedFormatter,
           cached.locale == locale,
           cached.timeZone == timeZone {
            return cached.formatter.string(from: day)
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        formatter.doesRelativeDateFormatting = true
        Self.cachedFormatter = (locale, timeZone, formatter)
        return formatter.string(from: day)
    }
}
