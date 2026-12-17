import Foundation
import os
import UserNotifications

/// Local trip reminders keyed by destination and departure minute.
/// Opening a screen must not call `schedule` — that path is the only one that
/// asks for notification permission or adds a notification.
enum TripReminderScheduler {
    static let leadTime: TimeInterval = 12 * 60 * 60

    private static let log = Logger(subsystem: "com.teamkahaani.raaha", category: "TripReminder")

    /// Stable id for one planned departure. A different destination or clock time is a different trip.
    static func identifier(destination: String, departure: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: departure)
        let stamp = String(
            format: "%04d%02d%02d%02d%02d",
            parts.year ?? 0,
            parts.month ?? 0,
            parts.day ?? 0,
            parts.hour ?? 0,
            parts.minute ?? 0
        )
        let name = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        return "raaha.trip-reminder.\(stamp).\(name)"
    }

    /// Exactly 12 hours before departure, in absolute time.
    static func fireDate(departure: Date) -> Date {
        departure.addingTimeInterval(-leadTime)
    }

    static func hasReminder(destination: String, departure: Date) async -> Bool {
        let id = identifier(destination: destination, departure: departure)
        return await hasReminder(id: id)
    }

    /// Requests permission only when the system has not asked yet.
    /// Returns the fire date after one notification for this trip is stored.
    /// A second call for the same trip does not add another notification.
    static func schedule(destination: String, departure: Date) async -> Date? {
        let center = UNUserNotificationCenter.current()
        guard await ensureAuthorization(center) else {
            log.error("Notification permission was not granted")
            return nil
        }

        let id = identifier(destination: destination, departure: departure)
        let fire = fireDate(departure: departure)

        if await hasReminder(id: id) {
            log.info("Reminder already stored for \(id, privacy: .public)")
            return fire
        }

        let content = UNMutableNotificationContent()
        content.title = "Trip reminder"
        content.body = "Your journey to \(destination) leaves in 12 hours."
        content.sound = .default
        content.userInfo = [
            "tripID": id,
            "destination": destination,
            "departure": departure.timeIntervalSince1970,
            "fireDate": fire.timeIntervalSince1970
        ]

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: fire
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)

        do {
            try await center.add(request)
        } catch {
            log.error("Failed to schedule \(id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }

        guard await hasReminder(id: id) else {
            log.error("Notification center did not keep \(id, privacy: .public)")
            return nil
        }

        log.info("Scheduled \(id, privacy: .public) fire \(fire.timeIntervalSince1970, privacy: .public) departure \(departure.timeIntervalSince1970, privacy: .public)")
        return fire
    }

    private static func ensureAuthorization(_ center: UNUserNotificationCenter) async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            do {
                return try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                return false
            }
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    private static func hasReminder(id: String) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        if pending.contains(where: { $0.identifier == id }) {
            return true
        }
        let delivered = await center.deliveredNotifications()
        return delivered.contains { $0.request.identifier == id }
    }
}
