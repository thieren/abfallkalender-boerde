import SwiftUI

@main
struct AbfallkalenderWatchApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = WatchScheduleStore()

    var body: some Scene {
        WindowGroup {
            WatchScheduleListView(store: store)
                .onChange(of: scenePhase) { _, newValue in
                    if newValue == .active {
                        store.refresh()
                    }
                }
        }
    }
}
