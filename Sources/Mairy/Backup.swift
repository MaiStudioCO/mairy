import Foundation
import CryptoKit
import CommonCrypto
import Security

/// An encrypted copy of the diary, saved to a folder or drive you choose.
///
/// File format (.mairybackup):
///   "MAIRYBK1" | 16-byte salt | UInt32 PBKDF2 rounds | repeated [UInt32 length | AES-GCM sealed chunk]
/// The plaintext is a zip of the Diary folder. The key comes from the backup password (PBKDF2-SHA256).
enum Backup {
    static let magic = Data("MAIRYBK1".utf8)
    static let rounds: UInt32 = 210_000
    static let chunkSize = 4 * 1024 * 1024
    static let fileExtension = "mairybackup"

    enum Failure: LocalizedError {
        case noFolder, wrongPassword, notABackup, zip(String), io(String)
        var errorDescription: String? {
            switch self {
            case .noFolder: return "Önce yedekler için bir klasör seçin."
            case .wrongPassword: return "Bu parola bu yedeği açmıyor."
            case .notABackup: return "Bu dosya bir Mairy yedeği değil."
            case .zip(let s): return "Günlük paketlenemedi: \(s)"
            case .io(let s): return s
            }
        }
    }

    // MARK: Key derivation

    static func key(password: String, salt: Data, rounds: UInt32) -> SymmetricKey {
        var derived = Data(count: 32)
        let pw = Array(password.utf8)
        _ = derived.withUnsafeMutableBytes { out in
            salt.withUnsafeBytes { s in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                     pw.map { Int8(bitPattern: $0) }, pw.count,
                                     s.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds,
                                     out.bindMemory(to: UInt8.self).baseAddress, 32)
            }
        }
        return SymmetricKey(data: derived)
    }

    // MARK: Create

    /// Zips the diary and writes an encrypted backup into `folder`. Returns the file written.
    static func create(diary: URL, folder: URL, password: String) throws -> URL {
        let fm = FileManager.default
        let stamp: String = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HHmm"
            return f.string(from: Date())
        }()
        let tmpZip = fm.temporaryDirectory.appendingPathComponent("mairy-\(UUID().uuidString).zip")
        defer { try? fm.removeItem(at: tmpZip) }
        try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", diary.path, tmpZip.path])

        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let dest = folder.appendingPathComponent("Mairy Yedek \(stamp).\(fileExtension)")
        let partial = dest.appendingPathExtension("partial")
        fm.createFile(atPath: partial.path, contents: nil)
        guard let out = try? FileHandle(forWritingTo: partial), let input = try? FileHandle(forReadingFrom: tmpZip) else {
            throw Failure.io("Yedek klasörüne yazılamadı.")
        }
        defer { try? out.close(); try? input.close() }

        var salt = Data(count: 16)
        _ = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        let key = key(password: password, salt: salt, rounds: rounds)

        out.write(magic)
        out.write(salt)
        out.write(withUnsafeBytes(of: rounds.bigEndian) { Data($0) })
        while let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty {
            let sealed = try AES.GCM.seal(chunk, using: key).combined!
            out.write(withUnsafeBytes(of: UInt32(sealed.count).bigEndian) { Data($0) })
            out.write(sealed)
        }
        try out.synchronize()
        try out.close()
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: partial, to: dest)
        prune(folder: folder, keep: 12)
        return dest
    }

    /// Keeps the newest `keep` backups in the folder.
    static func prune(folder: URL, keep: Int) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey]) else { return }
        let backups = items.filter { $0.pathExtension == fileExtension && $0.lastPathComponent.hasPrefix("Mairy Yedek") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in backups.dropFirst(keep) { try? fm.trashItem(at: old, resultingItemURL: nil) }
    }

    // MARK: Restore

    /// Decrypts a backup and returns the folder holding the restored Diary (in a temp location).
    static func open(_ file: URL, password: String) throws -> URL {
        let fm = FileManager.default
        guard let input = try? FileHandle(forReadingFrom: file) else { throw Failure.io("Yedek açılamadı.") }
        defer { try? input.close() }
        guard let head = try input.read(upToCount: magic.count), head == magic else { throw Failure.notABackup }
        guard let salt = try input.read(upToCount: 16), salt.count == 16,
              let roundsData = try input.read(upToCount: 4), roundsData.count == 4 else { throw Failure.notABackup }
        let r = roundsData.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).bigEndian }
        let key = key(password: password, salt: salt, rounds: r)

        let tmpZip = fm.temporaryDirectory.appendingPathComponent("mairy-restore-\(UUID().uuidString).zip")
        fm.createFile(atPath: tmpZip.path, contents: nil)
        defer { try? fm.removeItem(at: tmpZip) }
        let out = try FileHandle(forWritingTo: tmpZip)
        var first = true
        while let lenData = try input.read(upToCount: 4), lenData.count == 4 {
            let len = Int(lenData.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).bigEndian })
            guard let sealed = try input.read(upToCount: len), sealed.count == len else { throw Failure.notABackup }
            do {
                let box = try AES.GCM.SealedBox(combined: sealed)
                out.write(try AES.GCM.open(box, using: key))
            } catch {
                try? out.close()
                throw first ? Failure.wrongPassword : Failure.notABackup
            }
            first = false
        }
        try out.close()

        let dest = fm.temporaryDirectory.appendingPathComponent("mairy-restore-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        try run("/usr/bin/ditto", ["-x", "-k", tmpZip.path, dest.path])
        let diary = dest.appendingPathComponent("Diary", isDirectory: true)
        guard fm.fileExists(atPath: diary.path) else { throw Failure.notABackup }
        return diary
    }

    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let err = Pipe()
        p.standardError = err
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            let msg = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "exit \(p.terminationStatus)"
            throw Failure.zip(msg.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

/// The backup password lives in the login keychain so automatic backups can run.
enum BackupKeychain {
    private static let service = "Mairy backup password"
    private static let account = "backup"

    static func save(_ password: String) {
        delete()
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(password.utf8),
        ]
        SecItemAdd(q as CFDictionary, nil)
    }

    static func load() -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func delete() {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(q as CFDictionary)
    }

    static var exists: Bool {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnAttributes as String: true,
        ]
        return SecItemCopyMatching(q as CFDictionary, nil) == errSecSuccess
    }
}
