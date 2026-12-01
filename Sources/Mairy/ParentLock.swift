import Foundation
import LocalAuthentication

/// The grown-ups' side opens with Touch ID or the Mac's password and stays open
/// while it's being used; ten quiet minutes and it goes back to her side.
struct ParentLock: Equatable {
    static let timeout: TimeInterval = 600

    private(set) var unlockedUntil: Date?

    func isUnlocked(at now: Date) -> Bool {
        guard let until = unlockedUntil else { return false }
        return now < until
    }

    mutating func unlock(at now: Date) { unlockedUntil = now.addingTimeInterval(Self.timeout) }

    /// Activity keeps an open lock open; it never opens a closed one.
    mutating func touch(at now: Date) {
        guard isUnlocked(at: now) else { return }
        unlockedUntil = now.addingTimeInterval(Self.timeout)
    }

    mutating func lock() { unlockedUntil = nil }
}

enum ParentAuth {
    /// Touch ID, or the Mac account's password.
    static func authenticate() async -> Bool {
        let ctx = LAContext()
        var error: NSError?
        // A Mac with no login password can't be locked anyway; don't shut the parent out.
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        return await withCheckedContinuation { cont in
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "büyüklerin bölümünü açmak için") { ok, _ in
                cont.resume(returning: ok)
            }
        }
    }
}
