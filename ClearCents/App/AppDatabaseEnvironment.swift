import ClearCentsKit
import SwiftUI

private struct AppDatabaseKey: EnvironmentKey {
    static let defaultValue: AppDatabase? = nil
}

extension EnvironmentValues {
    /// The open, migrated database. Set once at launch by `ClearCentsApp`.
    /// Screens pass it to ClearCentsKit methods; they never write SQL themselves.
    var appDatabase: AppDatabase? {
        get { self[AppDatabaseKey.self] }
        set { self[AppDatabaseKey.self] = newValue }
    }
}
