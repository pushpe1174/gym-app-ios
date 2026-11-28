import SwiftData

/// Objects shared by the UI and by App Intents that run from the Live Activity buttons.
enum AppEnvironment {
    static let modelContainer: ModelContainer = {
        do {
            return try ModelContainer(for: Split.self)
        } catch {
            fatalError("Could not create the model container: \(error)")
        }
    }()

    static let session = WorkoutSession(modelContext: modelContainer.mainContext)
}
