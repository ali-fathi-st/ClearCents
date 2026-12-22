import Foundation

/// The database was written by a newer version of the app. Opening it with
/// older code could hide or damage data, so the app stops instead.
public struct DatabaseTooNewError: Error, Hashable, Sendable, LocalizedError {
    public let unknownMigrations: [String]

    public var errorDescription: String? {
        "This data was saved by a newer version of ClearCents. Update the app to open it."
    }
}

/// A schema migration failed. GRDB ran it in a transaction, so it was rolled
/// back and the database is exactly as it was before.
public struct DatabaseMigrationError: Error, Sendable, LocalizedError {
    public let underlyingDescription: String

    init(underlying: Error) {
        underlyingDescription = String(describing: underlying)
    }

    public var errorDescription: String? {
        "Updating your data to this version did not finish and was undone. (\(underlyingDescription))"
    }
}

/// A stored row failed validation. Surfaced to the user; never dropped or repaired silently.
public struct DataIntegrityError: Error, Hashable, Sendable, LocalizedError {
    public let table: String
    public let recordId: String?
    public let detail: String

    public var errorDescription: String? {
        "Stored \(table) record \(recordId ?? "(no id)") is not valid: \(detail)"
    }
}

/// A plain-language description of why the database could not be opened,
/// for the startup error screen.
public struct DatabaseProblem: Hashable, Sendable {
    public let title: String
    public let message: String
    public let canRetry: Bool

    public init(_ error: Error) {
        switch error {
        case is DatabaseTooNewError:
            title = "Update required"
            message = "This data was saved by a newer version of ClearCents. Update the app from the App Store to open it. Your data has not been changed."
            canRetry = false
        case is DatabaseMigrationError:
            title = "Your data could not be updated"
            message = "This version needs to update how your data is stored, and that update did not finish. It was undone, so your records are exactly as they were. Try again, or restart your phone if it keeps happening."
            canRetry = true
        default:
            title = "Your data could not be opened"
            message = "Nothing has been changed or deleted. Try again in a moment. (\(error.localizedDescription))"
            canRetry = true
        }
    }
}
