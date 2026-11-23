//
//  SQLiteConnection.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/22/26.
//


import Foundation
import SQLite3

/// A single SQLite connection.
///
/// Not thread-safe. All operations must execute on the connection's
/// owning serial execution lane.
///
/// The database scheduler will enforce this ownership.
nonisolated final class SQLiteConnection {

    enum AccessMode {
        case readWrite
        case readOnly
    }

    private var handle: OpaquePointer?

    let location: URL

    // MARK: - Initialization

    init(
        at url: URL,
        mode: AccessMode = .readWrite
    ) throws {
        self.location = url

        let flags: Int32

        switch mode {
        case .readWrite:
            flags = SQLITE_OPEN_READWRITE
                | SQLITE_OPEN_CREATE
                | SQLITE_OPEN_NOMUTEX

        case .readOnly:
            flags = SQLITE_OPEN_READONLY
                | SQLITE_OPEN_NOMUTEX
        }

        var opened: OpaquePointer?

        let result = sqlite3_open_v2(
            url.path,
            &opened,
            flags,
            nil
        )

        guard result == SQLITE_OK, let opened else {
            let error = SQLiteError.capture(
                .open,
                connection: opened,
                fallbackCode: result
            )

            if let opened {
                sqlite3_close_v2(opened)
            }

            throw error
        }

        self.handle = opened

        do {
            try configure(mode: mode)
        } catch {
            close()
            throw error
        }
    }

    deinit {
        if let handle {
            sqlite3_close_v2(handle)
        }
    }

    // MARK: - Configuration

    private func configure(
        mode: AccessMode
    ) throws {
        let connection = try requireHandle()

        let extendedResult = sqlite3_extended_result_codes(
            connection,
            1
        )

        guard extendedResult == SQLITE_OK else {
            throw SQLiteError.capture(
                .configure,
                connection: connection,
                fallbackCode: extendedResult
            )
        }

        let timeoutResult = sqlite3_busy_timeout(
            connection,
            5_000
        )

        guard timeoutResult == SQLITE_OK else {
            throw SQLiteError.capture(
                .configure,
                connection: connection,
                fallbackCode: timeoutResult
            )
        }

        // Foreign key enforcement is per connection.
        try execute("PRAGMA foreign_keys = ON")

        let foreignKeyRows = try query(
            "PRAGMA foreign_keys"
        )

        guard let foreignKeyRow = foreignKeyRows.first,
              try foreignKeyRow.int64("foreign_keys") == 1 else {
            throw configurationError(
                "Foreign key enforcement is disabled"
            )
        }

        switch mode {
        case .readWrite:
            // Enable WAL before opening the read connection.
            let journalRows = try query(
                "PRAGMA journal_mode = WAL"
            )

            guard let journalRow = journalRows.first,
                  try journalRow.string("journal_mode")
                    .lowercased() == "wal" else {
                throw configurationError(
                    "Failed to enable WAL mode"
                )
            }

            try execute("PRAGMA synchronous = FULL")

            let synchronousRows = try query(
                "PRAGMA synchronous"
            )

            guard let synchronousRow = synchronousRows.first,
                  try synchronousRow.int64("synchronous") == 2 else {
                throw configurationError(
                    "Failed to configure synchronous=FULL"
                )
            }

        case .readOnly:
            // A read-only connection must not change journal mode.
            let journalRows = try query(
                "PRAGMA journal_mode"
            )

            guard let journalRow = journalRows.first,
                  try journalRow.string("journal_mode")
                    .lowercased() == "wal" else {
                throw configurationError(
                    "Read connection requires WAL mode"
                )
            }
        }
    }

    // MARK: - Execute

    @discardableResult
    func execute(
        _ sql: String,
        _ parameters: [SQLiteValue] = []
    ) throws -> Int {
        let statement = try prepare(sql, parameters)
        defer {
            statement.finalize()
        }

        let connection = try requireHandle()

        while try statement.step() {}

        return Int(sqlite3_changes(connection))
    }

    // MARK: - Query

    func query(
        _ sql: String,
        _ parameters: [SQLiteValue] = []
    ) throws -> [SQLiteRow] {
        let statement = try prepare(sql, parameters)
        defer {
            statement.finalize()
        }

        var rows: [SQLiteRow] = []

        while try statement.step() {
            rows.append(try statement.row())
        }

        return rows
    }

    // MARK: - Scalar helpers

    func scalarInt64(
        _ sql: String,
        _ parameters: [SQLiteValue] = []
    ) throws -> Int64 {
        let rows = try query(sql, parameters)

        guard let row = rows.first else {
            throw SQLiteDecodingError.invalidValue(
                column: "value",
                reason: "Query returned no rows"
            )
        }

        return try row.int64("value")
    }

    func scalarString(
        _ sql: String,
        _ parameters: [SQLiteValue] = []
    ) throws -> String {
        let rows = try query(sql, parameters)

        guard let row = rows.first else {
            throw SQLiteDecodingError.invalidValue(
                column: "value",
                reason: "Query returned no rows"
            )
        }

        return try row.string("value")
    }

    // MARK: - Statement preparation

    private func prepare(
        _ sql: String,
        _ parameters: [SQLiteValue]
    ) throws -> SQLiteStatement {
        let connection = try requireHandle()

        let statement = try SQLiteStatement(
            sql: sql,
            connection: connection
        )

        do {
            try statement.bind(parameters)
            return statement
        } catch {
            statement.finalize()
            throw error
        }
    }

    // MARK: - Connection lifecycle

    private func requireHandle() throws -> OpaquePointer {
        guard let handle else {
            throw SQLiteError(
                operation: .execute,
                code: SQLITE_MISUSE,
                extendedCode: SQLITE_MISUSE,
                message: "SQLite connection is closed"
            )
        }

        return handle
    }

    private func configurationError(
        _ message: String
    ) -> SQLiteError {
        SQLiteError(
            operation: .configure,
            code: SQLITE_ERROR,
            extendedCode: SQLITE_ERROR,
            message: message
        )
    }

    /// Closes the connection.
    ///
    /// sqlite3_close_v2 permits deferred destruction until
    /// outstanding prepared statements are finalized.
    ///
    /// The connection becomes unusable immediately after success.
    func close() {
        guard let handle else {
            return
        }

        let result = sqlite3_close_v2(handle)

        if result == SQLITE_OK {
            self.handle = nil
        } else {
            assertionFailure(
                "SQLite connection close failed: \(result)"
            )
        }
    }
}
