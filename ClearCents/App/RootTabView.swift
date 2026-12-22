import ClearCentsKit
import SwiftUI

/// The five sections of the app on the native tab bar. Each tab owns a
/// NavigationStack, so it gets a large title and pushes its own detail screens
/// while the tab bar stays visible. See docs/ARCHITECTURE.md §6.
struct RootTabView: View {
    var body: some View {
        TabView {
            NavigationStack { HomeView() }
                .tabItem { Label("Home", systemImage: "house") }

            NavigationStack { ActivityView() }
                .tabItem { Label("Activity", systemImage: "list.bullet.rectangle") }

            NavigationStack { BudgetView() }
                .tabItem { Label("Budget", systemImage: "chart.pie") }

            NavigationStack { DebtsView() }
                .tabItem { Label("Debts", systemImage: "creditcard") }

            NavigationStack { InsightsView() }
                .tabItem { Label("Insights", systemImage: "chart.line.uptrend.xyaxis") }
        }
    }
}

#Preview {
    RootTabView()
        .environment(\.appDatabase, try? AppDatabase.inMemory())
}
