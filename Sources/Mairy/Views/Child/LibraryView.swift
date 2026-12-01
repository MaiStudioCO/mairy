import SwiftUI

/// "Günlüğüm": her pages by month, picture first.
struct LibraryView: View {
    @Environment(AppModel.self) private var app

    private static let tilts: [Double] = [-1, 0.8, -0.5, 1.1, -0.9, 0.6, -1.2]

    private var months: [(name: String, pages: [Page])] {
        var out: [(String, [Page])] = []
        for page in app.store.childPages {
            let m = DayKey.monthYear(page.date)
            if out.last?.0 == m { out[out.count - 1].1.append(page) } else { out.append((m, [page])) }
        }
        return out.map { (name: $0.0, pages: $0.1) }
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar {
                BackLink(title: "Bugüne dön") { app.child = .today }
            } trailing: { KeyButton() }
            if app.store.childPages.isEmpty {
                empty
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 40) {
                        HStack(alignment: .lastTextBaseline) {
                            Text("Günlüğüm").font(Theme.serif(56))
                            Spacer()
                            Text(summary).font(Theme.sans(14, weight: .bold)).foregroundStyle(Theme.muted)
                        }
                        ForEach(months, id: \.name) { month in
                            VStack(alignment: .leading, spacing: 18) {
                                HStack(spacing: 16) {
                                    Text(month.name).font(Theme.serif(24, italic: true))
                                    Rectangle().fill(Theme.line).frame(height: 1)
                                }
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 24)], spacing: 24) {
                                    ForEach(month.pages) { card($0) }
                                }
                            }
                        }
                    }
                    .padding(EdgeInsets(top: 16, leading: 40, bottom: 64, trailing: 40))
                    .frame(maxWidth: 1120)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var summary: String {
        let n = "\(app.store.childPages.count) sayfa"
        if let age = app.age(on: app.todayKey) { return "\(age) yaşında · \(n)" }
        return n
    }

    private func card(_ page: Page) -> some View {
        let day = Int(page.date.suffix(2)) ?? 0
        return Button { app.openPage(page.date) } label: {
            VStack(alignment: .leading, spacing: 12) {
                PagePicture(page: page, maxPixel: 700)
                VStack(alignment: .leading, spacing: 2) {
                    Text(page.displayTitle).font(Theme.serif(19)).lineLimit(2).multilineTextAlignment(.leading)
                    Text(page.hasTitle ? DayKey.dayMonth(page.date) : DayKey.weekday(page.date))
                        .font(Theme.sans(12, weight: .bold))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 4)
            }
            .padding(EdgeInsets(top: 10, leading: 10, bottom: 16, trailing: 10))
            .background(Theme.page, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
            .rotationEffect(.degrees(Self.tilts[day % Self.tilts.count]))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var empty: some View {
        VStack(spacing: 22) {
            Spacer()
            ArtImage(name: "spot-empty-diary").frame(maxWidth: 220)
            Text("Henüz sayfa yok.").font(Theme.serif(30))
            Button { app.child = .today } label: {
                Label { Text(Theme.label("Anlat")) } icon: { Image(systemName: "mic") }
            }
            .buttonStyle(PillButtonStyle())
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
