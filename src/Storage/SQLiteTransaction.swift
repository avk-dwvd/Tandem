//
//  SQLiteTransaction.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/22/26.
//




import Foundation
import SQLite3

// MARK: - Transaction errors

nonisolated enum SQLiteTransactionError: Error {
    case expired
    case rollbackFailed(
        original: any Error,
        rollback: any Error
    )
}

// MARK: - Transaction handle

/// A synchronous, transaction-scoped interface to SQLite.
///
/// The handle becomes invalid when its transaction closure exits.
/// Retaining it beyond that closure does not extend its lifetime.
///
/// Transaction handles must remain on their owning execution lane.
nonisolated final class SQLiteTransaction {
    private let connection: SQLiteConnection
    private var isActive = true

    fileprivate init(connection: SQLiteConnection) {
        self.connection = connection
    }

    // MARK: - Lifetime

    fileprivate func invalidate() {
        isActive = false
    }

    private func validate() throws {
        guard isActive else {
            throw SQLiteTransactionError.expired
        }
    }

    // MARK: - Writes

    @discardableResult
    func execute(
        _ sql: String,
        _ parameters: [SQLiteValue] = []
    ) throws -> Int {
        try validate()
        return try connection.execute(sql, parameters)
    }

    // MARK: - Reads

    func query(
        _ sql: String,
        _ parameters: [SQLiteValue] = []
    ) throws -> [SQLiteRow] {
        try validate()
        return try connection.query(sql, parameters)
    }

    func scalarInt64(
        _ sql: String,
        _ parameters: [SQLiteValue] = []
    ) throws -> Int64 {
        try validate()
        return try connection.scalarInt64(sql, parameters)
    }

    func scalarString(
        _ sql: String,
        _ parameters: [SQLiteValue] = []
    ) throws -> String {
        try validate()
        return try connection.scalarString(sql, parameters)
    }
}

// MARK: - Transaction execution

extension SQLiteConnection {
    /// Executes an atomic write transaction.
    ///
    /// BEGIN IMMEDIATE acquires the SQLite writer reservation.
    /// Successful operations are committed together.
    /// Failed operations are rolled back together.
    ///
    /// The closure is synchronous and non-escaping.
    /// Nested transactions are not supported.
    func transaction<T>(
        _ operation: (SQLiteTransaction) throws -> T
    ) throws -> T {
        try execute("BEGIN IMMEDIATE")

        let transaction = SQLiteTransaction(connection: self)

        defer {
            transaction.invalidate()
        }

        do {
            let result = try operation(transaction)
            try execute("COMMIT")
            return result
        } catch {
            let originalError = error

            do {
                try execute("ROLLBACK")
            } catch {
                throw SQLiteTransactionError.rollbackFailed(
                    original: originalError,
                    rollback: error
                )
            }

            throw originalError
        }
    }
}
