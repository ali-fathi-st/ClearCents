import SwiftUI

/// Confirmed transactions (income and expenses) and the capture inbox. Built in Phase 3.
struct ActivityView: View {
    var body: some View {
        EmptySectionView(
            title: "No activity yet",
            systemImage: "tray",
            message: "Confirmed expenses and income will be listed here. Anything you captured but haven’t reviewed stays separate, in your inbox."
        )
        .navigationTitle("Activity")
    }
}

#Preview {
    NavigationStack { ActivityView() }
}
