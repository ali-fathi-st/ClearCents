import Foundation
import GRDB

/// What is stored on this device, for Settings › Your data.
public struct StorageSummary: Hashable, Sendable {
    public let schemaVersion: Int
    public let categoryCount: Int
    /// Records the user created: everything except built-in categories.
    public let userRecordCount: Int
}

extension AppDatabase {
    public func storageSummary() throws -> StorageSummary {
        let version = try schemaVersion()
        return try dbWriter.read { db -> StorageSummary in
            var categoryCount = 0
            var userRecordCount = 0
            for table in StoredTables.all {
                let count = try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table) WHERE deleted_at IS NULL") ?? 0
                if table == LedgerCategory.databaseTableName {
                    categoryCount = count
                    let custom = try Int.fetchOne(
                        db,
                        sql: "SELECT count(*) FROM categories WHERE system_key IS NULL AND deleted_at IS NULL"
                    ) ?? 0
                    userRecordCount += custom
                } else {
                    userRecordCount += count
                }
            }
            return StorageSummary(schemaVersion: version, categoryCount: categoryCount, userRecordCount: userRecordCount)
        }
    }
}
