//
//  ExpiryReminders.swift
//  Local notifications: "Use it soon: Greek yogurt" the morning before it expires.
//  (Matches the "Expiry reminders" feature in the design deck, without any server.)
//

import Foundation
import UserNotifications

enum ExpiryReminders {

    private static func identifier(for minor: Int) -> String { "tapclaim.expiry.\(minor)" }

    /// Schedules a reminder at 09:00 the day before expiry.
    /// If that time has already passed (e.g. food expires today), it fires in 10 seconds,
    /// which is handy for a live demo.
    static func schedule(for item: ClaimedItem) async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }

        let calendar = Calendar.current
        let expiryDay = calendar.startOfDay(for: item.expiryDate)
        var fireDate = Date().addingTimeInterval(10)
        if let dayBefore = calendar.date(byAdding: .day, value: -1, to: expiryDay),
           let nineAM = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: dayBefore),
           nineAM > Date() {
            fireDate = nineAM
        }

        let content = UNMutableNotificationContent()
        content.title = "Use it soon: \(item.foodName)"
        content.body = "Expires \(item.expiryDate.formatted(date: .abbreviated, time: .omitted)) · \(item.shelf) · \(TagInfo(minor: item.minor).name)"
        content.sound = .default

        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        let request = UNNotificationRequest(identifier: identifier(for: item.minor),
                                            content: content,
                                            trigger: trigger)
        try? await center.add(request)
    }

    static func cancel(minor: Int) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [identifier(for: minor)])
    }
}

/// Without this, iOS hides notifications while the app is open.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
