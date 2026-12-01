import SwiftUI
import UniformTypeIdentifiers

/// One page, for the grown-ups: title, picture, her takes and their words, correction, note.
struct PageEditorView: View {
    @Environment(AppModel.self) private var app
    let date: String
    @State private var dropTargeted = false
    @State private var confirmRemovePicture = false
    @State private var confirmDelete = false
    @State private var moving = false
    @State private var moveTo = Date()
    @State private var moveError: String?

    private var page: Page { app.store.pages[date] ?? Page(date: date) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    Button { app.parent = .pages } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
                            Text("Sayfalar").font(Theme.sans(13, weight: .bold))
                        }
                        .foregroundStyle(Theme.muted)
                        .frame(minHeight: 36)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button { app.showToChild(date) } label: {
                        Label("Onun gördüğü gibi", systemImage: "eye")
                    }
                    .buttonStyle(OutlineButtonStyle())
                }
                HStack(alignment: .top, spacing: 36) {
                    leftColumn.frame(minWidth: 320, maxWidth: .infinity)
                    rightColumn.frame(minWidth: 360, maxWidth: .infinity)
                        .layoutPriority(1.2)
                }
            }
            .padding(EdgeInsets(top: 24, leading: 44, bottom: 40, trailing: 44))
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .sheet(isPresented: $moving) { moveSheet }
        .confirmationDialog("Resim kaldırılsın mı?", isPresented: $confirmRemovePicture) {
            Button("Kaldır", role: .destructive) { try? app.store.removePicture(on: date) }
            Button("Vazgeç", role: .cancel) {}
        }
        .confirmationDialog("Sayfa silinsin mi?", isPresented: $confirmDelete) {
            Button("Sil", role: .destructive) {
                do { try app.store.deletePage(date); app.parent = .pages } catch { app.message = error.localizedDescription }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Bu sayfa ve kayıtları Çöp Sepeti’ne taşınacak.")
        }
    }

    // MARK: Left: date, title, picture

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(DayKey.longTurkish(date)).font(Theme.serif(22, italic: true)).lineLimit(1).fixedSize()
                Text(DayKey.weekday(date)).font(Theme.sans(13, weight: .semibold)).foregroundStyle(Theme.muted)
                Spacer()
                Button("Tarihi değiştir") {
                    moveTo = DayKey.date(from: date) ?? Date()
                    moveError = nil
                    moving = true
                }
                .buttonStyle(.plain)
                .font(Theme.sans(13, weight: .bold))
                .foregroundStyle(Theme.leaf)
            }
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Başlık")
                TextField(DayKey.dayMonth(date), text: Binding(
                    get: { page.title },
                    set: { v in app.store.update(date) { $0.title = v } }))
                    .font(Theme.serif(24))
                    .paperField()
            }
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Resim")
                pictureWell
                Text("Bir fotoğrafı ya da çiziminin taramasını buraya sürükle. Konum bilgisi silinir.")
                    .font(Theme.sans(12))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var pictureWell: some View {
        ZStack(alignment: .bottomLeading) {
            if page.picture != nil {
                PagePicture(page: page, maxPixel: 1200, radius: 10)
                HStack(spacing: 8) {
                    Button("Değiştir…") { app.choosePicture(for: date) }
                    Button("Kaldır") { confirmRemovePicture = true }
                }
                .buttonStyle(OutlineButtonStyle(border: .clear))
                .padding(12)
            } else {
                Button { app.choosePicture(for: date) } label: {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.badge.plus").font(.system(size: 30, weight: .light))
                        Text("Resim seç ya da buraya sürükle").font(Theme.sans(14, weight: .bold))
                    }
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(4.0 / 3.0, contentMode: .fit)
                    .background(Theme.paper, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(dropTargeted ? Theme.leaf : Theme.line,
                          style: StrokeStyle(lineWidth: dropTargeted ? 2 : 1, dash: page.picture == nil ? [6, 4] : [])))
        .onDrop(of: [.fileURL, .image], isTargeted: $dropTargeted) { providers in
            handleDrop(providers)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in app.setPicture(url, on: date) }
            }
            return true
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data else { return }
                let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mairy-drop-\(UUID().uuidString)")
                guard (try? data.write(to: tmp)) != nil else { return }
                Task { @MainActor in
                    app.setPicture(tmp, on: date)
                    try? FileManager.default.removeItem(at: tmp)
                }
            }
            return true
        }
        return false
    }

    // MARK: Right: takes, correction, note

    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                FieldLabel(text: "Kayıtlar · onun sesi esastır")
                if page.recordings.isEmpty {
                    Text("Bu sayfada kayıt yok.").font(Theme.sans(14)).foregroundStyle(Theme.muted)
                }
                ForEach(page.recordings.sorted { $0.seq < $1.seq }) { takeRow($0) }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    FieldLabel(text: "Düzeltilmiş metin · onun sayfasında bu görünür")
                    Spacer()
                    if page.correctedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !page.machineText.isEmpty {
                        Button("Makinenin yazdığını buraya al") {
                            let m = page.machineText
                            app.store.update(date) { $0.correctedText = m }
                        }
                        .buttonStyle(.plain)
                        .font(Theme.sans(12, weight: .bold))
                        .foregroundStyle(Theme.leaf)
                    }
                }
                TextEditor(text: Binding(get: { page.correctedText },
                                         set: { v in app.store.update(date) { $0.correctedText = v } }))
                    .font(Theme.serif(16))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 110)
                    .padding(8)
                    .background(Theme.page, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line))
                Text("Makinenin yazdığı ayrıca saklanır; bu kutu onu değiştirmez.")
                    .font(Theme.sans(12)).foregroundStyle(Theme.muted)
            }
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Özel not · çocuk modunda görünmez")
                TextEditor(text: Binding(get: { page.parentNote },
                                         set: { v in app.store.update(date) { $0.parentNote = v } }))
                    .font(Theme.sans(14))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 60)
                    .padding(8)
                    .background(Theme.page, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line))
            }
            HStack {
                Spacer()
                Button("Sayfayı sil…") { confirmDelete = true }
                    .buttonStyle(OutlineButtonStyle(tint: Theme.danger, border: Color(hex: 0xE3C3B8)))
            }
        }
    }

    private func takeRow(_ r: Recording) -> some View {
        let key = r.id.uuidString
        return HStack(alignment: .top, spacing: 14) {
            Button { app.player.toggle(key, urls: [app.store.url(r.file, on: date)]) } label: {
                Image(systemName: app.player.isPlaying(key) ? "pause.fill" : "play.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.page)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.leaf))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(r.seq). kaydı çal")
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text("\(r.seq). kayıt · \(DayKey.time(r.recordedAt)) · \(r.durationMs.clock)")
                        .font(Theme.sans(12, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .monospacedDigit()
                    Spacer()
                    if app.transcriber.enabled && r.textStatus != .pending {
                        Button("Yeniden yazıya dök") { app.transcriber.retry(date: date, id: r.id) }
                            .buttonStyle(.plain)
                            .font(Theme.sans(12, weight: .bold))
                            .foregroundStyle(Theme.leaf)
                    }
                    Button { try? app.store.trashTake(r.id, on: date) } label: {
                        Image(systemName: "trash").font(.system(size: 13)).foregroundStyle(Theme.muted)
                            .frame(width: 24, height: 24).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Silinenler’e taşı")
                    .accessibilityLabel("\(r.seq). kaydı sil")
                }
                takeText(r)
            }
        }
        .padding(14)
        .background(Theme.paper, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
    }

    @ViewBuilder
    private func takeText(_ r: Recording) -> some View {
        switch r.textStatus {
        case .done:
            Text(r.machineText ?? "").font(Theme.sans(14)).lineSpacing(3).textSelection(.enabled)
        case .empty, .failed:
            Text("Söz duyulamadı.").font(Theme.sans(14).italic()).foregroundStyle(Theme.muted)
        case .pending:
            if app.transcriber.enabled {
                Text(app.transcriber.pendingLabel).font(Theme.sans(14).italic()).foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 6) {
                    Text("Sesi yazıya dökme kapalı.").font(Theme.sans(14).italic()).foregroundStyle(Theme.muted)
                    Button("Ayarlar") { app.parent = .settings }
                        .buttonStyle(.plain).font(Theme.sans(13, weight: .bold)).foregroundStyle(Theme.leaf)
                }
            }
        }
    }

    // MARK: Move

    private var moveSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Tarihi değiştir").font(Theme.serif(26))
            Text("Bu sayfa seçtiğiniz güne taşınır.").font(Theme.sans(13)).foregroundStyle(Theme.muted)
            DatePicker("", selection: $moveTo, in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .environment(\.locale, DayKey.turkish)
            if let moveError {
                Text(moveError).font(Theme.sans(12, weight: .bold)).foregroundStyle(Theme.danger)
            }
            HStack {
                Spacer()
                Button("Vazgeç") { moving = false }.buttonStyle(OutlineButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Taşı") {
                    let to = DayKey.key(for: moveTo)
                    do {
                        try app.store.movePage(from: date, to: to)
                        moving = false
                        app.parent = .page(to)
                    } catch {
                        moveError = error.localizedDescription
                    }
                }
                .buttonStyle(InkButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 380)
        .background(Theme.page)
    }
}
