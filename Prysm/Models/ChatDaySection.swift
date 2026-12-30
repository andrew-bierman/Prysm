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
        guard !chats.isEmpty else { return [] }
        var groups: [(day: Date, chats: [StoredChat])] = []
        var indexByDay: [Date: Int] = [:]
        var isMonotonicDescending = true
        var lastDay: Date?
        var lastNextDay: Date?
        var lastIndex = -1

        for chat in chats {
            let day: Date
            if let cachedDay = lastDay,
               let cachedNextDay = lastNextDay,
               chat.updated >= cachedDay,
               chat.updated < cachedNextDay {
                day = cachedDay
            } else {
                day = calendar.startOfDay(for: chat.updated)
            }
            if day == lastDay {
                groups[lastIndex].chats.append(chat)
                continue
            }
            let nextDay = calendar.date(byAdding: .day, value: 1, to: day)
            if isMonotonicDescending {
                if let previous = lastDay, day > previous {
                    isMonotonicDescending = false
                    indexByDay.reserveCapacity(groups.count + 1)
                    for (index, group) in groups.enumerated() {
                        indexByDay[group.day] = index
                    }
                } else {
                    let newIndex = groups.count
                    groups.append((day: day, chats: [chat]))
                    lastDay = day
                    lastNextDay = nextDay
                    lastIndex = newIndex
                    continue
                }
            }
            if let existing = indexByDay[day] {
                groups[existing].chats.append(chat)
                lastDay = day
                lastNextDay = nextDay
                lastIndex = existing
            } else {
                let newIndex = groups.count
                groups.append((day: day, chats: [chat]))
                indexByDay[day] = newIndex
                lastDay = day
                lastNextDay = nextDay
                lastIndex = newIndex
            }
        }
        return groups.map { ChatDaySection(day: $0.day, chats: $0.chats) }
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
