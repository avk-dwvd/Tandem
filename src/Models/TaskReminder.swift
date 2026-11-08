//
//  TaskReminder.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/8/26.
//


import Foundation

enum ReminderSchedule: Hashable, Codable, Sendable {
    case absolute(Date)
    case relativeToDueDate(offsetSeconds: Int64)
}

struct TaskReminder: Identifiable, Hashable, Codable, Sendable {
    let id: ReminderID

    var taskID: TaskID
    var schedule: ReminderSchedule
    var timeZoneID: String?
    var isEnabled: Bool

    let createdAt: Date
    var updatedAt: Date

    var revision: Int64

    init(
        id: ReminderID = ReminderID(),
        taskID: TaskID,
        schedule: ReminderSchedule,
        timeZoneID: String? = nil,
        now: Date = Date()
    ) throws {
        if let timeZoneID,
           TimeZone(identifier: timeZoneID) == nil {
            throw ModelValidationError.invalidTimeZone
        }

        self.id = id
        self.taskID = taskID
        self.schedule = schedule
        self.timeZoneID = timeZoneID
        self.isEnabled = true
        self.createdAt = now
        self.updatedAt = now
        self.revision = 0
    }

    func validate() throws {
        if let timeZoneID,
           TimeZone(identifier: timeZoneID) == nil {
            throw ModelValidationError.invalidTimeZone
        }

        guard revision >= 0 && updatedAt >= createdAt else {
            throw ModelValidationError.invalidLifecycle
        }
    }
}
