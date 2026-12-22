import SwiftUI

/// Goals, spending trends, planned vs actual, and debt reduction. Built in Phase 6.
struct InsightsView: View {
    var body: some View {
        EmptySectionView(
            title: "Insights need a little history",
            systemImage: "target",
            message: "Once you’ve recorded some spending, trends, category breakdowns and goal progress will show up here."
        )
        .navigationTitle("Insights")
    }
}

#Preview {
    NavigationStack { InsightsView() }
}
