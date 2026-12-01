import SwiftUI
import AppKit

/// Development aid: `MAIRY_SNAPSHOT_DIR=/some/dir` makes Mairy walk through its screens,
/// save a PNG of each, and quit — to check the UI against the design without clicking.
/// Use it with a throwaway MAIRY_DATA_DIR (and MAIRY_SAMPLES for fictional pages).
@MainActor
enum SnapshotTour {
    static var isRunning = false

    static func runIfRequested(_ app: AppModel) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["MAIRY_SNAPSHOT_DIR"], !dir.isEmpty,
              env["MAIRY_DATA_DIR"] != nil else { return }
        isRunning = true
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let only = env["MAIRY_SNAPSHOT_ONLY"]?.split(separator: ",").map(String.init)
        let store = app.store
        let today = app.todayKey
        let samples = env["MAIRY_SAMPLES"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        let pages = store.childPages
        let withPicture = pages.first { $0.picture != nil && !$0.recordings.isEmpty }
        let noPicture = pages.first { $0.picture == nil }

        Task { @MainActor in
            if let w = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 600 }) {
                w.setContentSize(NSSize(width: 1280, height: 800))
            }
            try? await Task.sleep(for: .seconds(1.2))
            let steps: [(String, () -> Void)] = [
                ("01-today", { app.child = .today }),
                ("02-recording", {
                    app.recorder.previewForSnapshot(elapsed: 42, level: 0.6)
                    app.child = .recording
                }),
                ("03-listen", {
                    app.recorder.endPreview()
                    if let p = withPicture, let r = p.recordings.last { app.child = .listen(date: p.date, id: r.id) }
                }),
                ("04-saved", { app.child = .saved(date: withPicture?.date ?? today) }),
                ("05-page", { if let p = withPicture { app.child = .page(p.date) } }),
                ("06-page-no-picture", { if let p = noPicture { app.child = .page(p.date) } }),
                ("07-library", { app.child = .library }),
                ("08-today-with-page", {
                    if let samples, store.pages[today] == nil {
                        if let rec = SampleData.addVoice(1, on: today, store: store, from: samples, minute: 0) {
                            store.updateTake(rec.id, on: today) { $0.textStatus = .done; $0.machineText = "Bugün bahçede oynadık." }
                        }
                    }
                    app.child = .today
                }),
                ("08b-todays-page", { app.child = .page(today) }),
                ("09-parent-pages", { app.lock.unlock(at: Date()); app.parent = .pages }),
                ("10-parent-page", { if let p = withPicture { app.parent = .page(p.date) } }),
                ("11-parent-trash", { app.parent = .trash }),
                ("12-settings", { app.parent = .settings }),
            ]
            for (name, action) in steps where only == nil || only!.contains(name) {
                action()
                try? await Task.sleep(for: .seconds(1.0))
                capture(to: out.appendingPathComponent("\(name).png"))
            }
            app.backToChild()
            NSApp.terminate(nil)
        }
    }

    static func capture(to url: URL) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil && $0.frame.width > 600 }),
              let view = window.contentView else { return }
        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        view.cacheDisplay(in: bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
