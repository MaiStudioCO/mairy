import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Pictures a parent adds (a photo, a scan of her drawing) are re-encoded as a plain JPEG:
/// at most 2400 px on the longest side, turned upright, and with no location or camera metadata.
enum PictureImporter {
    static let maxSide = 2400
    static let quality = 0.85

    enum Failure: LocalizedError {
        case notAnImage, cantWrite
        var errorDescription: String? {
            switch self {
            case .notAnImage: return "Bu dosya bir resim olarak açılamadı."
            case .cantWrite: return "Resim kaydedilemedi."
            }
        }
    }

    static func importImage(at source: URL, to dest: URL) throws {
        guard let src = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(src) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            throw Failure.notAnImage
        }
        let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        let h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        guard w > 0, h > 0 else { throw Failure.notAnImage }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,   // applies the EXIF orientation
            kCGImageSourceThumbnailMaxPixelSize: min(maxSide, max(w, h)),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) else {
            throw Failure.notAnImage
        }
        let tmp = dest.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).jpg")
        guard let out = CGImageDestinationCreateWithURL(tmp as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Failure.cantWrite
        }
        // Only the compression setting: no EXIF, GPS, TIFF or maker data is carried over.
        CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(out) else {
            try? FileManager.default.removeItem(at: tmp)
            throw Failure.cantWrite
        }
        if FileManager.default.fileExists(atPath: dest.path) {
            _ = try FileManager.default.replaceItemAt(dest, withItemAt: tmp)
        } else {
            try FileManager.default.moveItem(at: tmp, to: dest)
        }
    }
}

extension DiaryStore {
    /// Sets (or replaces) a page's picture.
    func setPicture(from source: URL, on date: String) throws {
        try FileManager.default.createDirectory(at: folder(for: date), withIntermediateDirectories: true)
        try PictureImporter.importImage(at: source, to: url("resim.jpg", on: date))
        update(date) { $0.picture = PictureRef(file: "resim.jpg", addedAt: Date()) }
    }

    func removePicture(on date: String) throws {
        guard let file = pages[date]?.picture?.file else { return }
        let u = url(file, on: date)
        if FileManager.default.fileExists(atPath: u.path) { try FileManager.default.removeItem(at: u) }
        update(date) { $0.picture = nil }
    }
}
