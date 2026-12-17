import Foundation
import OSLog
import UserNotifications

enum JourneyReminderResult: Equatable {
    case scheduled(Date)
    case tooSoon
    case denied
    case failed(String)
}

private let reminderSchedulerLog = Logger(subsystem: "com.teamkahaani.raaha", category: "RemindMe.Scheduler")

/// Schedules / updates local journey reminders via `UNUserNotificationCenter`.
enum JourneyReminderScheduler {
    private static let center = UNUserNotificationCenter.current()
    private static let idPrefix = "raaha.journey.reminder."

    /// Stable id for one planned trip (destination + departure instant).
    static func reminderIdentifier(destination: String, departure: Date) -> String {
        let stamp = Int(departure.timeIntervalSince1970)
        let slug = destination
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return "\(idPrefix)\(slug).\(stamp)"
    }

    /// Fire time is exactly 12 hours before departure. `nil` if that moment is already past.
    static func fireDate(for departure: Date, now: Date = Date()) -> Date? {
        let fire = departure.addingTimeInterval(-12 * 60 * 60)
        guard fire > now else { return nil }
        return fire
    }

    /// Whether a pending reminder already exists for this trip.
    static func hasPendingReminder(destination: String, departure: Date) async -> Bool {
        let identifier = reminderIdentifier(destination: destination, departure: departure)
        let pending = await center.pendingNotificationRequests()
        return pending.contains { $0.identifier == identifier }
    }

    /// Removes any pending RAAHA journey reminders, optionally keeping one identifier.
    static func removePendingJourneyReminders(keeping identifier: String? = nil) async {
        let pending = await center.pendingNotificationRequests()
        let stale = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(idPrefix) && $0 != identifier }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
    }

    /// Requests authorization if needed, then schedules (or replaces) the trip reminder.
    static func scheduleReminder(
        destination: String,
        departure: Date
    ) async -> JourneyReminderResult {
        guard let fire = fireDate(for: departure) else {
            reminderSchedulerLog.error("tooSoon — departure=\(departure, privacy: .public) now=\(Date(), privacy: .public)")
            return .tooSoon
        }

        let settings = await center.notificationSettings()
        reminderSchedulerLog.debug("auth status=\(String(describing: settings.authorizationStatus.rawValue), privacy: .public)")
        switch settings.authorizationStatus {
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                reminderSchedulerLog.debug("requestAuthorization granted=\(granted, privacy: .public)")
                guard granted else { return .denied }
            } catch {
                reminderSchedulerLog.error("requestAuthorization error=\(error.localizedDescription, privacy: .public)")
                return .failed(error.localizedDescription)
            }
        case .denied:
            reminderSchedulerLog.error("notifications denied")
            return .denied
        case .authorized, .provisional, .ephemeral:
            break
        @unknown default:
            break
        }

        // Re-check after the permission prompt — departure may have edged past the window.
        guard let fire = fireDate(for: departure) else {
            reminderSchedulerLog.error("tooSoon after auth — departure=\(departure, privacy: .public)")
            return .tooSoon
        }

        let identifier = reminderIdentifier(destination: destination, departure: departure)
        reminderSchedulerLog.debug("scheduling id=\(identifier, privacy: .public) fire=\(fire, privacy: .public)")

        // Replace any prior journey reminders so one trip never stacks duplicates,
        // and a changed destination/date updates to a single active reminder.
        await removePendingJourneyReminders(keeping: nil)

        let content = UNMutableNotificationContent()
        content.title = "Your RAAHA Journey Reminder"
        content.body = "Your planned journey to \(destination) is coming up in 12 hours. Get ready!"
        content.sound = .default
        content.userInfo = [
            "destination": destination,
            "departure": departure.timeIntervalSince1970
        ]

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: fire
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)

        do {
            try await center.add(request)
            // Confirm it was actually queued.
            let pending = await center.pendingNotificationRequests()
            let pendingIDs = pending.map(\.identifier)
            reminderSchedulerLog.debug("pending after add=\(pendingIDs.joined(separator: ","), privacy: .public)")
            guard pending.contains(where: { $0.identifier == identifier }) else {
                return .failed("The reminder could not be confirmed with the system.")
            }
            return .scheduled(fire)
        } catch {
            reminderSchedulerLog.error("center.add error=\(error.localizedDescription, privacy: .public)")
            return .failed(error.localizedDescription)
        }
    }
}
