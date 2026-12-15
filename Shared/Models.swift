//
//  Models.swift
//  Data that comes from (and goes to) the Supabase database.
//

import Foundation
import SwiftUI

/// A user's profile row (table `profiles`). Only the user themself can read it.
struct Profile: Codable, Equatable {
    let id: UUID
    var fullName: String?
    var phone: String?
    /// Days before the expiry date to send the reminder (0 = on the day).
    var remindDaysBefore: Int
    /// Time of day for reminders, in minutes after midnight (540 = 09:00).
    var remindMinutes: Int
    /// False until the user finishes the reminder step of sign-up.
    var remindersSet: Bool

    var firstName: String {
        let name = (fullName ?? "").trimmingCharacters(in: .whitespaces)
        return name.split(separator: " ").first.map(String.init) ?? "there"
    }

    var initials: String {
        let parts = (fullName ?? "?").split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    var reminderSummary: String {
        let time = ReminderFormat.timeText(minutes: remindMinutes)
        switch remindDaysBefore {
        case 0: return "On the expiry day at \(time)"
        case 1: return "1 day before, at \(time)"
        case 7: return "1 week before, at \(time)"
        default: return "\(remindDaysBefore) days before, at \(time)"
        }
    }
}

/// One claimed tag (table `claims`). Everyone can see food + expiry, never the owner's name.
struct Claim: Codable, Identifiable, Equatable {
    var id: Int { tagMinor }
    let tagMinor: Int
    let ownerId: UUID
    var foodName: String
    /// "yyyy-MM-dd"
    var expiryDate: String
    var claimedAt: String?
    /// Offered to the floor: anyone may take it.
    var isFree: Bool = false

    var expiry: Date { DayFormat.date(from: expiryDate) ?? Date() }

    /// Whole days until expiry: 0 = today, negative = expired.
    var daysLeft: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let day = calendar.startOfDay(for: expiry)
        return calendar.dateComponents([.day], from: today, to: day).day ?? 0
    }

    var isExpired: Bool { daysLeft < 0 }

    var expiryText: String {
        switch daysLeft {
        case ..<0: return "Expired"
        case 0: return "Expires today"
        case 1: return "Expires tomorrow"
        default: return "\(daysLeft) days left"
        }
    }

    var expiryColor: Color {
        if daysLeft < 0 { return .red }
        if daysLeft <= 1 { return .orange }
        return .fresh
    }

    var expiryDateText: String {
        expiry.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}

/// A tag the phone can hear right now.
struct DetectedBeacon: Identifiable, Equatable {
    var id: Int { minor }
    let minor: Int
    var rssi: Int
    var smoothedRSSI: Double
    var lastSeen: Date
    var isStale: Bool = false

    var distance: Double { AppConfig.distance(forRSSI: smoothedRSSI) }

    var distanceText: String {
        if isStale { return "Out of range" }
        let d = distance
        if d < 0.5 { return "Right here" }
        if d < 2 { return String(format: "≈ %.1f m", d) }
        if d < 10 { return String(format: "≈ %.0f m", d) }
        return "Far away"
    }

    /// 0–4 bars, like the phone's own signal icon.
    var bars: Int {
        if isStale { return 0 }
        if smoothedRSSI >= -60 { return 4 }
        if smoothedRSSI >= -70 { return 3 }
        if smoothedRSSI >= -80 { return 2 }
        return 1
    }
}

/// "Someone picked up your food" – only the owner can read these.
struct ClaimAlert: Codable, Identifiable, Equatable {
    let id: Int
    let tagMinor: Int
    let foodName: String
    let createdAt: String
    /// "pickup" (someone held it) or "taken_free" (someone took food you offered).
    var kind: String = "pickup"

    var isTakenFree: Bool { kind == "taken_free" }

    var message: String {
        isTakenFree
            ? "Someone took your free \(foodName) at \(whenText). Thanks for sharing!"
            : "\(foodName) (Tag \(tagMinor)) was picked up at \(whenText)"
    }

    var date: Date { TimestampFormat.date(from: createdAt) ?? Date() }

    var whenText: String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }
}

enum TimestampFormat {
    /// Parses Postgres timestamps like 2026-12-15T15:30:12.123456+00:00
    static func date(from string: String) -> Date? {
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        let withoutFraction = string.replacingOccurrences(of: "\\.\\d+", with: "", options: .regularExpression)
        return plain.date(from: withoutFraction)
    }
}

/// A co-owner of a shared item. Visible only to that co-owner and to the item's owner.
struct ClaimShare: Codable, Equatable {
    let tagMinor: Int
    let userId: UUID
    let displayName: String?
}

/// What happened to a food when it was untagged (private, for the weekly summary).
enum FoodOutcome: String, Codable {
    case eaten, wasted, shared
}

struct FoodLogEntry: Codable, Identifiable, Equatable {
    let id: Int
    let foodName: String
    let outcome: FoodOutcome
    let loggedAt: String

    var date: Date { TimestampFormat.date(from: loggedAt) ?? Date() }
}

// MARK: - Date helpers

enum DayFormat {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(from string: String) -> Date? { formatter.date(from: string) }
    static func string(from date: Date) -> String { formatter.string(from: date) }
}

enum ReminderFormat {
    static func timeText(minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }
}
