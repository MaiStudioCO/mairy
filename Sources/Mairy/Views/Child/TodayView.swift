import SwiftUI

/// "Bugün": the screen Mairy opens to. One obvious thing to do: ANLAT.
struct TodayView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var breathe = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar { MairyMark() } trailing: { KeyButton() }
            HStack(spacing: 0) {
                left
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(52)
                Rectangle().fill(Theme.line).frame(width: 1)
                right
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(52)
            }
            .frame(maxWidth: 1080, maxHeight: 640)
            .paperCard()
            .padding(.horizontal, 40)
            .padding(.top, 8)
            .padding(.bottom, 48)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.space], phases: .down) { _ in
            Task { await app.startTake() }
            return .handled
        }
        .onAppear { focused = true }
    }

    private var dateLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(DayKey.dayMonth(app.todayKey)).font(Theme.serif(22, italic: true))
            Text(DayKey.weekday(app.todayKey)).font(Theme.sans(14, weight: .semibold)).foregroundStyle(Theme.muted)
        }
    }

    // MARK: Left page

    @ViewBuilder
    private var left: some View {
        if let page = app.todayPage {
            VStack(alignment: .leading, spacing: 28) {
                dateLine
                Button { app.openPage(page.date) } label: {
                    VStack(alignment: .leading, spacing: 14) {
                        PagePicture(page: page, maxPixel: 900)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(page.displayTitle).font(Theme.serif(26)).lineLimit(2)
                            Text(page.minutesLabel).font(Theme.sans(13, weight: .bold)).foregroundStyle(Theme.muted)
                        }
                        .padding(.horizontal, 6)
                    }
                    .padding(EdgeInsets(top: 14, leading: 14, bottom: 20, trailing: 14))
                    .background(Theme.paper, in: RoundedRectangle(cornerRadius: 10))
                    .shadow(color: Theme.line, radius: 0, y: 1)
                    .rotationEffect(.degrees(-1.2))
                    .frame(maxWidth: 420)
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
                Text("Bugünün sayfası hazır.")
                    .font(Theme.serif(44))
                    .lineSpacing(-4)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                dateLine
                ArtImage(name: "today-hero")
                    .frame(maxWidth: 360)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 28)
                    .padding(.trailing, -52)
                Spacer(minLength: 16)
                HStack(alignment: .bottom, spacing: 18) {
                    Text("Bugün neler oldu?")
                        .font(Theme.serif(64))
                        .lineSpacing(-8)
                        .frame(maxWidth: 360, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if Speaker.hasTurkishVoice {
                        Button { Speaker.say("Bugün neler oldu?") } label: {
                            Image(systemName: "speaker.wave.2")
                                .font(.system(size: 20, weight: .light))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 56, height: 56)
                                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1.5))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Soruyu sesli dinle")
                        .padding(.bottom, 10)
                    }
                }
            }
        }
    }

    // MARK: Right page

    @ViewBuilder
    private var right: some View {
        if app.micDenied {
            VStack(spacing: 20) {
                ArtImage(name: "spot-microphone").frame(maxWidth: 180)
                Text("Mikrofona izin gerekli.\nBir büyüğe söyle.")
                    .font(Theme.serif(26))
                    .multilineTextAlignment(.center)
                Button("Sistem Ayarları’nı aç") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                }
                .font(Theme.sans(13, weight: .bold))
                .buttonStyle(.link)
                .foregroundStyle(Theme.leaf)
            }
        } else if app.todayPage != nil {
            VStack(spacing: 44) {
                Spacer(minLength: 0)
                Button {
                    if let p = app.todayPage {
                        app.openPage(p.date)
                        app.player.toggle(p.date, urls: app.audioURLs(p))
                    }
                } label: {
                    VStack(spacing: 16) {
                        Image(systemName: "play.fill").font(.system(size: 44)).foregroundStyle(Theme.page)
                            .frame(width: 120, height: 120)
                            .background(Circle().fill(Theme.leaf))
                            .background(Circle().fill(Theme.leafDeep).offset(y: 3))
                        Text(Theme.label("Bugünümü dinle")).font(Theme.sans(16, weight: .heavy)).tracking(2.2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Rectangle().fill(Theme.line).frame(width: 64, height: 1)
                Button { Task { await app.startTake() } } label: {
                    VStack(spacing: 14) {
                        Image(systemName: "mic").font(.system(size: 32, weight: .regular)).foregroundStyle(Theme.leaf)
                            .frame(width: 84, height: 84)
                            .background(Circle().fill(Theme.page))
                            .overlay(Circle().strokeBorder(Theme.leaf, lineWidth: 2))
                        Text(Theme.label("Bir şey daha anlat")).font(Theme.sans(15, weight: .heavy)).tracking(2.1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
                diaryLink
            }
        } else {
            VStack(spacing: 18) {
                Spacer(minLength: 0)
                ZStack {
                    Circle().fill(Theme.sage).opacity(breathe ? 0.8 : 0.45)
                        .scaleEffect(breathe ? 1.07 : 1)
                    Circle().fill(Theme.page).padding(26)
                    Circle().strokeBorder(Theme.sage, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])).padding(36)
                    Button { Task { await app.startTake() } } label: {
                        Image(systemName: "mic").font(.system(size: 50, weight: .light)).foregroundStyle(Theme.page)
                    }
                    .buttonStyle(RoundButtonStyle(size: 128))
                    .accessibilityLabel("Anlat: kaydı başlat")
                }
                .frame(width: 248, height: 248)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { breathe = true }
                }
                Stamp(text: "Anlat")
                Text("ya da boşluk tuşuna bas")
                    .font(Theme.sans(13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                diaryLink
            }
        }
    }

    private var diaryLink: some View {
        Button { app.child = .library } label: {
            HStack(spacing: 10) {
                BookIcon(size: 26, color: Theme.ink)
                Text(Theme.label("Günlüğüm"))
                    .font(Theme.sans(15, weight: .heavy))
                    .tracking(2.1)
                    .padding(.bottom, 2)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: 1.5) }
            }
            .foregroundStyle(Theme.ink)
            .frame(minHeight: 56)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
