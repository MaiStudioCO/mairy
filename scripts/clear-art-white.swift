// Turns the white paper around the gouache drawings in Resources/Art transparent ("colour to alpha"),
// so they sit on the app's own paper colour. Run once after adding art: swift scripts/clear-art-white.swift
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let dir = root.appendingPathComponent("Resources/Art")
for url in try! FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) where url.pathExtension == "png" {
    guard let src = NSImage(contentsOf: url), let cg = src.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
    let w = cg.width, h = cg.height
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    let p = ctx.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
    for i in stride(from: 0, to: w * h * 4, by: 4) {
        let a0 = Double(p[i + 3]) / 255
        guard a0 > 0 else { continue }
        // un-premultiply
        var c = [Double(p[i]), Double(p[i + 1]), Double(p[i + 2])].map { $0 / 255 / a0 }
        // colour-to-alpha against white
        let alpha = max(1 - c.min()!, 0) // how far from white
        let a = min(1, alpha * 1.15) * a0
        if a < 0.004 { p[i] = 0; p[i + 1] = 0; p[i + 2] = 0; p[i + 3] = 0; continue }
        c = c.map { (($0 - 1) / max(a / a0, 0.0001)) + 1 }.map { min(1, max(0, $0)) }
        p[i] = UInt8(c[0] * a * 255); p[i + 1] = UInt8(c[1] * a * 255); p[i + 2] = UInt8(c[2] * a * 255); p[i + 3] = UInt8(a * 255)
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
    print("✓", url.lastPathComponent)
}
