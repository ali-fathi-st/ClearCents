import ClearCentsKit
import SwiftUI

/// Shown instead of the app when the database cannot be opened. Says what
/// happened in plain language and offers a retry. Nothing is ever deleted or
/// reset to "recover": a failed migration has already been rolled back.
struct DatabaseErrorView: View {
    let problem: DatabaseProblem
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(problem.title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(problem.message)
        } actions: {
            if problem.canRetry {
                Button("Try Again", action: retry)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

#Preview {
    DatabaseErrorView(problem: DatabaseProblem(CocoaError(.fileReadNoPermission))) {}
}
