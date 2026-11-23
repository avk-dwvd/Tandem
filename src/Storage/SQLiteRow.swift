//
//  SQLiteRow.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/16/26.
//



import Foundation

struct SQLiteRow: Sendable {
    private let columns: [String: SQLiteValue]

    init(columns: [String: SQLiteValue]) {
        self.columns = columns
    }

    subscript(_ name: String) -> SQLiteValue? {
        columns[name]
    }

    func value(_ name: String) throws -> SQLiteValue {
        guard let value = columns[name] else {
            throw SQLiteDecodingError.missingColumn(name)
        }
        return value
    }

    func string(_ name: String) throws -> String {
        switch try value(name) {
        case .text(let value):
            return value
        case .null:
            throw SQLiteDecodingError.nullValue(name)
        default:
            throw mismatch(name, "TEXT")
        }
    }

    func int64(_ name: String) throws -> Int64 {
        switch try value(name) {
        case .integer(let value):
            return value
        case .null:
            throw SQLiteDecodingError.nullValue(name)
        default:
            throw mismatch(name, "INTEGER")
        }
    }

    func double(_ name: String) throws -> Double {
        switch try value(name) {
        case .real(let value):
            return value
        case .null:
            throw SQLiteDecodingError.nullValue(name)
        default:
            throw mismatch(name, "REAL")
        }
    }

    func bool(_ name: String) throws -> Bool {
        let number = try int64(name)

        guard number == 0 || number == 1 else {
            throw SQLiteDecodingError.invalidValue(
                column: name,
                reason: "Expected 0 or 1"
            )
        }

        return number == 1
    }

    func data(_ name: String) throws -> Data {
        switch try value(name) {
        case .blob(let value):
            return value
        case .null:
            throw SQLiteDecodingError.nullValue(name)
        default:
            throw mismatch(name, "BLOB")
        }
    }

    func uuid(_ name: String) throws -> UUID {
        let text = try string(name)

        guard let value = UUID(uuidString: text) else {
            throw SQLiteDecodingError.invalidValue(
                column: name,
                reason: "Invalid UUID"
            )
        }

        return value
    }

    func date(_ name: String) throws -> Date {
        let milliseconds = try int64(name)

        return Date(
            timeIntervalSince1970: Double(milliseconds) / 1_000
        )
    }

    func optionalString(_ name: String) throws -> String? {
        switch try value(name) {
        case .null:
            return nil
        case .text(let value):
            return value
        default:
            throw mismatch(name, "TEXT or NULL")
        }
    }

    func optionalInt64(_ name: String) throws -> Int64? {
        switch try value(name) {
        case .null:
            return nil
        case .integer(let value):
            return value
        default:
            throw mismatch(name, "INTEGER or NULL")
        }
    }

    func optionalDate(_ name: String) throws -> Date? {
        guard let milliseconds = try optionalInt64(name) else {
            return nil
        }

        return Date(
            timeIntervalSince1970: Double(milliseconds) / 1_000
        )
    }

    private func mismatch(
        _ column: String,
        _ expected: String
    ) -> SQLiteDecodingError {
        .typeMismatch(column: column, expected: expected)
    }
}
