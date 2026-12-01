import SwiftUI

/// The grown-ups' side: a Hibi-like sidebar on the same paper.
struct ParentShell: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Theme.line).frame(width: 1)
            Group {
                switch app.parent {
                case .page(let date): PageEditorView(date: date).id(date)
                case .trash: TrashView()
                case .settings: SettingsView()
                default: PagesView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.page)
        }
        .simultaneousGesture(TapGesture().onEnded { app.noteActivity() })
        .onKeyPress { _ in app.noteActivity(); return .ignored }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                BookIcon(size: 20, color: Theme.ink)
                Text("Mairy").font(Theme.serif(19))
                Spacer()
                Text(Theme.label("Büyükler")).font(Theme.sans(10, weight: .heavy)).tracking(1.4).foregroundStyle(Theme.muted)
            }
            .padding(EdgeInsets(top: 0, leading: 10, bottom: 18, trailing: 10))
            item("Sayfalar", "square.grid.2x2", count: app.store.childPages.count, selected: isPages) { app.parent = .pages }
            item("Silinenler", "trash", count: app.store.trash.count, selected: app.parent == .trash) { app.parent = .trash }
            item("Ayarlar", "gearshape", count: nil, selected: app.parent == .settings) { app.parent = .settings }
            Spacer(minLength: 24)
            Button { app.backToChild() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "lock").font(.system(size: 13, weight: .semibold))
                    Text("Çocuk moduna dön").font(Theme.sans(13, weight: .heavy))
                }
                .foregroundStyle(Theme.page)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(Theme.leaf))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            Text("10 dakika işlem olmazsa kendiliğinden kilitlenir.")
                .font(Theme.sans(11))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
        .padding(EdgeInsets(top: 60, leading: 14, bottom: 20, trailing: 14))
        .frame(width: 240)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar)
    }

    private var isPages: Bool {
        switch app.parent {
        case .pages, .page: return true
        default: return false
        }
    }

    private func item(_ title: String, _ symbol: String, count: Int?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 14)).frame(width: 18)
                Text(title).font(Theme.sans(14, weight: selected ? .bold : .semibold))
                Spacer()
                if let count { Text("\(count)").font(Theme.sans(12)).foregroundStyle(Theme.muted) }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 7).fill(selected ? Theme.sidebarSelected : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Shared pieces for the grown-ups' screens

struct OutlineButtonStyle: ButtonStyle {
    var tint: Color = Theme.ink
    var border: Color = Theme.line
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.sans(13, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .background(Capsule().fill(Theme.page))
            .overlay(Capsule().strokeBorder(border))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

struct InkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.sans(13, weight: .bold))
            .foregroundStyle(Theme.page)
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .background(Capsule().fill(Theme.ink))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(Theme.label(text)).font(Theme.sans(11, weight: .heavy)).tracking(1.3).foregroundStyle(Theme.muted)
    }
}

extension View {
    /// The bordered paper field look.
    func paperField(radius: CGFloat = 9) -> some View {
        self
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.page, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.line))
    }
}

struct PasswordSheet: View {
    @Environment(AppModel.self) private var app
    let prompt: PasswordPrompt
    @State private var pw = ""
    @State private var confirm = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch prompt {
            case .newBackupPassword:
                Text("Yedek parolası seçin").font(Theme.serif(26))
                Text("Yedekler bu parolayla şifrelenir. Geri yüklemek için gerekir ve kurtarılamaz; güvenli bir yerde saklayın. Mairy otomatik yedekler için parolayı anahtar zincirinde hatırlar.")
                    .font(Theme.sans(13)).lineSpacing(3).foregroundStyle(Theme.muted)
                SecureField("Parola", text: $pw).focused($focused).paperField()
                SecureField("Parolayı yeniden yazın", text: $confirm).paperField()
                if !confirm.isEmpty && pw != confirm {
                    Text("Parolalar henüz aynı değil.").font(Theme.sans(12)).foregroundStyle(Theme.danger)
                }
            case .restore(let url):
                Text("Yedekten geri yükle").font(Theme.serif(26))
                Text("“\(url.lastPathComponent)” bu Mac’teki günlüğün yerine geçecek. Şimdiki günlük ayrı bir klasörde saklanır.")
                    .font(Theme.sans(13)).lineSpacing(3).foregroundStyle(Theme.muted)
                SecureField("Yedek parolası", text: $pw).focused($focused).paperField()
            }
            HStack {
                Spacer()
                Button("Vazgeç") { app.passwordPrompt = nil }.buttonStyle(OutlineButtonStyle()).keyboardShortcut(.cancelAction)
                Button(primaryLabel) { submit() }
                    .buttonStyle(InkButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(!valid)
            }
        }
        .padding(28)
        .frame(width: 440)
        .background(Theme.page)
        .onAppear { focused = true }
    }

    private var primaryLabel: String {
        if case .restore = prompt { return "Geri yükle" }
        return "Kaydet ve yedekle"
    }

    private var valid: Bool {
        if case .newBackupPassword = prompt { return pw.count >= 6 && pw == confirm }
        return !pw.isEmpty
    }

    private func submit() {
        guard valid else { return }
        let p = prompt
        app.passwordPrompt = nil
        switch p {
        case .newBackupPassword: app.setBackupPassword(pw)
        case .restore(let url): app.restore(url, password: pw)
        }
    }
}
