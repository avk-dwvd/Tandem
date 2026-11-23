//
//  SQLiteError.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/16/26.
//



import Foundation
import SQLite3

struct SQLiteError: Error, Sendable, CustomStringConvertible {
    enum Operation: String, Sendable {
        case open
        case configure
        case prepare
        case bind
        case step
        case execute
        case transaction
        case close
    }

    let operation: Operation
    let code: Int32
    let extendedCode: Int32
    let message: String

    var description: String {
        "SQLite \(operation.rawValue) failed " +
        "(code: \(code), extended: \(extendedCode)): \(message)"
    }

    var primaryCode: Int32 {
        code & 0xFF
    }

    var isConstraintViolation: Bool {
        primaryCode == SQLITE_CONSTRAINT
    }

    var isBusy: Bool {
        primaryCode == SQLITE_BUSY ||
        primaryCode == SQLITE_LOCKED
    }

    var isCorruption: Bool {
        primaryCode == SQLITE_CORRUPT ||
        primaryCode == SQLITE_NOTADB
    }

    static func capture(
        _ operation: Operation,
        connection: OpaquePointer?,
        fallbackCode: Int32
    ) -> SQLiteError {
        let extended = connection.map {
            sqlite3_extended_errcode($0)
        } ?? fallbackCode

        let message: String

        if let connection {
            message = String(cString: sqlite3_errmsg(connection))
        } else {
            message = String(cString: sqlite3_errstr(fallbackCode))
        }

        return SQLiteError(
            operation: operation,
            code: fallbackCode & 0xFF,
            extendedCode: extended,
            message: message
        )
    }
}

enum SQLiteDecodingError: Error, Sendable, Equatable {
    case missingColumn(String)
    case nullValue(String)
    case typeMismatch(column: String, expected: String)
    case invalidValue(column: String, reason: String)
}
