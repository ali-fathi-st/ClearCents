import SwiftUI
import UIKit

/// Design tokens. Phase 2 grows this into the full design system; screens use
/// these instead of literal numbers and colours so the app stays consistent
/// and dark mode works everywhere.
///
/// Direction: neutral iOS grouped backgrounds, one restrained accent
/// (AccentColor in the asset catalog), and semantic colours reserved for
/// money meaning.
enum Spacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum Radius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
}

extension Color {
    /// Screen background behind grouped content.
    static let screenBackground = Color(uiColor: .systemGroupedBackground)
    /// Cards and grouped rows.
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)

    /// Money coming in, goals met.
    static let moneyIn = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.30, green: 0.76, blue: 0.54, alpha: 1)
            : UIColor(red: 0.12, green: 0.50, blue: 0.30, alpha: 1)
    })

    /// Overspending, destructive actions.
    static let overspent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.00, green: 0.42, blue: 0.37, alpha: 1)
            : UIColor(red: 0.79, green: 0.23, blue: 0.19, alpha: 1)
    })

    /// Needs review: flagged captures, bills due soon.
    static let needsReview = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.91, green: 0.67, blue: 0.27, alpha: 1)
            : UIColor(red: 0.66, green: 0.42, blue: 0.06, alpha: 1)
    })
}

/// Shown wherever a section has no data yet. Screens never fill the gap with
/// sample numbers; they say plainly what will appear and how to get there.
struct EmptySectionView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.screenBackground)
    }
}
