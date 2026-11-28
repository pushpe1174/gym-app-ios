import SwiftData
import SwiftUI
import UIKit

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(WorkoutSession.self) private var session
    @Environment(\.modelContext) private var context
    @State private var isLaunching = true

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.path) {
            HomeView()
                .navigationDestination(for: Route.self) { route in
                    RouteDestination(route: route)
                        // No back button: screens are popped with the animated edge/full-screen swipe.
                        .navigationBarBackButtonHidden()
                }
        }
        .toolbarColorScheme(.dark, for: .statusBar)
        .overlay {
            if isLaunching {
                LaunchView()
                    .transition(.opacity)
            }
        }
        .task {
            #if DEBUG
            DebugSampleData.applyLaunchArguments(context: context, session: session, router: router)
            #endif
            session.refreshLiveActivity()
            if session.isActive && router.path.isEmpty {
                router.showActiveWorkout()
            }
            // Keep the loading screen up just long enough for its intro animation, then fade it out.
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.easeOut(duration: 0.35)) {
                isLaunching = false
            }
        }
    }
}

private struct RouteDestination: View {
    let route: Route

    var body: some View {
        switch route {
        case .workoutDay(let dayID):
            WorkoutDayView(dayID: dayID)
        case .activeWorkout:
            ActiveWorkoutView()
        case .settings:
            SettingsView()
        }
    }
}

/// Hiding the back button normally disables the system swipe-back gestures; re-enable both
/// the edge swipe and the modern full-screen swipe so any rightward pan pops the screen.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
        interactiveContentPopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
