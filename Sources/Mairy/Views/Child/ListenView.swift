import SwiftUI

/// "Kendini dinle": she can hear the take back, then BİTTİ or BİR ŞEY DAHA.
struct ListenView: View {
    @Environment(AppModel.self) private var app
    let date: String
    let id: UUID
    @State private var confirmDelete = false

    private var take: Recording? { app.store.pages[date]?.recordings.first { $0.id == id } }
    private var key: String { id.uuidString }

    var body: some View {
        VStack(spacing: 0) {
            TopBar { MairyMark() } trailing: {
                Button { confirmDelete = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "trash").font(.system(size: 13))
                        Text("Bu kaydı sil").font(Theme.sans(13, weight: .bold))
                    }
                    .foregroundStyle(Theme.muted)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            VStack(spacing: 40) {
                VStack(spacing: 8) {
                    Text("Kendini dinle").font(Theme.serif(40))
                    Text("İstersen dinle, istersen hemen bitir.")
                        .font(Theme.sans(14, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
                HStack(spacing: 28) {
                    Button {
                        guard let take else { return }
                        app.player.toggle(key, urls: [app.store.url(take.file, on: date)])
                    } label: {
                        Image(systemName: app.player.isPlaying(key) ? "pause.fill" : "play.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(Theme.page)
                    }
                    .buttonStyle(RoundButtonStyle(size: 104))
                    .accessibilityLabel(app.player.isPlaying(key) ? "Durdur" : "Kaydı çal")
                    Waveform(levels: take?.levels ?? [], count: 48,
                             progress: app.player.playingKey == key ? app.player.progress : 0)
                        .frame(height: 96)
                    Text((take?.durationMs ?? 0).clock)
                        .font(Theme.sans(14, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .monospacedDigit()
                }
                HStack(spacing: 20) {
                    Button { app.player.stop(); app.child = .saved(date: date) } label: {
                        Label { Text(Theme.label("Bitti")) } icon: { Image(systemName: "checkmark").fontWeight(.bold) }
                    }
                    .buttonStyle(PillButtonStyle())
                    Button { Task { await app.startTake() } } label: {
                        Label { Text(Theme.label("Bir şey daha")) } icon: { Image(systemName: "mic").foregroundStyle(Theme.leaf) }
                    }
                    .buttonStyle(PillButtonStyle(filled: false))
                }
            }
            .padding(EdgeInsets(top: 56, leading: 56, bottom: 48, trailing: 56))
            .frame(maxWidth: 860)
            .paperCard()
            .padding(.horizontal, 40)
            .padding(.bottom, 48)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .confirmationDialog("Bu kayıt silinsin mi?", isPresented: $confirmDelete) {
            Button("Sil", role: .destructive) { app.trashFromListen(date: date, id: id) }
            Button("Vazgeç", role: .cancel) {}
        }
    }
}
