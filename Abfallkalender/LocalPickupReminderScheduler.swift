import Foundation
import OSLog
import UserNotifications

final class LocalPickupReminderScheduler: PickupReminderScheduling {
    static let shared = LocalPickupReminderScheduler()

    private let notificationCenter: UNUserNotificationCenter
    private let calendar: Calendar
    private let nowProvider: () -> Date
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.Abfallkalender", category: "LocalReminderScheduler")
    private let requestPrefix = "pickup-reminder"
    private let maxScheduledReminders = 64

    init(
        notificationCenter: UNUserNotificationCenter = .current(),
        calendar: Calendar = .current,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.notificationCenter = notificationCenter
        self.calendar = calendar
        self.nowProvider = nowProvider
    }

    func updateSchedule(
        address: AddressInput?,
        pickups: [WastePickup],
        isEnabled: Bool,
        reminderRules: [PickupReminderRule]
    ) async {
        guard !Task.isCancelled else {
            logger.info("Reminder reschedule skipped: task already cancelled before start.")
            print("[Reminders] skipped (task cancelled before start)")
            return
        }

        let removedCount = await clearPendingReminderRequests()
        guard !Task.isCancelled else {
            logger.info("Reminder reschedule cancelled after clearing pending notifications.")
            print("[Reminders] cancelled after clear")
            return
        }
        logger.info(
            "Reminder reschedule started: removed=\(removedCount, privacy: .public), enabled=\(isEnabled, privacy: .public), pickups=\(pickups.count, privacy: .public), rules=\(reminderRules.count, privacy: .public), hasAddress=\((address != nil), privacy: .public)"
        )
        let ruleText = reminderRules
            .map { "d\($0.dayOffset)@\($0.hour):\(String(format: "%02d", $0.minute))" }
            .joined(separator: ",")
        print(
            "[Reminders] reschedule started removed=\(removedCount) enabled=\(isEnabled) pickups=\(pickups.count) rules=\(reminderRules.count) [\(ruleText)] hasAddress=\(address != nil)"
        )

        guard isEnabled else {
            logger.info("Reminder scheduling skipped: reminders disabled.")
            print("[Reminders] skipped (disabled)")
            return
        }

        guard let address else {
            logger.info("Reminder scheduling skipped: no complete address available.")
            print("[Reminders] skipped (no complete address)")
            return
        }

        guard !pickups.isEmpty else {
            logger.info("Reminder scheduling skipped: no pickups available.")
            print("[Reminders] skipped (no pickups)")
            return
        }

        let normalizedRules = normalizeReminderRules(reminderRules)
        guard !normalizedRules.isEmpty else {
            logger.info("Reminder scheduling skipped: no reminder rules configured.")
            print("[Reminders] skipped (no reminder rules)")
            return
        }

        let authorizationGranted = await ensureAuthorization()
        guard !Task.isCancelled else {
            logger.info("Reminder reschedule cancelled after authorization check.")
            print("[Reminders] cancelled after authorization check")
            return
        }
        guard authorizationGranted else {
            logger.warning("Reminder scheduling skipped: notification permission missing.")
            print("[Reminders] skipped (permission missing)")
            return
        }

        let now = nowProvider()
        let groupedByDay = Dictionary(grouping: pickups) { calendar.startOfDay(for: $0.date) }
        let sortedDays = groupedByDay.keys.sorted()
        var candidates: [ReminderCandidate] = []
        for pickupDay in sortedDays {
            guard let dayPickups = groupedByDay[pickupDay] else { continue }
            for rule in normalizedRules {
                let reminderDate = reminderDateForPickupDay(
                    pickupDay,
                    dayOffset: rule.dayOffset,
                    hour: rule.hour,
                    minute: rule.minute
                )

                guard let reminderDate else {
                    logger.error("Skipping reminder: failed to compute reminder date for pickup day \(pickupDay.formatted(date: .abbreviated, time: .omitted), privacy: .public).")
                    print("[Reminders] skip day=\(pickupDay.formatted(date: .abbreviated, time: .omitted)) rule=d\(rule.dayOffset)@\(rule.hour):\(String(format: "%02d", rule.minute)) reason=no reminderDate")
                    continue
                }

                guard reminderDate > now else {
                    logger.info("Skipping reminder for \(pickupDay.formatted(date: .abbreviated, time: .omitted), privacy: .public): reminder date in the past (\(reminderDate.formatted(date: .abbreviated, time: .shortened), privacy: .public)).")
                    print(
                        "[Reminders] skip day=\(pickupDay.formatted(date: .abbreviated, time: .omitted)) rule=d\(rule.dayOffset)@\(rule.hour):\(String(format: "%02d", rule.minute)) reason=past reminderDate=\(reminderDate.formatted(date: .abbreviated, time: .shortened))"
                    )
                    continue
                }

                candidates.append(
                    ReminderCandidate(
                        pickupDay: pickupDay,
                        reminderDate: reminderDate,
                        rule: rule,
                        pickups: dayPickups
                    )
                )
            }
        }

        let sortedCandidates = candidates
            .sorted {
                if $0.reminderDate == $1.reminderDate {
                    return $0.pickupDay < $1.pickupDay
                }
                return $0.reminderDate < $1.reminderDate
            }
            .prefix(maxScheduledReminders)

        if candidates.count > maxScheduledReminders {
            logger.info(
                "Reminder scheduling limit reached (\(self.maxScheduledReminders, privacy: .public)) from \(candidates.count, privacy: .public) candidates."
            )
            print("[Reminders] limit reached max=\(maxScheduledReminders) candidates=\(candidates.count)")
        }

        var scheduledCount = 0
        for candidate in sortedCandidates {
            if Task.isCancelled {
                logger.info("Reminder reschedule cancelled while scheduling candidates.")
                print("[Reminders] cancelled while scheduling")
                break
            }

            let requestID = requestIdentifier(for: candidate)
            let content = notificationContent(
                for: candidate.pickups,
                address: address,
                pickupDay: candidate.pickupDay,
                rule: candidate.rule
            )
            var triggerDateComponents = calendar.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: candidate.reminderDate
            )
            triggerDateComponents.calendar = calendar
            triggerDateComponents.timeZone = calendar.timeZone
            let trigger = UNCalendarNotificationTrigger(dateMatching: triggerDateComponents, repeats: false)
            let request = UNNotificationRequest(identifier: requestID, content: content, trigger: trigger)

            do {
                try await notificationCenter.addRequest(request)
                scheduledCount += 1
                let types = Array(Set(candidate.pickups.map(\.type.title))).sorted().joined(separator: ", ")
                logger.info(
                    "Scheduled reminder id=\(requestID, privacy: .public), reminderDate=\(candidate.reminderDate.formatted(date: .abbreviated, time: .shortened), privacy: .public), pickupDate=\(candidate.pickupDay.formatted(date: .abbreviated, time: .omitted), privacy: .public), ruleOffset=\(candidate.rule.dayOffset, privacy: .public), types=\(types, privacy: .public)"
                )
                let nextTrigger = trigger.nextTriggerDate()?.formatted(date: .abbreviated, time: .shortened) ?? "nil"
                print(
                    "[Reminders] scheduled id=\(requestID) reminderDate=\(candidate.reminderDate.formatted(date: .abbreviated, time: .shortened)) pickupDate=\(candidate.pickupDay.formatted(date: .abbreviated, time: .omitted)) rule=d\(candidate.rule.dayOffset)@\(candidate.rule.hour):\(String(format: "%02d", candidate.rule.minute)) nextTrigger=\(nextTrigger) timezone=\(calendar.timeZone.identifier) types=\(types)"
                )
            } catch {
                logger.error("Failed scheduling reminder request \(requestID, privacy: .public): \(error.localizedDescription, privacy: .public)")
                print("[Reminders] failed id=\(requestID) error=\(error.localizedDescription)")
            }
        }

        logger.info("Reminder scheduling completed: \(scheduledCount, privacy: .public) notifications.")
        let pendingRequests = await notificationCenter.pendingRequests()
            .filter { $0.identifier.hasPrefix(requestPrefix) }
            .sorted { $0.identifier < $1.identifier }
        print(
            "[Reminders] completed scheduled=\(scheduledCount) pending=\(pendingRequests.count) max=\(maxScheduledReminders)"
        )
        for request in pendingRequests {
            if let calendarTrigger = request.trigger as? UNCalendarNotificationTrigger {
                let components = calendarTrigger.dateComponents
                let formatted = format(components: components)
                print("[Reminders] pending id=\(request.identifier) trigger=\(formatted)")
            } else {
                print("[Reminders] pending id=\(request.identifier) trigger=<non-calendar>")
            }
        }
    }

    private func ensureAuthorization() async -> Bool {
        let settings = await notificationCenter.notificationSettingsValue()
        logger.info("Notification authorization status: \(String(describing: settings.authorizationStatus.rawValue), privacy: .public)")
        print("[Reminders] authorization status=\(settings.authorizationStatus.rawValue)")
        print(
            "[Reminders] settings alert=\(settings.alertSetting.rawValue) sound=\(settings.soundSetting.rawValue) badge=\(settings.badgeSetting.rawValue)"
        )

        switch settings.authorizationStatus {
        case .authorized, .ephemeral, .provisional:
            return true
        case .denied:
            return false
        case .notDetermined:
            do {
                let options: UNAuthorizationOptions = [.alert, .badge, .sound]
                let granted = try await notificationCenter.requestAuthorization(options: options)
                print("[Reminders] authorization requested granted=\(granted)")
                return granted
            } catch {
                logger.error("Notification authorization request failed: \(error.localizedDescription, privacy: .public)")
                print("[Reminders] authorization request failed error=\(error.localizedDescription)")
                return false
            }
        @unknown default:
            return false
        }
    }

    private func reminderDateForPickupDay(_ pickupDay: Date, dayOffset: Int, hour: Int, minute: Int) -> Date? {
        guard let reminderDay = calendar.date(byAdding: .day, value: -dayOffset, to: pickupDay) else {
            return nil
        }

        var components = calendar.dateComponents([.year, .month, .day], from: reminderDay)
        components.hour = min(max(hour, 0), 23)
        components.minute = min(max(minute, 0), 59)
        components.second = 0
        return calendar.date(from: components)
    }

    private func notificationContent(
        for pickups: [WastePickup],
        address: AddressInput,
        pickupDay: Date,
        rule: PickupReminderRule
    ) -> UNMutableNotificationContent {
        let uniqueTypes = Array(Set(pickups.map(\.type))).sorted { $0.title < $1.title }
        let types = uniqueTypes.map { "\($0.title)" }.joined(separator: " · ")

        let content = UNMutableNotificationContent()
        content.title = reminderTitle(for: rule.dayOffset)
        content.body = types
        content.sound = .default
        content.threadIdentifier = "pickup-reminders"
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }
        return content
    }

    private func clearPendingReminderRequests() async -> Int {
        let requests = await notificationCenter.pendingRequests()
        let reminderIDs = requests
            .map(\.identifier)
            .filter { $0.hasPrefix(requestPrefix) }

        guard !reminderIDs.isEmpty else { return 0 }
        notificationCenter.removePendingNotificationRequests(withIdentifiers: reminderIDs)
        return reminderIDs.count
    }

    private func format(components: DateComponents) -> String {
        let year = components.year ?? 0
        let month = components.month ?? 0
        let day = components.day ?? 0
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        return String(format: "%04d-%02d-%02d %02d:%02d", year, month, day, hour, minute)
    }

    private func requestIdentifier(for candidate: ReminderCandidate) -> String {
        "\(requestPrefix).\(Int(candidate.pickupDay.timeIntervalSince1970)).d\(candidate.rule.dayOffset).h\(candidate.rule.hour).m\(candidate.rule.minute)"
    }

    private func reminderTitle(for dayOffset: Int) -> String {
        switch dayOffset {
        case 0:
            return "Abholung heute"
        case 1:
            return "Abholung morgen"
        default:
            return "Abholung in \(dayOffset) Tagen"
        }
    }

    private func normalizeReminderRules(_ rules: [PickupReminderRule]) -> [PickupReminderRule] {
        var seen = Set<String>()
        return rules
            .map(\.normalized)
            .filter { seen.insert($0.signature).inserted }
            .sorted { lhs, rhs in
                if lhs.dayOffset == rhs.dayOffset {
                    if lhs.hour == rhs.hour {
                        return lhs.minute < rhs.minute
                    }
                    return lhs.hour < rhs.hour
                }
                return lhs.dayOffset < rhs.dayOffset
            }
    }
}

private struct ReminderCandidate {
    let pickupDay: Date
    let reminderDate: Date
    let rule: PickupReminderRule
    let pickups: [WastePickup]
}

private extension WasteType {
    var reminderEmoji: String {
        switch self {
        case .restabfall:
            return "⚫️"
        case .leichtverpackung:
            return "🟡"
        case .bioabfall:
            return "🟢"
        case .papier:
            return "🔵"
        case .weihnachtsbaum:
            return "🎄"
        case .schadstoffmobil:
            return "⚠️"
        case .unknown:
            return "♻️"
        }
    }
}

private extension UNUserNotificationCenter {
    func notificationSettingsValue() async -> UNNotificationSettings {
        await withCheckedContinuation { continuation in
            getNotificationSettings { settings in
                continuation.resume(returning: settings)
            }
        }
    }

    func pendingRequests() async -> [UNNotificationRequest] {
        await withCheckedContinuation { continuation in
            getPendingNotificationRequests { requests in
                continuation.resume(returning: requests)
            }
        }
    }

    func addRequest(_ request: UNNotificationRequest) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            add(request) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}
