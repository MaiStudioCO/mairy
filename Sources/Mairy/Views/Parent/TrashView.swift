import SwiftUI

/// "Silinenler": takes moved aside — by her (VAZGEÇ, "Bu kaydı sil") or by a grown-up. Restore or delete for good.
struct TrashView: View {
    @Environment(AppModel.self) private var app
    @State private var purging: TrashedTake?
    @State private var purgeAll = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Silinenler").font(Theme.serif(34))
                    Spacer()
                    if !app.store.trash.isEmpty {
                        Button("Tümünü kalıcı olarak sil…") { purgeAll = true }
                            .buttonStyle(OutlineButtonStyle(tint: Theme.danger, border: Color(hex: 0xE3C3B8)))
                    }
                }
                Text("Onun sildiği ya da vazgeçtiği kayıtlar burada durur. Geri alınca kendi gününe döner.")
                    .font(Theme.sans(14)).foregroundStyle(Theme.muted)
                if app.store.trash.isEmpty {
                    Text("Silinen kayıt yok.").font(Theme.serif(18, italic: true)).foregroundStyle(Theme.muted).padding(.top, 16)
                }
                ForEach(app.store.trash) { item in row(item) }
            }
            .padding(EdgeInsets(top: 56, leading: 48, bottom: 48, trailing: 48))
            .frame(maxWidth: 900, alignment: .leading)
        }
        .confirmationDialog("Bu kayıt kalıcı olarak silinsin mi?", isPresented: Binding(get: { purging != nil }, set: { if !$0 { purging = nil } })) {
            Button("Kalıcı olarak sil", role: .destructive) {
                if let p = purging { try? app.store.purge(p.id) }
                purging = nil
            }
            Button("Vazgeç", role: .cancel) { purging = nil }
        } message: { Text("Geri alınamaz.") }
        .confirmationDialog("Silinenlerin hepsi kalıcı olarak silinsin mi?", isPresented: $purgeAll) {
            Button("Hepsini sil", role: .destructive) {
                for t in app.store.trash { try? app.store.purge(t.id) }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("Geri alınamaz.") }
    }

    private func row(_ item: TrashedTake) -> some View {
        let key = item.id.uuidString
        let url = app.store.trashFolder(item.id).appendingPathComponent(item.recording.file)
        return HStack(spacing: 14) {
            Button { app.player.toggle(key, urls: [url]) } label: {
                Image(systemName: app.player.isPlaying(key) ? "pause.fill" : "play.fill")
                    .font(.system(size: 14)).foregroundStyle(Theme.page)
                    .frame(width: 36, height: 36).background(Circle().fill(Theme.leaf)).contentShape(Circle())
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(DayKey.dayMonth(item.fromDate)) · \(item.recording.seq). kayıt")
                    .font(Theme.serif(17, italic: true))
                Text("\(item.recording.durationMs.clock) · \(DayKey.time(item.recording.recordedAt))")
                    .font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Button("Geri al") {
                do { try app.store.restore(item.id) } catch { app.message = error.localizedDescription }
            }
            .buttonStyle(InkButtonStyle())
            Button("Kalıcı olarak sil…") { purging = item }
                .buttonStyle(OutlineButtonStyle(tint: Theme.danger, border: Color(hex: 0xE3C3B8)))
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}
