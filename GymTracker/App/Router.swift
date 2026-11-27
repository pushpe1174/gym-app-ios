import Foundation
import Observation

enum Route: Hashable {
    case workoutDay(UUID)
    case activeWorkout
    case settings
}

@Observable
final class Router {
    var path: [Route] = []

    func push(_ route: Route) {
        path.append(route)
    }

    func pop() {
        if !path.isEmpty {
            path.removeLast()
        }
    }

    func popToRoot() {
        path.removeAll()
    }

    func showActiveWorkout() {
        path = [.activeWorkout]
    }
}
