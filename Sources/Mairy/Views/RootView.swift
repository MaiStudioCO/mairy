import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Text("Mairy").font(Theme.serif(40)).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.paper)
    }
}
