//
//  TaskDueDate.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/8/26.
//


import Foundation

enum ModelValidationError: Error, Equatable, Sendable {
    case emptyTitle
    case emptyListName
    case invalidCalendarDate
    case invalidTimeZone
    case invalidReminderOffset
    case invalidLifecycle
}

struct CalendarDate: Hashable, Codable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day

        guard
            let date = calendar.date(from: components),
            calendar.dateComponents(
                [.year, .month, .day],
                from: date
            ) == components
        else {
            throw ModelValidationError.invalidCalendarDate
        }

        self.year = year
        self.month = month
        self.day = day
    }

    var iso8601: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    init(iso8601: String) throws {
        let parts = iso8601.split(
            separator: "-",
            omittingEmptySubsequences: false
        )

        guard
            parts.count == 3,
            parts[0].count == 4,
            parts[1].count == 2,
            parts[2].count == 2,
            let year = Int(parts[0]),
            let month = Int(parts[1]),
            let day = Int(parts[2])
        else {
            throw ModelValidationError.invalidCalendarDate
        }

        try self.init(year: year, month: month, day: day)

        guard self.iso8601 == iso8601 else {
            throw ModelValidationError.invalidCalendarDate
        }
    }
}

enum TaskDueDate: Hashable, Codable, Sendable {
    case calendar(CalendarDate)
    case instant(Date, timeZoneID: String)

    static func exact(
        _ date: Date,
        timeZoneID: String
    ) throws -> Self {
        guard TimeZone(identifier: timeZoneID) != nil else {
            throw ModelValidationError.invalidTimeZone
        }

        return .instant(date, timeZoneID: timeZoneID)
    }
}
