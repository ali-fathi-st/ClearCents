import SwiftUI

/// Debts, balances and the avalanche / snowball payoff planner. Built in Phase 5.
struct DebtsView: View {
    var body: some View {
        EmptySectionView(
            title: "No debts added",
            systemImage: "creditcard",
            message: "Add your credit cards, loans and lines of credit to see what you owe, the estimated interest, and a realistic payoff plan."
        )
        .navigationTitle("Debts")
    }
}

#Preview {
    NavigationStack { DebtsView() }
}
