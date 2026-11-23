//
//  SQLiteStatement.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/16/26.
//



import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(
    -1,
    to: sqlite3_destructor_type.self
)

final class SQLiteStatement {
    private enum State {
        case ready
        case rowAvailable
        case finished
        case finalized
    }

    private var handle: OpaquePointer?
    private let connection: OpaquePointer
    private var state: State = .ready

    init(
        sql: String,
        connection: OpaquePointer
    ) throws {
        self.connection = connection

        var prepared: OpaquePointer?
        var trailingSQL = ""

        let result = sql.withCString { pointer in
            var tail: UnsafePointer<CChar>?

            let result = sqlite3_prepare_v2(
                connection,
                pointer,
                -1,
                &prepared,
                &tail
            )

            if result == SQLITE_OK, let tail {
                trailingSQL = String(cString: tail)
            }

            return result
        }

        guard result == SQLITE_OK else {
            if let prepared {
                sqlite3_finalize(prepared)
            }

            throw SQLiteError.capture(
                .prepare,
                connection: connection,
                fallbackCode: result
            )
        }

        guard let prepared else {
            throw misuse("SQL contains no executable statement")
        }

        guard Self.containsOnlyTrivia(trailingSQL) else {
            sqlite3_finalize(prepared)
            throw misuse("Multiple SQL statements are not allowed")
        }

        self.handle = prepared
    }

    deinit {
        if let handle {
            sqlite3_finalize(handle)
        }
    }

    // MARK: - SQL tail validation

    private static func containsOnlyTrivia(
        _ text: String
    ) -> Bool {
        let characters = Array(text)
        var index = 0

        while index < characters.count {
            if characters[index].isWhitespace {
                index += 1
                continue
            }

            if index + 1 < characters.count,
               characters[index] == "-",
               characters[index + 1] == "-" {
                index += 2

                while index < characters.count,
                      characters[index] != "\n" {
                    index += 1
                }

                continue
            }

            if index + 1 < characters.count,
               characters[index] == "/",
               characters[index + 1] == "*" {
                index += 2
                var closed = false

                while index + 1 < characters.count {
                    if characters[index] == "*",
                       characters[index + 1] == "/" {
                        index += 2
                        closed = true
                        break
                    }

                    index += 1
                }

                guard closed else { return false }
                continue
            }

            return false
        }

        return true
    }

    // MARK: - Binding

    func bind(_ values: [SQLiteValue]) throws {
        guard let handle, state == .ready else {
            throw misuse("Cannot bind an executed or finalized statement")
        }

        let expected = Int(
            sqlite3_bind_parameter_count(handle)
        )

        guard expected == values.count else {
            throw SQLiteDecodingError.invalidValue(
                column: "parameters",
                reason: "Expected \(expected), received \(values.count)"
            )
        }

        for (offset, value) in values.enumerated() {
            try bind(value, at: Int32(offset + 1))
        }
    }

    private func bind(
        _ value: SQLiteValue,
        at index: Int32
    ) throws {
        guard let handle else {
            throw misuse("Statement is finalized")
        }

        let result: Int32

        switch value {
        case .null:
            result = sqlite3_bind_null(handle, index)

        case .integer(let number):
            result = sqlite3_bind_int64(handle, index, number)

        case .real(let number):
            result = sqlite3_bind_double(handle, index, number)

        
        case .text(let string):
            let utf8 = Array(string.utf8)

            result = utf8.withUnsafeBufferPointer { buffer -> Int32 in
                var emptyByte: UInt8 = 0

                if buffer.isEmpty {
                    return withUnsafePointer(to: &emptyByte) { pointer in
                        sqlite3_bind_text64(
                            handle,
                            index,
                            UnsafeRawPointer(pointer)
                                .assumingMemoryBound(to: CChar.self),
                            0,
                            sqliteTransient,
                            UInt8(SQLITE_UTF8)
                        )
                    }
                }

                return sqlite3_bind_text64(
                    handle,
                    index,
                    UnsafeRawPointer(buffer.baseAddress!)
                        .assumingMemoryBound(to: CChar.self),
                    UInt64(buffer.count),
                    sqliteTransient,
                    UInt8(SQLITE_UTF8)
                )
            }

        case .blob(let data):
            result = data.withUnsafeBytes {
                (bytes: UnsafeRawBufferPointer) -> Int32 in

                var emptyByte: UInt8 = 0

                if bytes.isEmpty {
                    return withUnsafePointer(to: &emptyByte) { pointer in
                        sqlite3_bind_blob64(
                            handle,
                            index,
                            pointer,
                            0,
                            sqliteTransient
                        )
                    }
                }

                return sqlite3_bind_blob64(
                    handle,
                    index,
                    bytes.baseAddress,
                    UInt64(bytes.count),
                    sqliteTransient
                )
            }

        }

        guard result == SQLITE_OK else {
            throw SQLiteError.capture(
                .bind,
                connection: connection,
                fallbackCode: result
            )
        }
    }

    // MARK: - Execution

    @discardableResult
    func step() throws -> Bool {
        guard let handle else {
            throw misuse("Statement is finalized")
        }

        guard state != .finished else {
            throw misuse("Statement has already finished")
        }

        let result = sqlite3_step(handle)

        switch result {
        case SQLITE_ROW:
            state = .rowAvailable
            return true

        case SQLITE_DONE:
            state = .finished
            return false

        default:
            state = .finished
            throw SQLiteError.capture(
                .step,
                connection: connection,
                fallbackCode: result
            )
        }
    }

    // MARK: - Row extraction

    func row() throws -> SQLiteRow {
        guard let handle, state == .rowAvailable else {
            throw misuse("No current row is available")
        }

        let count = sqlite3_column_count(handle)
        var columns: [String: SQLiteValue] = [:]
        columns.reserveCapacity(Int(count))

        for index in 0..<count {
            let name = String(
                cString: sqlite3_column_name(handle, index)
            )

            guard columns[name] == nil else {
                throw SQLiteDecodingError.invalidValue(
                    column: name,
                    reason: "Duplicate column name"
                )
            }

            columns[name] = try readColumn(handle, at: index)
        }

        return SQLiteRow(columns: columns)
    }

    private func readColumn(
        _ handle: OpaquePointer,
        at index: Int32
    ) throws -> SQLiteValue {
        switch sqlite3_column_type(handle, index) {
        case SQLITE_NULL:
            return .null

        case SQLITE_INTEGER:
            return .integer(
                sqlite3_column_int64(handle, index)
            )

        case SQLITE_FLOAT:
            return .real(
                sqlite3_column_double(handle, index)
            )

        case SQLITE_TEXT:
            guard let pointer = sqlite3_column_text(handle, index) else {
                throw decodingError(index, "Invalid TEXT pointer")
            }

            let length = Int(
                sqlite3_column_bytes(handle, index)
            )

            let bytes = UnsafeRawBufferPointer(
                start: pointer,
                count: length
            )

            guard let string = String(
                bytes: bytes,
                encoding: .utf8
            ) else {
                throw decodingError(index, "Invalid UTF-8")
            }

            return .text(string)

        case SQLITE_BLOB:
            let length = Int(
                sqlite3_column_bytes(handle, index)
            )

            if length == 0 {
                return .blob(Data())
            }

            guard let pointer = sqlite3_column_blob(
                handle,
                index
            ) else {
                throw decodingError(index, "Invalid BLOB pointer")
            }

            return .blob(Data(bytes: pointer, count: length))

        default:
            throw decodingError(
                index,
                "Unsupported SQLite storage class"
            )
        }
    }

    // MARK: - Cleanup

    func finalize() {
        guard let handle else { return }

        sqlite3_finalize(handle)
        self.handle = nil
        state = .finalized
    }

    private func misuse(_ message: String) -> SQLiteError {
        SQLiteError(
            operation: .execute,
            code: SQLITE_MISUSE,
            extendedCode: SQLITE_MISUSE,
            message: message
        )
    }

    private func decodingError(
        _ index: Int32,
        _ message: String
    ) -> SQLiteDecodingError {
        .invalidValue(
            column: "\(index)",
            reason: message
        )
    }
}
