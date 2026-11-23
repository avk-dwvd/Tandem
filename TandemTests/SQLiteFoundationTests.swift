//
//  SQLiteFoundationTests.swift
//  Tandem
//
//  Created by Advik Dwivedi on 11/22/26.
//



import Foundation
import Testing
@testable import Tandem

@Suite("SQLite Foundation")
struct SQLiteFoundationTests {

    private func temporaryDatabase() throws -> (
        connection: SQLiteConnection,
        directory: URL
    ) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                UUID().uuidString,
                isDirectory: true
            )

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let connection = try SQLiteConnection(
            at: directory.appendingPathComponent("tasks.db")
        )

        return (connection, directory)
    }

    @Test("Connection configures WAL and foreign keys")
    func configuration() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        let journal = try db.query("PRAGMA journal_mode")
        #expect(
            try journal[0].string("journal_mode") == "wal"
        )

        let foreignKeys = try db.query("PRAGMA foreign_keys")
        #expect(
            try foreignKeys[0].int64("foreign_keys") == 1
        )

        let synchronous = try db.query("PRAGMA synchronous")
        #expect(
            try synchronous[0].int64("synchronous") == 2
        )
    }

    @Test("Parameterized INSERT and SELECT")
    func parameterBinding() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        try db.execute("""
            CREATE TABLE examples (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                completed INTEGER NOT NULL
            )
            """)

        let id = UUID()
        let title = "Prepare Tandem's SQLite layer"

        try db.execute(
            "INSERT INTO examples VALUES (?, ?, ?)",
            [
                id.sqliteValue,
                title.sqliteValue,
                false.sqliteValue
            ]
        )

        let rows = try db.query(
            "SELECT * FROM examples WHERE id = ?",
            [id.sqliteValue]
        )

        #expect(rows.count == 1)
        #expect(try rows[0].uuid("id") == id)
        #expect(try rows[0].string("title") == title)
        #expect(try rows[0].bool("completed") == false)
    }

    @Test("Unicode and Markdown round-trip")
    func unicodeAndMarkdown() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        try db.execute(
            "CREATE TABLE notes (content TEXT NOT NULL)"
        )

        let markdown = """
            # Tandem 🚀

            **Bold**, *italic*, and [link](https://example.com)

            日本語 · हिन्दी · العربية
            """

        try db.execute(
            "INSERT INTO notes VALUES (?)",
            [markdown.sqliteValue]
        )

        let rows = try db.query("SELECT content FROM notes")

        #expect(try rows[0].string("content") == markdown)
    }

    @Test("Empty BLOB is not NULL")
    func emptyBlob() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        try db.execute("CREATE TABLE blobs (value BLOB)")

        try db.execute(
            "INSERT INTO blobs VALUES (?)",
            [Data().sqliteValue]
        )

        let rows = try db.query("""
            SELECT value, typeof(value) AS storage_type
            FROM blobs
            """)

        #expect(try rows[0].data("value").isEmpty)
        #expect(try rows[0].string("storage_type") == "blob")
    }

    @Test("NULL is distinct from missing columns")
    func nullHandling() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        let rows = try db.query(
            "SELECT NULL AS optional_value"
        )

        #expect(
            try rows[0].optionalString("optional_value") == nil
        )

        #expect(throws: SQLiteDecodingError.self) {
            try rows[0].string("optional_value")
        }

        #expect(throws: SQLiteDecodingError.self) {
            try rows[0].string("nonexistent")
        }
    }

    @Test("Transactions commit atomically")
    func transactionCommit() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        try db.execute(
            "CREATE TABLE items (id INTEGER PRIMARY KEY)"
        )

        try db.transaction { tx in
            try tx.execute(
                "INSERT INTO items VALUES (?)",
                [.integer(1)]
            )

            try tx.execute(
                "INSERT INTO items VALUES (?)",
                [.integer(2)]
            )
        }

        let count = try db.scalarInt64(
            "SELECT COUNT(*) AS value FROM items"
        )

        #expect(count == 2)
    }

    @Test("Failed transaction rolls back every write")
    func transactionRollback() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        try db.execute(
            "CREATE TABLE items (id INTEGER PRIMARY KEY)"
        )

        #expect(throws: SQLiteError.self) {
            try db.transaction { tx in
                try tx.execute(
                    "INSERT INTO items VALUES (1)"
                )

                try tx.execute(
                    "INSERT INTO items VALUES (1)"
                )
            }
        }

        let count = try db.scalarInt64(
            "SELECT COUNT(*) AS value FROM items"
        )

        #expect(count == 0)
    }

    @Test("Multiple SQL statements are rejected")
    func multipleStatements() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        #expect(throws: SQLiteError.self) {
            try db.execute(
                "CREATE TABLE first (id INTEGER); " +
                "CREATE TABLE second (id INTEGER)"
            )
        }

        let count = try db.scalarInt64("""
            SELECT COUNT(*) AS value
            FROM sqlite_master
            WHERE type = 'table'
              AND name = 'first'
            """)

        #expect(count == 0)
    }

    @Test("Database persists after reopening")
    func reopenDatabase() throws {
        let (db, directory) = try temporaryDatabase()
        defer {
            db.close()
            try? FileManager.default.removeItem(at: directory)
        }

        let url = directory.appendingPathComponent("tasks.db")

        try db.execute(
            "CREATE TABLE persisted (value TEXT)"
        )

        try db.execute(
            "INSERT INTO persisted VALUES (?)",
            ["Tandem".sqliteValue]
        )

        db.close()

        let reopened = try SQLiteConnection(at: url)
        defer { reopened.close() }

        let rows = try reopened.query(
            "SELECT value FROM persisted"
        )

        #expect(try rows[0].string("value") == "Tandem")
    }
}
