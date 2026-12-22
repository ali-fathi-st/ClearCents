import ClearCentsKit
import SwiftUI

/// Dashboard. Phase 2 builds the summary cards (income, expenses, cash flow,
/// debt, savings, budget progress, upcoming bills, payoff progress) and the
/// quick-add field. Until then it says plainly that nothing is recorded.
struct HomeView: View {
    @Environment(\.appDatabase) private var database
    @State private var isShowingSettings = false

    var body: some View {
        EmptySectionView(
            title: "Nothing recorded yet",
            systemImage: "text.badge.plus",
            message: "Type things like “Coffee 6.50” or “Paycheque 2400” to capture spending and income. Your month at a glance will appear here."
        )
        .navigationTitle("Home")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
                .environment(\.appDatabase, database)
        }
    }
}

#Preview {
    NavigationStack { HomeView() }
        .environment(\.appDatabase, try? AppDatabase.inMemory())
}
