import ClearCentsKit
import SwiftUI

@main
struct ClearCentsApp: App {
    /// The database is opened and migrated before any screen appears, so no
    /// screen can ever read a half-migrated database.
    @State private var launch = LaunchState.openDatabase()

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .ready(let database):
                RootTabView()
                    .environment(\.appDatabase, database)
            case .failed(let problem):
                DatabaseErrorView(problem: problem) {
                    launch = LaunchState.openDatabase()
                }
            }
        }
    }
}

enum LaunchState {
    case ready(AppDatabase)
    case failed(DatabaseProblem)

    static func openDatabase() -> LaunchState {
        do {
            return .ready(try AppDatabase.openOnDisk())
        } catch {
            return .failed(DatabaseProblem(error))
        }
    }
}
