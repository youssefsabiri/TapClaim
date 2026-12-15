//
//  Reminders.swift
//  Expiry notifications, scheduled on the owner's own phone.
//
//  1. Heads-up: N days before expiry at the user's chosen time (from their profile).
//  2. Expired: from the day after the expiry date, every 12 hours, until untagged.
//
//  Everything is rescheduled whenever the claims or the user's settings change,
//  and each time the app is opened.
//

import Foundation
import UserNotifications

enum Reminders {
    private static let prefix = "tapclaim."
    /// iOS keeps at most 64 pending notifications per app, so we plan 6 nags (3 days)
    /// ahead per expired item; opening the app plans the next ones.
    private static let expiredNagsAhead = 6

    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func removeAll() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    static func reschedule(claims: [Claim], profile: Profile) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let calendar = Calendar.current
        let now = Date()

        for claim in claims {
            let expiryDay = calendar.startOfDay(for: claim.expiry)
            let tag = "Tag \(claim.tagMinor)"

            // 1. Heads-up reminder
            if let day = calendar.date(byAdding: .day, value: -profile.remindDaysBefore, to: expiryDay),
               let fire = calendar.date(byAdding: .minute, value: profile.remindMinutes, to: day),
               fire > now {
                let title: String
                switch profile.remindDaysBefore {
                case 0: title = "Eat it today: \(claim.foodName) 🍽️"
                case 1: title = "\(claim.foodName) expires tomorrow"
                default: title = "\(claim.foodName) expires in \(profile.remindDaysBefore) days"
                }
                await add(center, id: "\(prefix)soon.\(claim.tagMinor)", title: title,
                          body: "Best before \(claim.expiryDateText) · \(tag) in the fridge.", at: fire)
            }

            // 2. Expired: every 12 hours from the day after expiry, at the user's reminder time
            if let dayAfter = calendar.date(byAdding: .day, value: 1, to: expiryDay),
               var next = calendar.date(byAdding: .minute, value: profile.remindMinutes, to: dayAfter) {
                while next <= now { next += AppConfig.expiredNagInterval }
                for i in 0..<expiredNagsAhead {
                    let fire = next.addingTimeInterval(Double(i) * AppConfig.expiredNagInterval)
                    await add(center, id: "\(prefix)expired.\(claim.tagMinor).\(i)",
                              title: "⚠️ \(claim.foodName) has expired",
                              body: "Please throw it away and untag \(tag) in TapClaim so someone else can use it.",
                              at: fire)
                }
            }
        }
    }

    /// Show a notification right away (used for "someone picked up your food").
    static func notifyNow(id: String, title: String, body: String) async {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: "\(prefix)now.\(id)", content: content, trigger: nil))
    }

    private static func add(_ center: UNUserNotificationCenter, id: String, title: String, body: String, at date: Date) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

/// Lets notifications appear as banners even while TapClaim is open.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
