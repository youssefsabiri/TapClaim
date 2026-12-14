//
//  TapClaimApp.swift
//  TapClaim — smart tags for shared dorm fridges (HCI prototype)
//
//  This is the app's entry point. It creates the three shared "brains" of the app
//  once and hands them to every screen:
//    • ClaimStore   – who claimed which tag (saved in UserDefaults)
//    • BeaconScanner – finds nearby iBeacon tags with CoreLocation
//    • TheftGuard   – decides when to show the "not yours!" warning
//

import SwiftUI
import UserNotifications

@main
struct TapClaimApp: App {
    @StateObject private var store = ClaimStore()
    @StateObject private var scanner = BeaconScanner()
    @StateObject private var theftGuard = TheftGuard()

    /// Lets expiry reminders show as a banner even while the app is open.
    private let notificationDelegate = NotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(scanner)
                .environmentObject(theftGuard)
                .tint(.teal)
        }
    }
}
