//
//  TaskList.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/8/26.
//



import Foundation

struct TaskList: Identifiable, Hashable, Codable, Sendable {
    let id: ListID

    var name: String
    var color: String
    var icon: String?

    var sortOrder: String
    var sortMode: TaskSortMode

    let createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    var revision: Int64

    init(
        id: ListID = ListID(),
        name: String,
        color: String = "blue",
        sortOrder: String = "",
        now: Date = Date()
    ) throws {
        guard !name.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty else {
            throw ModelValidationError.emptyListName
        }

        self.id = id
        self.name = name
        self.color = color
        self.icon = nil
        self.sortOrder = sortOrder
        self.sortMode = .manual
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.revision = 0
    }

    var isDeleted: Bool {
        deletedAt != nil
    }

    func validate() throws {
        guard !name.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty else {
            throw ModelValidationError.emptyListName
        }

        guard revision >= 0 && updatedAt >= createdAt else {
            throw ModelValidationError.invalidLifecycle
        }
    }
}
