import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import Mairy

@MainActor
final class PictureTests: StoreTestCase {
    /// A plain image written with the given type and metadata.
    func makeImage(width: Int, height: Int, type: UTType, properties: [CFString: Any] = [:]) throws -> URL {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.8, green: 0.6, blue: 0.3, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let url = root.appendingPathComponent("source-\(UUID().uuidString).\(type.preferredFilenameExtension ?? "img")")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw XCTSkip("Can't write \(type.identifier) here")
        }
        CGImageDestinationAddImage(dest, ctx.makeImage()!, properties as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw XCTSkip("Can't write \(type.identifier) here") }
        return url
    }

    func props(_ url: URL) -> [CFString: Any] {
        let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
        return CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as! [CFString: Any]
    }

    func testImportStripsGPSAndDownscales() throws {
        let source = try makeImage(width: 6000, height: 4000, type: .jpeg, properties: [
            kCGImagePropertyOrientation: 6, // rotated: shown upright as 4000 wide × 6000 tall
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 41.0, kCGImagePropertyGPSLatitudeRef: "N"],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "fictional"],
        ])
        XCTAssertNotNil(props(source)[kCGImagePropertyGPSDictionary], "fixture carries GPS")
        let out = root.appendingPathComponent("resim.jpg")
        try PictureImporter.importImage(at: source, to: out)
        let p = props(out)
        let w = p[kCGImagePropertyPixelWidth] as! Int, h = p[kCGImagePropertyPixelHeight] as! Int
        XCTAssertEqual(max(w, h), 2400)
        XCTAssertLessThan(w, h, "rotation applied")
        XCTAssertNil(p[kCGImagePropertyGPSDictionary])
        XCTAssertNil((p[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifUserComment])
        XCTAssertTrue([nil, 1].contains(p[kCGImagePropertyOrientation] as? Int))
    }

    func testSmallImageIsNotEnlarged() throws {
        let source = try makeImage(width: 800, height: 600, type: .png)
        let out = root.appendingPathComponent("resim.jpg")
        try PictureImporter.importImage(at: source, to: out)
        XCTAssertEqual(props(out)[kCGImagePropertyPixelWidth] as? Int, 800)
    }

    func testImportHEIC() throws {
        let source = try makeImage(width: 1200, height: 900, type: .heic)
        let out = root.appendingPathComponent("resim.jpg")
        try PictureImporter.importImage(at: source, to: out)
        let src = CGImageSourceCreateWithURL(out as CFURL, nil)!
        XCTAssertEqual(CGImageSourceGetType(src) as String?, UTType.jpeg.identifier)
    }

    func testNotAnImageThrows() throws {
        let bogus = root.appendingPathComponent("notes.txt")
        try Data("hello".utf8).write(to: bogus)
        XCTAssertThrowsError(try PictureImporter.importImage(at: bogus, to: root.appendingPathComponent("x.jpg")))
    }

    func testSetPictureReplaces() throws {
        let a = try makeImage(width: 400, height: 300, type: .png)
        let b = try makeImage(width: 300, height: 400, type: .png)
        try store.setPicture(from: a, on: "2026-11-28")
        try store.setPicture(from: b, on: "2026-11-28")
        let files = try FileManager.default.contentsOfDirectory(atPath: store.folder(for: "2026-11-28").path)
        XCTAssertEqual(files.filter { $0.hasPrefix("resim") }, ["resim.jpg"])
        XCTAssertEqual(store.pages["2026-11-28"]?.picture?.file, "resim.jpg")
        XCTAssertEqual(props(store.url("resim.jpg", on: "2026-11-28"))[kCGImagePropertyPixelWidth] as? Int, 300)
        try store.removePicture(on: "2026-11-28")
        XCTAssertNil(store.pages["2026-11-28"]?.picture)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url("resim.jpg", on: "2026-11-28").path))
    }
}
