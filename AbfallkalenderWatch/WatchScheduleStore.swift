import Combine
import Foundation
import OSLog
import SwiftUI
import WatchConnectivity
#if canImport(WidgetKit)
import WidgetKit
#endif


typealias WatchWastePickup = WastePickup

@MainActor
final class WatchScheduleStore: NSObject, ObservableObject {
    @Published private(set) var addressText: String?
    @Published private(set) var pickups: [WatchWastePickup] = []
    @Published private(set) var lastUpdated: Date?

    private enum ContextKey {
        static let syncedAt = "watch_sync_synced_at"
        static let hasAddress = "watch_sync_has_address"
        static let addressData = "watch_sync_address_data"
        static let hasSnapshot = "watch_sync_has_snapshot"
        static let snapshotData = "watch_sync_snapshot_data"
        static let requestSync = "watch_sync_request"
    }


    
    private enum ComplicationKey {
        static let widgetKinds = [
            "AbfallWatchComplicationWidget",
            "AbfallWatchWeekComplicationWidget"
        ]
    }

    private struct StoredAddress: Codable {
        let city: String
        let street: String
        let houseNumber: String

        var text: String {
            "\(city), \(street) \(houseNumber)"
        }
    }


    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.Abfallkalender.watch", category: "WatchScheduleStore")
    private let defaults: UserDefaults
    private let activatesSession: Bool
    private var didRequestInitialSync = false

    override init() {
        defaults = SharedDefaults.defaults
        activatesSession = true
        super.init()
        reloadFromLocalStorage()
        activateSessionIfNeeded()
    }

#if DEBUG
    init(previewAddressText: String?, previewPickups: [WatchWastePickup], previewLastUpdated: Date?) {
        defaults = .standard
        activatesSession = false
        super.init()
        addressText = previewAddressText
        pickups = previewPickups
        lastUpdated = previewLastUpdated
    }
#endif

    var hasAddress: Bool {
        addressText != nil
    }

    func refresh() {
        reloadFromLocalStorage()
        reloadComplicationTimelines(reason: "manual refresh")
        if WCSession.isSupported() {
            requestSyncIfPossible(using: .default, force: true)
        }
    }

    func daysUntilText(for date: Date) -> String {
        PickupCalendar.relative(date)
    }

    private func activateSessionIfNeeded() {
        guard activatesSession, WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        logger.info("Watch session activation requested.")
        print("[WatchSync] watch activation requested")
    }

    private func reloadFromLocalStorage() {
        if let addressData = defaults.data(forKey: SharedDefaults.syncedAddressData),
           let address = try? JSONDecoder().decode(StoredAddress.self, from: addressData) {
            addressText = address.text
        } else {
            addressText = nil
        }

        guard let snapshotData = defaults.data(forKey: SharedDefaults.syncedSnapshotData),
              let snapshot = try? JSONDecoder().decode(WidgetScheduleSnapshot.self, from: snapshotData) else {
            pickups = []
            lastUpdated = nil
            return
        }

        let today = Calendar.current.startOfDay(for: Date())
        pickups = snapshot.pickups
            .filter { $0.date >= today }
            .sorted(by: { $0.date < $1.date })
            .map(\.pickup)
        lastUpdated = snapshot.lastUpdated
    }

    private func apply(applicationContext: [String: Any]) {
        // Background deliveries may arrive after a newer interactive reply.
        guard let sent = applicationContext[ContextKey.syncedAt] as? Date else { return }
        if let latest = defaults.object(forKey: ContextKey.syncedAt) as? Date, sent <= latest {
            return
        }
        defaults.set(sent, forKey: ContextKey.syncedAt)
        print("[WatchSync] watch apply context keys=\(applicationContext.keys.sorted())")
        if let hasAddress = applicationContext[ContextKey.hasAddress] as? Bool, !hasAddress {
            defaults.removeObject(forKey: SharedDefaults.syncedAddressData)
        } else if let addressData = applicationContext[ContextKey.addressData] as? Data {
            defaults.set(addressData, forKey: SharedDefaults.syncedAddressData)
        }

        if let hasSnapshot = applicationContext[ContextKey.hasSnapshot] as? Bool, !hasSnapshot {
            defaults.removeObject(forKey: SharedDefaults.syncedSnapshotData)
        } else if let snapshotData = applicationContext[ContextKey.snapshotData] as? Data {
            defaults.set(snapshotData, forKey: SharedDefaults.syncedSnapshotData)
        }

        reloadFromLocalStorage()
        reloadComplicationTimelines(reason: "context applied")
        logger.info(
            "Watch context applied. hasAddress=\(self.addressText != nil, privacy: .public), pickups=\(self.pickups.count, privacy: .public)"
        )
        print("[WatchSync] watch context applied hasAddress=\(self.addressText != nil) pickups=\(self.pickups.count)")
    }

    private func requestSyncIfPossible(using session: WCSession, force: Bool = false) {
        guard force || !didRequestInitialSync else { return }
        guard session.activationState == .activated else {
            logger.info("Watch sync request deferred: session not activated yet.")
            print("[WatchSync] watch request deferred: session not activated")
            return
        }

        // Fall back to passive sync if iPhone is not reachable right now.
        guard session.isReachable else {
            logger.info("Watch sync request skipped: counterpart not reachable.")
            print("[WatchSync] watch request skipped: not reachable")
            return
        }

        didRequestInitialSync = true
        logger.info("Watch requesting immediate sync payload from iPhone app.")
        print("[WatchSync] watch requesting sync")
        session.sendMessage([ContextKey.requestSync: true], replyHandler: { [weak self] payload in
            Task { @MainActor in
                self?.apply(applicationContext: payload)
            }
        }, errorHandler: { [weak self, logger] error in
            Task { @MainActor in
                self?.didRequestInitialSync = false
            }
            logger.error("Watch sync request failed: \(error.localizedDescription, privacy: .public)")
            print("[WatchSync] watch request failed: \(error.localizedDescription)")
        })
    }
    
    private func reloadComplicationTimelines(reason: String) {
#if canImport(WidgetKit)
        for kind in ComplicationKey.widgetKinds {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
            print("[WatchSync] complication reload requested kind=\(kind) reason=\(reason)")
        }
        logger.info("Watch complications reload requested for \(ComplicationKey.widgetKinds.count, privacy: .public) kinds. reason=\(reason, privacy: .public)")
#endif
    }
}

extension WatchScheduleStore: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            if let error {
                logger.error("Watch session activation failed: \(error.localizedDescription, privacy: .public)")
                return
            }

            logger.info("Watch session activated with state \(activationState.rawValue, privacy: .public).")
            apply(applicationContext: session.receivedApplicationContext)
            requestSyncIfPossible(using: session)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in
            apply(applicationContext: applicationContext)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            apply(applicationContext: message)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String : Any]) {
        Task { @MainActor in
            apply(applicationContext: userInfo)
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            logger.info("Watch reachability changed: reachable=\(session.isReachable, privacy: .public)")
            if session.isReachable {
                requestSyncIfPossible(using: session, force: true)
            }
        }
    }

#if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
#endif
}
