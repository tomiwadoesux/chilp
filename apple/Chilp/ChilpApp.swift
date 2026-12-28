import SwiftUI

@main
struct ChilpApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.light)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("onboarded") private var onboarded = false

    var body: some View {
        if onboarded {
            HomeView()
                .task { await model.boot() }
                #if DEBUG
                .background { TouchLogger() }
                .onChange(of: model.path) { NSLog("SPEECH path now %@", String(describing: model.path)) }
                .onChange(of: model.editing) { NSLog("SPEECH editing %d", model.editing ? 1 : 0) }
                #endif
        } else {
            Onboarding()
        }
    }
}
