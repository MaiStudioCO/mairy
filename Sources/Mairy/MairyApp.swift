import SwiftUI
import AppKit
import CoreText

@main
struct MairyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app: AppModel

    init() {
        Self.handOffToRunningCopy()
        FontLoader.registerBundledFonts()
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        let model = AppModel()
        SampleData.installIfRequested(model.store)
        _app = State(initialValue: model)
    }

    /// Two copies writing the same diary could overwrite each other, so a second copy
    /// brings the running one forward and quits. Runs with their own MAIRY_DATA_DIR are left alone.
    private static func handOffToRunningCopy() {
        guard ProcessInfo.processInfo.environment["MAIRY_DATA_DIR"] == nil,
              let id = Bundle.main.bundleIdentifier else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        guard let other = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .first(where: { $0.processIdentifier != me && !$0.isTerminated }) else { return }
        other.activate()
        exit(0)
    }

    var body: some Scene {
        Window("Mairy", id: "main") {
            RootView()
                .environment(app)
                .frame(minWidth: 900, minHeight: 640)
                .task {
                    app.launch()
                    SnapshotTour.runIfRequested(app)
                }
        }
        .defaultSize(width: 1280, height: 800)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .commands { MairyCommands(app: app) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Quitting mid-take keeps everything said so far.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated { AppModel.shared?.finishRecordingForQuit() }
        return .terminateNow
    }
}

struct MairyCommands: Commands {
    let app: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(replacing: .appSettings) {
            Button("Büyükler…") { Task { await app.openParent() } }
                .keyboardShortcut(",", modifiers: .command)
        }
        CommandGroup(after: .appInfo) {
            Button("Güncellemeleri denetle…") {
                Task { await app.updater.check() }
            }
        }
    }
}

enum FontLoader {
    /// Registers the fonts shipped in Mairy.app/Contents/Resources/Fonts.
    static func registerBundledFonts() {
        for dir in resourceDirs("Fonts") {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            let fonts = files.filter { ["ttf", "otf"].contains($0.pathExtension.lowercased()) }
            guard !fonts.isEmpty else { continue }
            CTFontManagerRegisterFontURLs(fonts as CFArray, .process, true, nil)
            break
        }
    }

    /// The app bundle's Resources/<name>, or the repo's Resources/<name> when run with `swift run`.
    static func resourceDirs(_ name: String) -> [URL] {
        [
            Bundle.main.resourceURL?.appendingPathComponent(name),
            URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Resources/\(name)"),
        ].compactMap { $0 }
    }
}

/// The gouache drawings in Resources/Art.
enum Art {
    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor
    static func image(_ name: String) -> NSImage? {
        if let i = cache[name] { return i }
        for dir in FontLoader.resourceDirs("Art") {
            if let i = NSImage(contentsOf: dir.appendingPathComponent("\(name).png")) {
                cache[name] = i
                return i
            }
        }
        return nil
    }
}
