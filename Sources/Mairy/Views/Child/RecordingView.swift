import SwiftUI

/// "SENİ DİNLİYORUM": recording, with a ring that follows her voice.
struct RecordingView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var spin = false
    @State private var pulse = false

    private var paused: Bool { app.recorder.state == .paused }
    private var warning: Bool { app.recorder.phase != .normal }
    private var elapsedLabel: String { Int(app.recorder.elapsed * 1000).clock }

    var body: some View {
        VStack(spacing: 0) {
            TopBar {
                Button { app.cancelTake() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
                        Text(Theme.label("Vazgeç")).font(Theme.sans(13, weight: .heavy)).tracking(1.6)
                    }
                    .foregroundStyle(Theme.muted)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } trailing: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(warning ? Theme.ochre : Theme.clay)
                        .frame(width: 8, height: 8)
                        .opacity(paused ? 0.4 : (pulse ? 0.35 : 1))
                    Text(paused ? "Mikrofon duraklatıldı · \(elapsedLabel)" : "Mikrofon açık · \(elapsedLabel)")
                        .font(Theme.sans(13, weight: .bold))
                        .foregroundStyle(warning ? Theme.tagInk : Theme.muted)
                        .monospacedDigit()
                    if warning {
                        Text("Az kaldı").font(Theme.sans(13, weight: .heavy)).foregroundStyle(Theme.tagInk)
                    }
                }
            }

            VStack(spacing: 36) {
                Spacer(minLength: 0)
                Stamp(text: "Seni dinliyorum", fill: Theme.page, bordered: true, size: 17, angle: -1.5)
                ZStack {
                    Blob(seed: 0)
                        .fill(Theme.clay.opacity(0.14))
                        .scaleEffect(1 + CGFloat(app.recorder.level) * 0.10)
                        .rotationEffect(.degrees(spin ? 10 : -6))
                    Blob(seed: 1)
                        .fill(Theme.clay.opacity(0.2))
                        .padding(34)
                        .scaleEffect(0.96 + CGFloat(app.recorder.level) * 0.16)
                        .rotationEffect(.degrees(spin ? -12 : 4))
                    Circle().fill(Theme.page).padding(70)
                    Button { app.finishTake() } label: {
                        VStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 8).fill(Theme.page).frame(width: 40, height: 40)
                            Text(Theme.label("Bitir")).font(Theme.sans(15, weight: .heavy)).tracking(2.4).foregroundStyle(Theme.page)
                        }
                    }
                    .buttonStyle(RoundButtonStyle(fill: Theme.clay, shadow: Theme.clayDeep, size: 150))
                    .accessibilityLabel("Bitir: kaydı durdur")
                }
                .frame(width: 360, height: 360)
                .animation(.easeOut(duration: 0.12), value: app.recorder.level)

                Button { app.recorder.togglePause() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: paused ? "play.fill" : "pause.fill").font(.system(size: 15))
                        Text(Theme.label(paused ? "Devam" : "Bekle")).font(Theme.sans(14, weight: .heavy)).tracking(2)
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 52)
                    .background(Capsule().fill(Theme.page))
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1.5))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 40)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.space], phases: .down) { _ in app.finishTake(); return .handled }
        .onAppear {
            focused = true
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { spin = true }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// A soft, slightly uneven circle.
struct Blob: Shape {
    var seed: Int

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        let n = 120
        for i in 0...n {
            let a = Double(i) / Double(n) * 2 * .pi
            let wobble = 1 + 0.035 * sin(3 * a + Double(seed) * 1.7) + 0.025 * sin(5 * a + Double(seed))
            let pt = CGPoint(x: c.x + CGFloat(cos(a) * wobble) * r * 0.97, y: c.y + CGFloat(sin(a) * wobble) * r * 0.97)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}
