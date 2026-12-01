import Foundation

/// Downloads a Whisper Core ML model (and its tokenizer) from Hugging Face into a folder.
/// Each file is fetched with a stall timeout and retries; files already on disk are kept,
/// so an interrupted download resumes where it stopped.
enum ModelDownloader {
    struct RemoteFile: Decodable {
        let type: String
        let path: String
        let size: Int64?
    }

    static let modelRepo = "argmaxinc/whisperkit-coreml"
    static let completeMarker = ".mairy-complete"

    /// - Parameters:
    ///   - variant: folder in the model repo, e.g. "openai_whisper-small_216MB"
    ///   - tokenizerRepo: e.g. "openai/whisper-small"
    ///   - dest: final folder; files land in `dest` with the model's own layout plus tokenizer.json
    static func download(variant: String, tokenizerRepo: String, to dest: URL,
                         progress: @escaping @Sendable (Double) -> Void) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)

        let listURL = URL(string: "https://huggingface.co/api/models/\(modelRepo)/tree/main/\(variant)?recursive=true")!
        let (data, resp) = try await URLSession.shared.data(for: request(listURL))
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let files = try JSONDecoder().decode([RemoteFile].self, from: data).filter { $0.type == "file" }
        guard !files.isEmpty else { throw URLError(.fileDoesNotExist) }

        var jobs: [(url: URL, local: URL, size: Int64)] = files.map { f in
            let rel = String(f.path.dropFirst(variant.count + 1))
            return (URL(string: "https://huggingface.co/\(modelRepo)/resolve/main/\(f.path)")!,
                    dest.appendingPathComponent(rel), f.size ?? 0)
        }
        for name in ["tokenizer.json", "tokenizer_config.json"] {
            jobs.append((URL(string: "https://huggingface.co/\(tokenizerRepo)/resolve/main/\(name)")!,
                         dest.appendingPathComponent(name), 0))
        }

        let total = max(1, jobs.reduce(Int64(0)) { $0 + $1.size })
        var done: Int64 = 0
        for job in jobs {
            try Task.checkCancellation()
            if let existing = try? job.local.resourceValues(forKeys: [.fileSizeKey]).fileSize,
               job.size > 0 ? Int64(existing) == job.size : existing > 0 {
                done += job.size
                progress(Double(done) / Double(total))
                continue
            }
            try fm.createDirectory(at: job.local.deletingLastPathComponent(), withIntermediateDirectories: true)
            let base = done
            try await fetch(job.url, to: job.local) { written in
                progress(min(1, Double(base + written) / Double(total)))
            }
            done += job.size
        }
        try Data().write(to: dest.appendingPathComponent(completeMarker))
        progress(1)
    }

    /// One file (e.g. a GGUF), kept if it's already there with the expected size.
    static func downloadFile(_ url: URL, size: Int64, to dest: URL,
                             progress: @escaping @Sendable (Double) -> Void) async throws {
        let fm = FileManager.default
        if let existing = try? dest.resourceValues(forKeys: [.fileSizeKey]).fileSize, Int64(existing) == size {
            progress(1)
            return
        }
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try await fetch(url, to: dest) { written in progress(min(1, Double(written) / Double(max(1, size)))) }
        let got = (try? dest.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        guard got == size else {
            try? fm.removeItem(at: dest)
            throw URLError(.cannotDecodeContentData)
        }
        progress(1)
    }

    private static func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url)
        r.setValue("Mairy", forHTTPHeaderField: "User-Agent")
        r.timeoutInterval = 60
        return r
    }

    /// One file, with up to 5 attempts.
    private static func fetch(_ url: URL, to local: URL, written: @escaping @Sendable (Int64) -> Void) async throws {
        var lastError: Error = URLError(.unknown)
        for attempt in 0..<5 {
            try Task.checkCancellation()
            do {
                let tmp = try await FileFetch.run(request(url), progress: written)
                try? FileManager.default.removeItem(at: local)
                try FileManager.default.moveItem(at: tmp, to: local)
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                try await Task.sleep(for: .seconds(Double(2 << attempt)))
            }
        }
        throw lastError
    }
}

/// A single download task with byte progress. The session's 60 s request timeout
/// turns a stalled transfer into an error (which the caller retries).
private final class FileFetch: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private var continuation: CheckedContinuation<URL, Error>?
    private let progress: @Sendable (Int64) -> Void
    private var result: URL?

    private init(progress: @escaping @Sendable (Int64) -> Void) { self.progress = progress }

    static func run(_ request: URLRequest, progress: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        let fetch = FileFetch(progress: progress)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 60 * 60
        let session = URLSession(configuration: config, delegate: fetch, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<URL, Error>) in
                fetch.continuation = c
                session.downloadTask(with: request).resume()
            }
        } onCancel: {
            session.invalidateAndCancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        progress(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let http = downloadTask.response as? HTTPURLResponse, http.statusCode == 200 else { return }
        // The system deletes `location` when this returns, so move it somewhere we own.
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent("hibi-dl-\(UUID().uuidString)")
        if (try? FileManager.default.moveItem(at: location, to: keep)) != nil { result = keep }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            continuation?.resume(throwing: (error as? URLError)?.code == .cancelled ? CancellationError() : error)
        } else if let result {
            continuation?.resume(returning: result)
        } else {
            continuation?.resume(throwing: URLError(.badServerResponse))
        }
        continuation = nil
    }
}
