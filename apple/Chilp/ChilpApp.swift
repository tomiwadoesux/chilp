import SwiftUI

@main
struct ChilpApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { await model.boot() }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            FoldersView()
        }
        .tint(Ink.ink)
    }
}

/// Paper and ink. The phone app should already feel like the e-ink device.
enum Ink {
    static let paper = Color(red: 0.957, green: 0.945, blue: 0.918)
    static let ink = Color(red: 0.086, green: 0.086, blue: 0.086)
    static let soft = Color(red: 0.42, green: 0.404, blue: 0.373)
    static let rule = Color(red: 0.867, green: 0.847, blue: 0.80)
    static let live = Color(red: 0.851, green: 0.282, blue: 0.169)
}
