import Foundation
import GRDB

/// The app's single SQLite database. All financial data lives in one file in
/// the app's sandbox; nothing is sent anywhere.
///
/// Opening it checks the schema version and runs pending migrations before
/// any screen can read, so the UI never sees a half-migrated database.
public final class AppDatabase: @unchecked Sendable {
    /// The GRDB connection. Internal: screens call the typed methods below and
    /// never write SQL themselves.
    let dbWriter: any DatabaseWriter

    init(
        _ dbWriter: any DatabaseWriter,
        migrator: DatabaseMigrator = AppDatabase.makeMigrator(),
        knownMigrations: [String] = Schema.migrationIdentifiers
    ) throws {
        self.dbWriter = dbWriter
        try AppDatabase.refuseNewerDatabase(dbWriter, knownMigrations: knownMigrations)
        do {
            try migrator.migrate(dbWriter)
        } catch {
            throw DatabaseMigrationError(underlying: error)
        }
    }

    // MARK: Opening

    /// The on-device database in Application Support. Uses WAL (DatabasePool)
    /// so reads are never blocked by a write in progress.
    public static func openOnDisk() throws -> AppDatabase {
        let fileManager = FileManager.default
        let folder = try fileManager
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Database", isDirectory: true)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let fileURL = folder.appendingPathComponent("ClearCents.sqlite")
        let pool = try DatabasePool(path: fileURL.path, configuration: makeConfiguration())
        return try AppDatabase(pool)
    }

    /// A fresh, migrated, in-memory database for tests and SwiftUI previews.
    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue(configuration: makeConfiguration()))
    }

    static func makeConfiguration() -> Configuration {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        configuration.prepareDatabase { db in
            // A confirmed transaction must survive power loss.
            try db.execute(sql: "PRAGMA synchronous = FULL")
        }
        return configuration
    }

    // MARK: Migrations

    /// Every migration, oldest first. To change the schema, add a migration;
    /// never edit one that has shipped, and never erase the database to
    /// "recover" from a schema change.
    static func makeMigrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration(Schema.migrationIdentifiers[0]) { db in
            try db.execute(sql: Schema.v1Initial)
        }
        return migrator
    }

    /// Stops if the file holds migrations this version does not know, which
    /// means a newer app version wrote it.
    static func refuseNewerDatabase(_ dbWriter: any DatabaseWriter, knownMigrations: [String]) throws {
        let applied: [String] = try dbWriter.read { db -> [String] in
            guard try db.tableExists("grdb_migrations") else { return [] }
            return try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations")
        }
        let unknown = applied.filter { !knownMigrations.contains($0) }
        if !unknown.isEmpty {
            throw DatabaseTooNewError(unknownMigrations: unknown)
        }
    }

    /// Number of schema migrations applied; shown in Settings as the storage version.
    public func schemaVersion() throws -> Int {
        try dbWriter.read { db -> Int in
            guard try db.tableExists("grdb_migrations") else { return 0 }
            return try Int.fetchOne(db, sql: "SELECT count(*) FROM grdb_migrations") ?? 0
        }
    }

    // MARK: Categories

    public func categories(kind: FlowKind? = nil, includeArchived: Bool = false) throws -> [LedgerCategory] {
        var conditions = ["deleted_at IS NULL"]
        var arguments = StatementArguments()
        if let kind {
            conditions.append("kind = ?")
            arguments += [kind]
        }
        if !includeArchived {
            conditions.append("archived_at IS NULL")
        }
        let sql = "SELECT * FROM categories WHERE \(conditions.joined(separator: " AND ")) ORDER BY kind, sort_order, name"
        return try dbWriter.read { db -> [LedgerCategory] in
            try LedgerCategory.fetchAllValidated(db, sql: sql, arguments: arguments)
        }
    }
}
