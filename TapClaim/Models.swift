//
//  Models.swift
//  The plain data types used everywhere in the app.
//

import Foundation
import SwiftUI

// MARK: - Default values (change these if your tags are set up differently)

enum TapClaimDefaults {
    /// The iBeacon UUID all TapClaim tags broadcast (Slot 1 on the black Holyiot tags).
    static let beaconUUID = "FDA50693-A4E2-4FB1-AFCF-C6EB07647825"
    /// Major = which fridge. 1 = your floor's fridge.
    static let fridgeMajor = 1
    /// Signal stronger than this (e.g. -60 is stronger than -70) counts as "in your hand".
    static let theftThreshold = -70
    /// Fake users so you can demo the theft warning on ONE phone.
    static let demoUsers = ["Youssef", "Melina", "Arda"]
    /// "RSSI at 1m" configured on the black Holyiot tags (Slot 1 → Parameters).
    static let rssiAtOneMetre = -55
    /// Shelf names from the design deck's "Which shelf?" screen.
    static let shelves = ["Shelf 1", "Shelf 2", "Shelf 3", "Drawer", "Door"]
}

/// Keys used for @AppStorage (small settings saved on the phone).
enum SettingsKey {
    static let currentUser = "tapclaim.currentUser"
    static let beaconUUID = "tapclaim.beaconUUID"
    static let majorFilter = "tapclaim.majorFilter"
    static let demoMode = "tapclaim.demoMode"
    static let theftThreshold = "tapclaim.theftThreshold"
    static let theftWarningsOn = "tapclaim.theftWarningsOn"
}

// MARK: - Physical tags

/// What we know about each physical tag, based on its Minor number.
/// Minors 1–3 = black Holyiot tags (have an accelerometer).
/// Minors 4–9 = white Radioland B4 tags (no accelerometer).
struct TagInfo {
    let minor: Int

    var name: String { "Tag #\(minor)" }
    var isBlack: Bool { (1...3).contains(minor) }

    var model: String {
        switch minor {
        case 1...3: return "Black Holyiot · motion sensor"
        case 4...9: return "White Radioland B4"
        default: return "Unknown tag"
        }
    }
}

/// Small helper so you can pass a tag around (for sheets and navigation).
struct TagRef: Identifiable, Hashable {
    let minor: Int
    var id: Int { minor }
}

// MARK: - A claimed food item

struct ClaimedItem: Identifiable, Codable, Equatable {
    var id: Int { minor }      // one tag = one item, so the Minor is the ID
    let minor: Int
    var foodName: String
    var expiryDate: Date
    var owner: String
    var sharedWith: [String]
    var shelf: String
    var claimedAt: Date

    /// True if `user` is the owner or one of the people it's shared with.
    func isOwned(by user: String) -> Bool {
        let me = user.normalizedName
        return owner.normalizedName == me || sharedWith.contains { $0.normalizedName == me }
    }

    /// Whole days until expiry (0 = today, negative = already expired).
    var daysLeft: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let expiry = calendar.startOfDay(for: expiryDate)
        return calendar.dateComponents([.day], from: today, to: expiry).day ?? 0
    }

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
        return .green
    }
}

// MARK: - A tag the phone can currently hear

struct DetectedBeacon: Identifiable, Equatable {
    var id: Int { minor }
    let major: Int
    let minor: Int
    /// Latest raw signal strength in dBm (closer to 0 = stronger = nearer).
    var rssi: Int
    /// Averaged signal, so the UI and warnings don't jump around.
    var smoothedRSSI: Double
    /// Apple's rough distance estimate in metres (-1 = unknown).
    var accuracy: Double
    var proximity: String
    var lastSeen: Date
    /// True when we haven't heard this tag for a few seconds.
    var isStale: Bool = false

    /// 0...1 for the signal-bars icon (-100 dBm = 0, -50 dBm = 1).
    var signalLevel: Double { min(1, max(0, (smoothedRSSI + 100) / 50)) }

    var distanceText: String {
        if accuracy < 0 { return "distance ?" }
        if accuracy < 1 { return String(format: "~%.1f m", accuracy) }
        return String(format: "~%.0f m", accuracy)
    }
}

extension String {
    /// "  Youssef " and "youssef" count as the same person.
    var normalizedName: String {
        trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
