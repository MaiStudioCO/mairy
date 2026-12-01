import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        @Bindable var transcriber = app.transcriber
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Ayarlar").font(Theme.serif(34))

                section("Çocuk") {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            FieldLabel(text: "Adı")
                            TextField("Adı", text: Binding(get: { app.store.profile.name },
                                                           set: { app.store.profile.name = $0 }))
                                .font(Theme.sans(15)).paperField(radius: 8)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            FieldLabel(text: "Doğum tarihi")
                            HStack {
                                if let birth = app.store.profile.birthDate {
                                    DatePicker("", selection: Binding(get: { birth }, set: { app.store.profile.birthDate = $0 }),
                                               in: ...Date(), displayedComponents: .date)
                                        .labelsHidden()
                                        .environment(\.locale, DayKey.turkish)
                                    Button("Temizle") { app.store.profile.birthDate = nil }.buttonStyle(OutlineButtonStyle())
                                } else {
                                    Button("Ekle") {
                                        app.store.profile.birthDate = Calendar.current.date(byAdding: .year, value: -4, to: Date())
                                    }
                                    .buttonStyle(OutlineButtonStyle())
                                }
                            }
                            .frame(minHeight: 38)
                        }
                    }
                    note("Sayfalarda “4 yaşında” gibi görünür. Yalnızca bu Mac’te durur.")
                }

                section("Sesi yazıya dökme", trailing: {
                    Toggle("", isOn: $transcriber.enabled).toggleStyle(.switch).labelsHidden().tint(Theme.leaf)
                }) {
                    Text("Whisper bu Mac’te çalışır; sesi hiçbir yere gönderilmez. Dil: Türkçe.")
                        .font(Theme.sans(14)).lineSpacing(3)
                    HStack(spacing: 10) {
                        ForEach(Transcriber.ModelChoice.allCases) { c in
                            Button { transcriber.choice = c } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: transcriber.choice == c ? "largecircle.fill.circle" : "circle")
                                        .foregroundStyle(transcriber.choice == c ? Theme.leaf : Theme.muted)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(c.title).font(Theme.sans(14, weight: .bold))
                                        Text(c.size).font(Theme.sans(12)).foregroundStyle(Theme.muted)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(Theme.page, in: RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(transcriber.choice == c ? Theme.leaf : Theme.line, lineWidth: transcriber.choice == c ? 1.5 : 1))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 12) {
                        Text(transcriberStatus).font(Theme.sans(13)).foregroundStyle(statusColor)
                        Spacer()
                        let backlog = transcriber.backlogCount
                        if transcriber.enabled && backlog > 0 && transcriber.state == .ready {
                            Text("\(backlog) kayıt sırada").font(Theme.sans(13)).foregroundStyle(Theme.muted)
                            Button("Hepsini yazıya dök") { transcriber.enqueueBacklog() }.buttonStyle(OutlineButtonStyle())
                        }
                        if transcriber.modelFolder != nil {
                            Button("Modeli sil") { transcriber.deleteModel() }.buttonStyle(OutlineButtonStyle())
                        }
                    }
                }

                section("Yedekler ve dışa aktarma") {
                    HStack(spacing: 12) {
                        Text("Şifreli yedek:").font(Theme.sans(14))
                        Text(app.backupFolder?.path ?? "klasör seçilmedi")
                            .font(Theme.sans(14, weight: .bold)).lineLimit(1).truncationMode(.head)
                        Spacer()
                        Button("Klasör seç…") { app.chooseBackupFolder() }.buttonStyle(OutlineButtonStyle())
                    }
                    HStack(spacing: 12) {
                        Picker("Kendiliğinden yedekle", selection: $app.backupFrequency) {
                            ForEach(BackupFrequency.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        .font(Theme.sans(14))
                        .fixedSize()
                        Spacer()
                        Text(lastBackupLabel).font(Theme.sans(12)).foregroundStyle(app.backupError == nil ? Theme.muted : Theme.danger)
                    }
                    HStack(spacing: 8) {
                        if BackupKeychain.exists {
                            Button("Parolayı değiştir…") { app.passwordPrompt = .newBackupPassword }.buttonStyle(OutlineButtonStyle())
                        }
                        Button("Yedekten geri yükle…") { app.restoreFromBackup() }.buttonStyle(OutlineButtonStyle())
                        Spacer()
                        Button(app.backupRunning ? "Yedekleniyor…" : "Şimdi yedekle") { app.backupNow() }
                            .buttonStyle(InkButtonStyle())
                            .disabled(app.backupRunning)
                    }
                    Rectangle().fill(Theme.line).frame(height: 1)
                    HStack(spacing: 12) {
                        Toggle("Özel notları da ekle", isOn: $app.includeNotesInExport)
                            .toggleStyle(.checkbox).font(Theme.sans(14))
                        Spacer()
                        Button("Tüm günlüğü dışa aktar…") { app.exportDiary() }.buttonStyle(InkButtonStyle())
                    }
                    note("Dışa aktarma bir .zip dosyasıdır: her gün için ses kayıtları, resim ve yazılar, ayrıca gunluk.json.")
                }

                HStack(spacing: 14) {
                    if let icon = NSApp.applicationIconImage {
                        Image(nsImage: icon).resizable().frame(width: 40, height: 40)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mairy \(Updater.currentVersion) · \(updateLabel)").font(Theme.sans(13)).foregroundStyle(Theme.muted)
                        Text("İnternete yalnızca güncelleme ve model indirmek için çıkar.").font(Theme.sans(12)).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    if app.updater.state == .available {
                        Button("Güncelle ve yeniden aç") {
                            Task { await app.updater.install { app.finishRecordingForQuit() } }
                        }
                        .buttonStyle(InkButtonStyle())
                    } else {
                        Button("Denetle") { Task { await app.updater.check() } }
                            .buttonStyle(OutlineButtonStyle())
                            .disabled(app.updater.state == .checking)
                    }
                }
                .padding(.horizontal, 2)
            }
            .padding(EdgeInsets(top: 56, leading: 48, bottom: 48, trailing: 48))
            .frame(maxWidth: 900, alignment: .leading)
        }
    }

    private func section<Content: View, Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() },
                                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(Theme.serif(21))
                Spacer()
                trailing()
            }
            content()
        }
        .padding(EdgeInsets(top: 20, leading: 22, bottom: 20, trailing: 22))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
    }

    private func note(_ s: String) -> some View {
        Text(s).font(Theme.sans(12)).foregroundStyle(Theme.muted)
    }

    private var transcriberStatus: String {
        let t = app.transcriber
        switch t.state {
        case .off: return "Kapalı. Kayıtlar yine de saklanır; açınca yazıya dökülür."
        case .needsDownload: return "Model indirilecek (\(t.choice.size))."
        case .downloading(let f): return "Model indiriliyor… %\(Int(f * 100))"
        case .copying: return "Hibi’deki model kopyalanıyor…"
        case .preparing: return "Hazırlanıyor… (ilk seferde birkaç dakika sürebilir)"
        case .ready: return "Hazır\(t.downloadedSize.map { " · \($0)" } ?? "")."
        case .failed(let s): return s
        }
    }

    private var statusColor: Color {
        if case .failed = app.transcriber.state { return Theme.danger }
        return Theme.muted
    }

    private var lastBackupLabel: String {
        if let e = app.backupError { return e }
        guard let d = app.lastBackup else { return "Henüz yedek yok" }
        return "Son yedek: \(DayKey.longTurkish(DayKey.key(for: d))) \(DayKey.time(d))"
    }

    private var updateLabel: String {
        switch app.updater.state {
        case .idle: return "güncel"
        case .checking: return "denetleniyor…"
        case .upToDate: return "güncel"
        case .available: return "\(app.updater.release?.version ?? "") hazır"
        case .downloading: return "indiriliyor…"
        case .installing: return "kuruluyor…"
        case .failed(let s): return s
        }
    }
}
