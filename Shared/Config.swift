//
//  Config.swift
//  Every fixed setting of the TapClaim demo lives here.
//

import Foundation

enum AppConfig {

    // MARK: Supabase (the shared online database)
    // Project Settings → API in the Supabase dashboard. The anon key is meant to be public:
    // the database's row-level security rules decide what each user may read or change.
    static let supabaseURL = URL(string: "https://vnwnwggyijfrmnjxujrr.supabase.co")!
    static let supabaseAnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZud253Z2d5aWpmcm1uanh1anJyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTcyNTI3MTUsImV4cCI6MjExMjgyODcxNX0.ayaExR9uDomobQNgOgTDguD_jnRkJPpntv6VbeL95FQ"

    static var isConfigured: Bool { !supabaseAnonKey.hasPrefix("YOUR-") }

    // MARK: The fridge's tags (one fridge in this demo)
    static let beaconUUID = UUID(uuidString: "FDA50693-A4E2-4FB1-AFCF-C6EB07647825")!
    static let fridgeMajor: UInt16 = 1

    /// Apple Watch can't read iBeacon, so tags also send an Eddystone-UID signal (Slot 3):
    /// Namespace = first 10 bytes of the iBeacon UUID, Instance = tag number (e.g. 000000000001).
    static let eddystoneNamespace: [UInt8] = [0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1, 0xAF, 0xCF]

    // MARK: Distance estimate
    /// "RSSI at 1m" configured on the tags.
    static let rssiAtOneMetre = -55.0
    /// Indoor path-loss exponent, calibrated from our fridge test so that -68 dBm ≈ 2 m.
    static let pathLossExponent = 4.3

    /// Estimated distance in metres from a signal strength.
    static func distance(forRSSI rssi: Double) -> Double {
        pow(10, (rssiAtOneMetre - rssi) / (10 * pathLossExponent))
    }

    // MARK: "Picked up" check (theft nudge)
    // Being NEAR the fridge is normal; HOLDING someone's food is what matters.
    // Our fridge test: -39 dBm ≈ 10 cm, -52 dBm ≈ 70 cm. So ≥ -46 dBm ≈ within 30–40 cm,
    // i.e. the item is in your hand or you're reaching right to it.
    /// Someone else's tag must be at least this strong...
    static let theftRSSI = -46.0
    /// ...without interruption for this long.
    static let theftSeconds: TimeInterval = 3

    // MARK: Sync & reminders
    /// How often the app re-downloads claims while open (seconds).
    static let pollSeconds: UInt64 = 5
    /// Expired food: nag the owner every 12 hours until it is untagged.
    static let expiredNagInterval: TimeInterval = 12 * 3600
}
