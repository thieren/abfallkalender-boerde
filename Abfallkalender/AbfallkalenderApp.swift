//
//  AbfallkalenderApp.swift
//  Abfallkalender
//
//

import SwiftUI
import BackgroundTasks

@main
struct AbfallkalenderApp: App {
    private static let model = HomeViewModel.live(reminderScheduler: LocalPickupReminderScheduler.shared)
    private static let refreshID = (Bundle.main.bundleIdentifier ?? "com.example.Abfallkalender") + ".refresh"

    init() {
        AppNotificationCenterDelegate.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: Self.model)
                .environment(\.locale, Locale(identifier: "de_DE"))
        }
        .backgroundTask(.appRefresh(Self.refreshID)) {
            await Self.refresh(Self.model)
        }
    }

    private static func refresh(_ model: HomeViewModel) async {
        schedule(for: model, rescheduling: true)
        guard model.hasSavedAddress, !model.isLoading else {
#if DEBUG
            model.record(.background, model.isLoading ? "Übersprungen · Abruf läuft" : "Keine Adresse")
#endif
            return
        }
        await model.refreshSchedule(source: .background)
        WatchSyncManager.shared.syncFromSharedDefaults()
        await model.waitForReminders()
    }

    static func schedule(for model: HomeViewModel, rescheduling: Bool = false) {
        guard model.hasSavedAddress else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: refreshID)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: refreshID)
        // Reopening the app must not continually postpone an overdue refresh.
        let base = rescheduling ? Date() : (model.lastUpdated ?? Date())
        request.earliestBeginDate = max(Date(), base.addingTimeInterval(12 * 3600))
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
#if DEBUG
            model.record(.background, "Planung fehlgeschlagen")
#endif
            print("[BackgroundRefresh] \(error.localizedDescription)")
        }
    }
}
