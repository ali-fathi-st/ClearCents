import ClearCentsKit
import SwiftUI

/// Settings sheet. Phase 1 shows real stored values (currency, storage
/// version, record counts), so running the app proves the database opened
/// and migrated. Currency editing, Face ID lock, CSV export and "Delete all
/// data" arrive with the security work.
struct SettingsView: View {
    @Environment(\.appDatabase) private var database
    @Environment(\.dismiss) private var dismiss
    @State private var state: LoadState = .loading
    @State private var developerMessage: String?

    enum LoadState {
        case loading
        case failed(String)
        case ready(LoadedPreferences, StorageSummary)
    }

    var body: some View {
        NavigationStack {
            Form {
                content
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { load() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            Section {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            }

        case .failed(let message):
            Section {
                Text("Settings could not be loaded.")
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Try Again") { load() }
            }

        case .ready(let loaded, let storage):
            Section("General") {
                LabeledContent("Currency", value: loaded.preferences.currencyCode)
                LabeledContent("Payoff strategy", value: loaded.preferences.debtStrategy.displayName)
            }

            if !loaded.unreadableKeys.isEmpty {
                Section {
                    Text("Some saved settings could not be read and are using their defaults: \(loaded.unreadableKeys.map(\.rawValue).joined(separator: ", ")).")
                        .foregroundStyle(Color.needsReview)
                }
            }

            Section {
                LabeledContent("Records", value: storage.userRecordCount.formatted())
                LabeledContent("Categories", value: storage.categoryCount.formatted())
                LabeledContent("Storage version", value: storage.schemaVersion.formatted())
            } header: {
                Text("Your data")
            } footer: {
                Text("Everything is stored only on this iPhone. Nothing is sent to a server or to an AI service.")
            }

            #if DEBUG
            Section {
                Button("Load Sample Data") { loadSampleData() }
                if let developerMessage {
                    Text(developerMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Developer")
            } footer: {
                Text("Debug builds only. Adds a sample household so screens can be checked with realistic numbers. Refuses if you already have records.")
            }
            #endif
        }
    }

    private func load() {
        guard let database else {
            state = .failed("The database is not available.")
            return
        }
        do {
            state = .ready(try database.loadPreferences(), try database.storageSummary())
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Debug builds only: the button that calls this is compiled out of release builds.
    private func loadSampleData() {
        #if DEBUG
        guard let database else { return }
        do {
            try DevelopmentSeed().load(into: database)
            developerMessage = "Sample data loaded."
        } catch {
            developerMessage = error.localizedDescription
        }
        load()
        #endif
    }
}

extension DebtStrategy {
    var displayName: String {
        switch self {
        case .avalanche: return "Avalanche"
        case .snowball: return "Snowball"
        }
    }
}

#Preview {
    SettingsView()
        .environment(\.appDatabase, try? AppDatabase.inMemory())
}
