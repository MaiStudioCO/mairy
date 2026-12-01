import SwiftUI
import AppKit
import ImageIO
import AVFoundation

// MARK: Top bar

/// The 52 pt strip at the top of every screen; the window's traffic lights sit in its left 88 pt.
struct TopBar<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            leading
            Spacer()
            trailing
        }
        .frame(height: 52)
        .padding(.leading, 88)
        .padding(.trailing, 20)
    }
}

struct BookIcon: View {
    var size: CGFloat = 20
    var color: Color = Theme.muted
    var body: some View {
        Image(systemName: "book")
            .font(.system(size: size * 0.8, weight: .light))
            .foregroundStyle(color)
    }
}

struct MairyMark: View {
    var body: some View {
        HStack(spacing: 8) {
            BookIcon()
            Text("Mairy").font(Theme.serif(17)).foregroundStyle(Theme.muted)
        }
    }
}

/// The small key that opens the grown-ups' side.
struct KeyButton: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Button { Task { await app.openParent() } } label: {
            Image(systemName: "key")
                .font(.system(size: 15, weight: .light))
                .rotationEffect(.degrees(-45))
                .foregroundStyle(Theme.muted)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Büyükler")
        .accessibilityLabel("Büyükler: Touch ID ile aç")
    }
}

/// A quiet back link in capitals ("GÜNLÜĞÜM", "BUGÜNE DÖN").
struct BackLink: View {
    let title: String
    var systemImage: String = "chevron.left"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage).font(.system(size: 13, weight: .semibold))
                Text(Theme.label(title)).font(Theme.sans(13, weight: .heavy)).tracking(1.6)
            }
            .foregroundStyle(Theme.ink)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Paper

extension View {
    /// The page-on-paper card used across her side.
    func paperCard(radius: CGFloat = 14) -> some View {
        self
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.line))
            .background(
                RoundedRectangle(cornerRadius: radius)
                    .fill(Theme.page)
                    .shadow(color: Theme.ink.opacity(0.07), radius: 14, y: 10)
            )
    }
}

/// A short capital label on a slightly tilted slip of paper (ANLAT, SESİN GÜVENDE).
struct Stamp: View {
    let text: String
    var fill: Color = Theme.ochre
    var bordered = false
    var size: CGFloat = 19
    var angle: Double = -2

    var body: some View {
        Text(Theme.label(text))
            .font(Theme.sans(size, weight: .heavy))
            .tracking(size * 0.16)
            .foregroundStyle(Theme.ink)
            .padding(.vertical, 8)
            .padding(.horizontal, 22)
            .background(fill, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(bordered ? Theme.line : .clear))
            .rotationEffect(.degrees(angle))
    }
}

/// A big round button with the drawn-on-paper shadow (2–3 pt solid offset).
struct RoundButtonStyle: ButtonStyle {
    var fill: Color = Theme.leaf
    var shadow: Color = Theme.leafDeep
    var size: CGFloat = 120

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: size, height: size)
            .background(Circle().fill(fill))
            .background(Circle().fill(shadow).offset(y: configuration.isPressed ? 1 : 3))
            .offset(y: configuration.isPressed ? 2 : 0)
            .contentShape(Circle())
    }
}

/// A wide pill button with a capital label (BİTTİ, BİR ŞEY DAHA, SAYFAMI AÇ).
struct PillButtonStyle: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.sans(17, weight: .heavy))
            .tracking(2.7)
            .foregroundStyle(filled ? Theme.page : Theme.ink)
            .padding(.horizontal, 32)
            .frame(minWidth: 200, minHeight: 64)
            .background(Capsule().fill(filled ? Theme.leaf : .clear))
            .overlay(Capsule().strokeBorder(filled ? .clear : Theme.leaf, lineWidth: 2))
            .background(Capsule().fill(filled ? Theme.leafDeep : .clear).offset(y: configuration.isPressed ? 1 : 3))
            .offset(y: configuration.isPressed ? 2 : 0)
            .contentShape(Capsule())
    }
}

// MARK: Drawings and pictures

struct ArtImage: View {
    let name: String
    var body: some View {
        if let img = Art.image(name) {
            Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        }
    }
}

/// Paper with a dashed edge and a small drawing, where a page has no picture yet.
struct PicturePlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Theme.paper)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            .overlay(ArtImage(name: "spot-empty-diary").frame(maxWidth: 140).padding(24))
            .aspectRatio(4.0 / 3.0, contentMode: .fit)
    }
}

/// A page's picture (cropped to 4:3), or the placeholder.
struct PagePicture: View {
    @Environment(AppModel.self) private var app
    let page: Page
    var maxPixel: Int = 1600
    var radius: CGFloat = 6

    var body: some View {
        if let pic = page.picture,
           let img = Thumbs.image(app.store.url(pic.file, on: page.date), maxPixel: maxPixel, stamp: pic.addedAt) {
            Color.clear
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .overlay(Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fill))
                .clipShape(RoundedRectangle(cornerRadius: radius))
                .accessibilityLabel("Sayfanın resmi")
        } else {
            PicturePlaceholder()
        }
    }
}

/// Downscaled pictures, cached by file and change date.
enum Thumbs {
    /// Bounded: old pictures are dropped when memory is needed (about 300 MB of decoded images at most).
    @MainActor private static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.totalCostLimit = 300 * 1024 * 1024
        return c
    }()

    @MainActor
    static func image(_ url: URL, maxPixel: Int, stamp: Date) -> NSImage? {
        let key = "\(url.path)|\(maxPixel)|\(stamp.timeIntervalSince1970)" as NSString
        if let i = cache.object(forKey: key) { return i }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixel,
              ] as CFDictionary) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(img, forKey: key, cost: cg.width * cg.height * 4)
        return img
    }
}

// MARK: Voice

/// Loudness bars; bars before `progress` are drawn in `played`.
struct Waveform: View {
    let levels: [Float]
    var count = 48
    var progress: Double = 0
    var played: Color = Theme.leaf
    var rest: Color = Theme.sage
    var spacing: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            let bars = levels.bars(count)
            HStack(alignment: .center, spacing: spacing) {
                ForEach(bars.indices, id: \.self) { i in
                    let on = Double(i) / Double(max(1, count)) < progress
                    RoundedRectangle(cornerRadius: 2)
                        .fill(on ? played : rest.opacity(0.8))
                        .frame(height: max(4, geo.size.height * CGFloat(0.15 + 0.85 * bars[i])))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

extension Int {
    /// Milliseconds as "1:12".
    var clock: String {
        let s = Int((Double(self) / 1000).rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

extension Page {
    /// All takes' loudness, in order, for one waveform.
    var allLevels: [Float] { recordings.sorted { $0.seq < $1.seq }.flatMap(\.levels) }
    var minutesLabel: String {
        let m = Int((Double(totalDurationMs) / 60_000).rounded(.up))
        return "\(recordings.count) kayıt · \(max(1, m)) dakika"
    }
}

extension AppModel {
    func audioURLs(_ page: Page) -> [URL] {
        page.recordings.sorted { $0.seq < $1.seq }.map { store.url($0.file, on: page.date) }
    }
}

/// Reads "Bugün neler oldu?" aloud with a Turkish system voice, if this Mac has one.
@MainActor
enum Speaker {
    private static let synth = AVSpeechSynthesizer()
    static var hasTurkishVoice: Bool { AVSpeechSynthesisVoice.speechVoices().contains { $0.language.hasPrefix("tr") } }

    static func say(_ text: String) {
        guard let voice = AVSpeechSynthesisVoice(language: "tr-TR") else { return }
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = voice
        u.rate = 0.42
        synth.speak(u)
    }
}
