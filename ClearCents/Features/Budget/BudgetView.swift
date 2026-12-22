import SwiftUI

/// Planned expenses, category limits and the 30-day tracking period. Built in Phases 3–4.
struct BudgetView: View {
    var body: some View {
        EmptySectionView(
            title: "No plan yet",
            systemImage: "calendar.badge.clock",
            message: "List the bills and spending you expect each month, then track 30 days to see how your actual spending compares."
        )
        .navigationTitle("Budget")
    }
}

#Preview {
    NavigationStack { BudgetView() }
}
