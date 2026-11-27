import SwiftData
import SwiftUI

@main
struct GymTrackerApp: App {
    @State private var session = AppEnvironment.session
    @State private var router = Router()

    init() {
        RestNotifier.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(router)
                .tint(GymColor.accentText)
                .preferredColorScheme(.light)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
        .modelContainer(AppEnvironment.modelContainer)
    }
}
