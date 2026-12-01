import Foundation
import AppKit
import Observation

/// Checks GitHub Releases for a newer Mairy and installs it in place.
/// The diary lives in ~/Library/Application Support/Mairy, so updating never touches it.
@MainActor
@Observable
final class Updater {
    enum State: Equatable {
        case idle, checking, upToDate, available, downloading, installing
        case failed(String)
    }

    struct Release: Equatable {
        let version: String
        let notes: String
        let zipURL: URL
    }

    private(set) var state: State = .idle
    private(set) var release: Release?
    private(set) var lastChecked: Date?

    /// "owner/repo", from Info.plist (set by scripts/build.sh).
    var repo: String? {
        let r = Bundle.main.object(forInfoDictionaryKey: "MairyUpdateRepo") as? String
        return (r?.isEmpty ?? true) ? nil : r
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    var autoCheck: Bool {
        get { UserDefaults.standard.object(forKey: "autoUpdateCheck") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoUpdateCheck") }
    }

    func checkIfDue() {
        guard autoCheck else { return }
        let last = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        if Date().timeIntervalSince(last) > 6 * 3600 { Task { await check() } }
    }

    func check() async {
        guard let repo else { state = .failed("Bu sürümün güncelleme kaynağı yok."); return }
        state = .checking
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Mairy-updater", forHTTPHeaderField: "User-Agent")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
                state = (resp as? HTTPURLResponse)?.statusCode == 404 ? .upToDate : .failed("GitHub’a ulaşılamadı.")
                return
            }
            struct GHRelease: Decodable {
                struct Asset: Decodable { let name: String; let browser_download_url: URL }
                let tag_name: String
                let body: String?
                let assets: [Asset]
            }
            let gh = try JSONDecoder().decode(GHRelease.self, from: data)
            UserDefaults.standard.set(Date(), forKey: "lastUpdateCheck")
            lastChecked = Date()
            let version = gh.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            guard let asset = gh.assets.first(where: { $0.name.hasSuffix(".zip") }) else { state = .upToDate; return }
            if Self.isNewer(version, than: Self.currentVersion) {
                release = Release(version: version, notes: gh.body ?? "", zipURL: asset.browser_download_url)
                state = .available
            } else {
                release = nil
                state = .upToDate
            }
        } catch {
            state = .failed("Güncellemeler denetlenemedi: \(error.localizedDescription)")
        }
    }

    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// Downloads the release, swaps the app bundle once Mairy quits, and reopens it.
    func install(beforeQuit: @escaping () -> Void) async {
        guard let release else { return }
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension == "app" else { state = .failed("Güncellemek için Mairy’yi uygulama olarak çalıştırın."); return }
        let parent = appURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path) else {
            state = .failed("Mairy kendini \(parent.path) içinde değiştiremiyor. Uygulamalar klasörüne taşıyın.")
            return
        }
        state = .downloading
        do {
            let (tmp, resp) = try await URLSession.shared.download(from: release.zipURL)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { state = .failed("İndirme başarısız oldu."); return }
            state = .installing
            let fm = FileManager.default
            let work = fm.temporaryDirectory.appendingPathComponent("mairy-update-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            let zip = work.appendingPathComponent("Mairy.zip")
            try fm.moveItem(at: tmp, to: zip)
            try Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, work.path])
            guard let newApp = try fm.contentsOfDirectory(at: work, includingPropertiesForKeys: nil)
                .first(where: { $0.pathExtension == "app" }) else {
                state = .failed("Güncellemede uygulama yoktu."); return
            }
            try? Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", newApp.path])
            // The new bundle must have a valid signature, made by the same Apple team as this copy.
            var verify = ["--verify", "--deep", "--strict"]
            if let team = Bundle.main.object(forInfoDictionaryKey: "MairyTeamID") as? String, !team.isEmpty {
                verify += ["-R=anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""]
            }
            try Self.run("/usr/bin/codesign", verify + [newApp.path])

            let pid = ProcessInfo.processInfo.processIdentifier
            let script = """
            while /bin/kill -0 \(pid) 2>/dev/null; do /bin/sleep 0.2; done
            OLD="\(work.path)/previous.app"
            if /bin/mv "\(appURL.path)" "$OLD" && /bin/mv "\(newApp.path)" "\(appURL.path)"; then
              /bin/rm -rf "\(work.path)"
            else
              [ -d "$OLD" ] && [ ! -d "\(appURL.path)" ] && /bin/mv "$OLD" "\(appURL.path)"
            fi
            /usr/bin/open "\(appURL.path)"
            """
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", script]
            try p.run()
            beforeQuit()
            NSApp.terminate(nil)
        } catch {
            state = .failed("Güncelleme kurulamadı: \(error.localizedDescription)")
        }
    }

    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            throw NSError(domain: "Mairy", code: Int(p.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: "\(URL(fileURLWithPath: tool).lastPathComponent) failed"])
        }
    }
}
