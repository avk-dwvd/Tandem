//
//  SQLiteValue.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/16/26.
//



import Foundation

enum SQLiteValue: Sendable, Equatable {
    case null
    case integer(Int64)
    case real(Double)
    case text(String)
    case blob(Data)
}

protocol SQLiteBindable {
    var sqliteValue: SQLiteValue { get }
}

extension SQLiteValue: SQLiteBindable {
    var sqliteValue: SQLiteValue { self }
}

extension String: SQLiteBindable {
    var sqliteValue: SQLiteValue { .text(self) }
}

extension Int: SQLiteBindable {
    var sqliteValue: SQLiteValue { .integer(Int64(self)) }
}

extension Int64: SQLiteBindable {
    var sqliteValue: SQLiteValue { .integer(self) }
}

extension Double: SQLiteBindable {
    var sqliteValue: SQLiteValue { .real(self) }
}

extension Bool: SQLiteBindable {
    var sqliteValue: SQLiteValue { .integer(self ? 1 : 0) }
}

extension Data: SQLiteBindable {
    var sqliteValue: SQLiteValue { .blob(self) }
}

extension UUID: SQLiteBindable {
    var sqliteValue: SQLiteValue { .text(uuidString) }
}

extension Date: SQLiteBindable {
    var sqliteValue: SQLiteValue {
        .integer(Int64((timeIntervalSince1970 * 1_000).rounded()))
    }
}

extension TaskID: SQLiteBindable {
    var sqliteValue: SQLiteValue { rawValue.sqliteValue }
}

extension ListID: SQLiteBindable {
    var sqliteValue: SQLiteValue { rawValue.sqliteValue }
}

extension ReminderID: SQLiteBindable {
    var sqliteValue: SQLiteValue { rawValue.sqliteValue }
}

extension RecurrenceRuleID: SQLiteBindable {
    var sqliteValue: SQLiteValue { rawValue.sqliteValue }
}

extension Optional: SQLiteBindable where Wrapped: SQLiteBindable {
    var sqliteValue: SQLiteValue {
        switch self {
        case .some(let value):
            value.sqliteValue
        case .none:
            .null
        }
    }
}
