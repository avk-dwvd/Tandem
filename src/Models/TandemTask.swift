//
//  TandemTask.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/8/26.
//



import Foundation

struct TandemTask: Identifiable, Hashable, Codable, Sendable {
    let id: TaskID

    var listID: ListID
    var parentTaskID: TaskID?

    var title: String
    var notes: String?

    var status: TaskStatus
    var priority: TaskPriority
    
    var sortOrder: String

    var dueDate: TaskDueDate?

    let createdAt: Date
    var updatedAt: Date
    var completedAt: Date?
    var deletedAt: Date?
    var purgeAfter: Date?

    var recurrenceRuleID: RecurrenceRuleID?
    var recurrenceOccurrenceAt: Date?
    var sourceTaskID: TaskID?

    var revision: Int64

    init(
        id: TaskID = TaskID(),
        listID: ListID,
        title: String,
        sortOrder: String = "",
        parentTaskID: TaskID? = nil,
        now: Date = Date()
    ) throws {
        guard !title.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty else {
            throw ModelValidationError.emptyTitle
        }

        self.id = id
        self.listID = listID
        self.parentTaskID = parentTaskID
        self.title = title
        self.notes = nil
        self.status = .active
        self.priority = .none
        self.sortOrder = sortOrder
        self.dueDate = nil
        self.createdAt = now
        self.updatedAt = now
        self.completedAt = nil
        self.deletedAt = nil
        self.purgeAfter = nil
        self.recurrenceRuleID = nil
        self.recurrenceOccurrenceAt = nil
        self.sourceTaskID = nil
        self.revision = 0
    }

    var isCompleted: Bool {
        status == .completed
    }

    var isDeleted: Bool {
        status == .deleted
    }

    var isSubtask: Bool {
        parentTaskID != nil
    }

    func validate() throws {
        guard !title.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty else {
            throw ModelValidationError.emptyTitle
        }

        guard parentTaskID != id else {
            throw ModelValidationError.invalidLifecycle
        }

        guard revision >= 0 else {
            throw ModelValidationError.invalidLifecycle
        }

        guard updatedAt >= createdAt else {
            throw ModelValidationError.invalidLifecycle
        }

        if status == .completed && completedAt == nil {
            throw ModelValidationError.invalidLifecycle
        }

        if status == .deleted && deletedAt == nil {
            throw ModelValidationError.invalidLifecycle
        }

        if status != .deleted && deletedAt != nil {
            throw ModelValidationError.invalidLifecycle
        }
    }
}
