//
//  TaskEnums.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/8/26.
//


import Foundation

enum TaskStatus: String, Codable, Sendable, CaseIterable {
    case active
    case completed
    case deleted
}

enum TaskPriority: Int, Codable, Sendable, CaseIterable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3
    case urgent = 4
}

enum TaskSortMode: String, Codable, Sendable, CaseIterable {
    case manual
    case dueDate
    case priority
    case alphabetical
    case createdAt
}

enum TaskLifecycleEvent: String, Codable, Sendable {
    case created
    case completed
    case reopened
    case deleted
    case restored
    case moved
}
