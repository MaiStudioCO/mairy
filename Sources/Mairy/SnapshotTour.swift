import Foundation

enum SnapshotTour {
    @MainActor static var isRunning = false
    @MainActor static func runIfRequested(_ app: AppModel) {}
}
