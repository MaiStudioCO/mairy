import SwiftUI

/// "SESİN GÜVENDE": a short moment after BİTTİ, then her page.
struct SavedView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let date: String
    @State private var settled = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar { MairyMark() } trailing: { EmptyView() }
            VStack(spacing: 28) {
                Spacer(minLength: 0)
                ArtImage(name: "spot-microphone").frame(maxWidth: 220)
                Stamp(text: "Sesin güvende", size: 20, angle: settled ? -2 : -6)
                    .offset(y: settled ? 0 : 10)
                    .opacity(settled ? 1 : 0)
                Text("Bugünün sayfasına ekledik.")
                    .font(Theme.serif(30))
                    .multilineTextAlignment(.center)
                Button { app.openPage(date) } label: {
                    Label { Text(Theme.label("Sayfamı aç")) } icon: { BookIcon(size: 22, color: Theme.page) }
                }
                .buttonStyle(PillButtonStyle())
                .padding(.top, 8)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 72)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) { settled = true }
        }
        .task {
            try? await Task.sleep(for: .seconds(2.5))
            if app.child == .saved(date: date), app.parent == nil, SnapshotTour.isRunning == false {
                app.openPage(date)
            }
        }
    }
}
