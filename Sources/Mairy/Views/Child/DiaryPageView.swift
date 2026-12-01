import SwiftUI

/// One day as a book spread: the picture on the left; date, title, her voice and her words on the right.
struct DiaryPageView: View {
    @Environment(AppModel.self) private var app
    let date: String
    @FocusState private var focused: Bool

    private var pages: [Page] { app.store.childPages }
    private var index: Int? { pages.firstIndex { $0.date == date } }
    /// Older day (pages are newest first).
    private var previous: String? { index.flatMap { $0 + 1 < pages.count ? pages[$0 + 1].date : nil } }
    private var next: String? { index.flatMap { $0 > 0 ? pages[$0 - 1].date : nil } }

    var body: some View {
        VStack(spacing: 0) {
            TopBar {
                Button { app.player.stop(); app.child = .library } label: {
                    HStack(spacing: 8) {
                        BookIcon(size: 20, color: Theme.ink)
                        Text(Theme.label("Günlüğüm")).font(Theme.sans(13, weight: .heavy)).tracking(1.6)
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } trailing: { KeyButton() }

            HStack(spacing: 20) {
                arrow("chevron.left", to: previous, label: "Önceki gün")
                if let page = app.store.pages[date] {
                    spread(page)
                        .id(date)
                        .transition(.opacity)
                } else {
                    Spacer()
                }
                arrow("chevron.right", to: next, label: "Sonraki gün")
            }
            .padding(EdgeInsets(top: 4, leading: 24, bottom: 40, trailing: 24))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.35), value: date)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.leftArrow) { go(previous) }
        .onKeyPress(.rightArrow) { go(next) }
        .onAppear { focused = true }
    }

    private func go(_ target: String?) -> KeyPress.Result {
        guard let target else { return .ignored }
        app.openPage(target)
        return .handled
    }

    private func arrow(_ symbol: String, to target: String?, label: String) -> some View {
        Button { _ = go(target) } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Theme.page))
                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(target == nil ? 0.3 : 1)
        .disabled(target == nil)
        .accessibilityLabel(label)
    }

    private func spread(_ page: Page) -> some View {
        HStack(spacing: 0) {
            PagePicture(page: page)
                .padding(36)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(Theme.line).frame(width: 1)
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(DayKey.dayMonth(page.date)).font(Theme.serif(20, italic: true))
                    Text(subtitle(page)).font(Theme.sans(14, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                Text(page.displayTitle)
                    .font(Theme.serif(44))
                    .lineSpacing(-4)
                    .fixedSize(horizontal: false, vertical: true)
                if !page.recordings.isEmpty { voice(page) }
                if app.canTellMore(on: page.date) {
                    Button { Task { await app.startTake() } } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "mic").font(.system(size: 17)).foregroundStyle(Theme.leaf)
                            Text(Theme.label("Bir şey daha anlat")).font(Theme.sans(14, weight: .heavy)).tracking(2)
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 52)
                        .overlay(Capsule().strokeBorder(Theme.leaf, lineWidth: 2))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                ScrollView {
                    Text(page.childText)
                        .font(Theme.serif(21))
                        .lineSpacing(9)
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .scrollIndicators(.never)
            }
            .padding(EdgeInsets(top: 48, leading: 48, bottom: 40, trailing: 48))
            .frame(maxWidth: 460, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: 1060, maxHeight: 640)
        .paperCard()
    }

    private func subtitle(_ page: Page) -> String {
        if let age = app.age(on: page.date) { return "\(DayKey.weekday(page.date)) · \(age) yaşında" }
        return DayKey.weekday(page.date)
    }

    private func voice(_ page: Page) -> some View {
        HStack(spacing: 16) {
            Button { app.player.toggle(page.date, urls: app.audioURLs(page)) } label: {
                Image(systemName: app.player.isPlaying(page.date) ? "pause.fill" : "play.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.page)
            }
            .buttonStyle(RoundButtonStyle(size: 60))
            .accessibilityLabel(app.player.isPlaying(page.date) ? "Durdur" : "Sesimi dinle")
            Waveform(levels: page.allLevels, count: 36,
                     progress: app.player.playingKey == page.date ? app.player.progress : 0,
                     rest: Theme.sage, spacing: 3)
                .frame(height: 40)
            Text(page.totalDurationMs.clock)
                .font(Theme.sans(13, weight: .bold))
                .foregroundStyle(Theme.muted)
                .monospacedDigit()
        }
        .padding(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 18))
        .background(Capsule().fill(Theme.paper))
    }
}
