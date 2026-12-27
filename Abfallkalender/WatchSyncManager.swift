import Foundation
import OSLog

#if os(iOS) && canImport(WatchConnectivity)
import WatchConnectivity

@MainActor
final class WatchSyncManager: NSObject {
    static let shared = WatchSyncManager()

    private enum ContextKey {
        static let version = "watch_sync_version"
        static let syncedAt = "watch_sync_synced_at"
        static let hasAddress = "watch_sync_has_address"
        static let addressData = "watch_sync_address_data"
        static let hasSnapshot = "watch_sync_has_snapshot"
        static let snapshotData = "watch_sync_snapshot_data"
        static let requestSync = "watch_sync_request"
    }

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.Abfallkalender", category: "WatchSync")
    private let session: WCSession? = WCSession.isSupported() ? .default : nil
    private var isActivated = false

    private override init() {
        super.init()
    }

    func activateIfNeeded() {
        guard let session, !isActivated else { return }
        isActivated = true
        session.delegate = self
        session.activate()
        logger.info("Watch sync session activation requested.")
    }

    func syncFromSharedDefaults() {
        activateIfNeeded()

        guard let session else {
            logger.debug("Watch sync skipped: WCSession unsupported on this device.")
            print("[WatchSync] iPhone skip: unsupported")
            return
        }

        guard session.activationState == .activated else {
            logger.debug("Watch sync postponed: session not activated yet.")
            print("[WatchSync] iPhone deferred: activationState=\(session.activationState.rawValue)")
            return
        }

        guard session.isPaired else {
            logger.debug("Watch sync skipped: watch not paired.")
            print("[WatchSync] skipped: not paired")
            return
        }

        print(
            "[WatchSync] iPhone sync state paired=\(session.isPaired) watchInstalled=\(session.isWatchAppInstalled) reachable=\(session.isReachable)"
        )

        let context = makeContext()
        let hasAddress = (context[ContextKey.hasAddress] as? Bool) ?? false
        let hasSnapshot = (context[ContextKey.hasSnapshot] as? Bool) ?? false

        do {
            try session.updateApplicationContext(context)
            logger.info(
                "Watch sync pushed. hasAddress=\(hasAddress, privacy: .public), hasSnapshot=\(hasSnapshot, privacy: .public)"
            )
            print("[WatchSync] pushed context hasAddress=\(hasAddress) hasSnapshot=\(hasSnapshot)")
        } catch {
            logger.error("Watch sync failed: \(error.localizedDescription, privacy: .public)")
            print("[WatchSync] context push failed: \(error.localizedDescription)")
        }

        // Queue an additional background transfer as fallback if applicationContext gets missed.
        session.transferUserInfo(context)
        print("[WatchSync] queued userInfo transfer")

        // If watch is currently reachable, reply instantly with fresh data.
        if session.isReachable {
            session.sendMessage(context, replyHandler: nil) { [logger] error in
                logger.error("Watch sync reachable send failed: \(error.localizedDescription, privacy: .public)")
                print("[WatchSync] reachable send failed: \(error.localizedDescription)")
            }
        }
    }

    private func makeContext() -> [String: Any] {
        let defaults = SharedDefaults.defaults
        let addressData = defaults.data(forKey: SharedDefaults.savedAddressKey)
        let snapshotData = defaults.data(forKey: SharedDefaults.widgetScheduleSnapshotKey)

        var context: [String: Any] = [
            ContextKey.version: 1,
            ContextKey.syncedAt: Date(),
            ContextKey.hasAddress: addressData != nil,
            ContextKey.hasSnapshot: snapshotData != nil
        ]

        if let addressData {
            context[ContextKey.addressData] = addressData
        }

        if let snapshotData {
            context[ContextKey.snapshotData] = snapshotData
        }

        return context
    }
}

extension WatchSyncManager: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            if let error {
                logger.error("Watch sync activation failed: \(error.localizedDescription, privacy: .public)")
                return
            }
            logger.info("Watch sync activated with state \(activationState.rawValue, privacy: .public).")
            syncFromSharedDefaults()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Task { @MainActor in
            session.activate()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            logger.info("Watch reachability changed: reachable=\(session.isReachable, privacy: .public)")
            if session.isReachable {
                syncFromSharedDefaults()
            }
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String : Any],
        replyHandler: @escaping ([String : Any]) -> Void
    ) {
        Task { @MainActor in
            let requested = (message[ContextKey.requestSync] as? Bool) ?? false
            guard requested else {
                replyHandler([:])
                return
            }

            let context = makeContext()
            replyHandler(context)
            logger.info("Watch requested sync and received immediate payload.")
            print("[WatchSync] replied to watch sync request")
        }
    }
}

#else

@MainActor
final class WatchSyncManager {
    static let shared = WatchSyncManager()
    private init() {}

    func activateIfNeeded() {}
    func syncFromSharedDefaults() {}
}

#endif
