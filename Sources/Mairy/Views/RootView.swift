import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        ZStack {
            Theme.paper.ignoresSafeArea()
            if app.parent != nil {
                ParentShell().transition(.opacity)
            } else {
                child.transition(.opacity)
            }
        }
        .foregroundStyle(Theme.ink)
        .tint(Theme.leaf)
        .environment(\.colorScheme, .light)
        .ignoresSafeArea(.container, edges: .top)
        .animation(.easeOut(duration: 0.3), value: app.parent == nil)
        .animation(.easeOut(duration: 0.3), value: app.child)
        .alert("Mairy", isPresented: Binding(get: { app.message != nil }, set: { if !$0 { app.message = nil } })) {
            Button("Tamam") { app.message = nil }
        } message: {
            Text(app.message ?? "")
        }
        .sheet(item: $app.passwordPrompt) { p in PasswordSheet(prompt: p).environment(app) }
    }

    @ViewBuilder
    private var child: some View {
        switch app.child {
        case .today: TodayView()
        case .recording: RecordingView()
        case .listen(let date, let id): ListenView(date: date, id: id)
        case .saved(let date): SavedView(date: date)
        case .page(let date): DiaryPageView(date: date)
        case .library: LibraryView()
        }
    }
}
