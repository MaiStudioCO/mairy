import SwiftUI

/// Search across a page's words, title and note; Turkish letters match their plain forms (ı→i, ç→c).
enum PageSearch {
    static func fold(_ s: String) -> String {
        s.lowercased(with: DayKey.turkish)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: DayKey.turkish)
            .replacingOccurrences(of: "ı", with: "i")
    }

    static func matches(_ page: Page, _ query: String) -> Bool {
        let q = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty else { return true }
        let hay = [page.title, page.machineText, page.correctedText, page.parentNote].map(fold).joined(separator: "\n")
        return hay.contains(q)
    }
}

enum PageFilter: CaseIterable {
    case all, noPicture, noTitle, pending
    var label: String {
        switch self {
        case .all: return "Tümü"
        case .noPicture: return "Resmi yok"
        case .noTitle: return "Başlığı yok"
        case .pending: return "Yazıya dökülüyor"
        }
    }
    func includes(_ p: Page) -> Bool {
        switch self {
        case .all: return true
        case .noPicture: return p.picture == nil
        case .noTitle: return !p.hasTitle
        case .pending: return p.hasPendingText
        }
    }
}

struct PagesView: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var filter: PageFilter = .all

    private var pages: [Page] {
        app.store.childPages.filter { filter.includes($0) && PageSearch.matches($0, query) }
    }

    private var months: [(name: String, pages: [Page])] {
        var out: [(String, [Page])] = []
        for p in pages {
            let m = DayKey.monthYear(p.date)
            if out.last?.0 == m { out[out.count - 1].1.append(p) } else { out.append((m, [p])) }
        }
        return out.map { (name: $0.0, pages: $0.1) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 16) {
                    Text("Sayfalar").font(Theme.serif(34))
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundStyle(Theme.muted)
                        TextField("Sözlerde, başlıklarda, notlarda ara", text: $query)
                            .textFieldStyle(.plain)
                            .font(Theme.sans(14))
                    }
                    .padding(.horizontal, 12)
                    .frame(width: 340, height: 38)
                    .background(Theme.paper, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line))
                }
                HStack(spacing: 8) {
                    ForEach(PageFilter.allCases, id: \.self) { f in
                        let n = app.store.childPages.filter(f.includes).count
                        Button { filter = f } label: {
                            Text(f == .all ? f.label : "\(f.label) · \(n)")
                                .font(Theme.sans(13, weight: .bold))
                                .foregroundStyle(filter == f ? Theme.page : Theme.ink)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 32)
                                .background(Capsule().fill(filter == f ? Theme.ink : Theme.page))
                                .overlay(Capsule().strokeBorder(filter == f ? Theme.ink : Theme.line))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                if pages.isEmpty {
                    Text(app.store.childPages.isEmpty ? "Henüz sayfa yok. Onun anlattıkları burada görünecek." : "Bu aramaya uyan sayfa yok.")
                        .font(Theme.serif(18, italic: true))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 24)
                }
                ForEach(months, id: \.name) { month in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(month.name)
                            .font(Theme.serif(18, italic: true))
                            .foregroundStyle(Theme.muted)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                        ForEach(month.pages) { row($0) }
                    }
                }
            }
            .padding(EdgeInsets(top: 56, leading: 48, bottom: 48, trailing: 48))
            .frame(maxWidth: 1000, alignment: .leading)
        }
    }

    private func row(_ p: Page) -> some View {
        Button { app.parent = .page(p.date) } label: {
            HStack(spacing: 18) {
                Group {
                    if p.picture != nil {
                        PagePicture(page: p, maxPixel: 240, radius: 5)
                    } else {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Theme.paper)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(hex: 0xC9BFAD), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                            .overlay(Image(systemName: "photo").foregroundStyle(Theme.muted))
                    }
                }
                .frame(width: 88, height: 66)
                VStack(alignment: .leading, spacing: 2) {
                    Text(DayKey.dayMonth(p.date)).font(Theme.serif(17, italic: true))
                    Text("\(DayKey.weekday(p.date)) · \(p.recordings.count) kayıt")
                        .font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                .frame(width: 130, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.hasTitle ? p.title : "Başlık ekle")
                        .font(Theme.serif(20, italic: !p.hasTitle))
                        .foregroundStyle(p.hasTitle ? Theme.ink : Theme.muted)
                        .lineLimit(1)
                    Text(excerpt(p))
                        .font(Theme.sans(14))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let tag = tag(p) {
                    Text(Theme.label(tag))
                        .font(Theme.sans(11, weight: .heavy)).tracking(1.1)
                        .foregroundStyle(Theme.tagInk)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.tagFill, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 4)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func excerpt(_ p: Page) -> String {
        let t = p.childText
        if !t.isEmpty { return t.replacingOccurrences(of: "\n", with: " ") }
        if p.hasPendingText { return "Yazıya dökülüyor…" }
        if p.hasUnheardText { return "Söz duyulamadı." }
        return p.recordings.isEmpty ? "" : "Sesi yazıya dökme kapalı."
    }

    private func tag(_ p: Page) -> String? {
        if p.hasPendingText && app.transcriber.enabled { return "Yazıya dökülüyor" }
        if p.hasUnheardText { return "Söz duyulamadı" }
        if p.picture == nil { return "Resim yok" }
        return nil
    }
}
