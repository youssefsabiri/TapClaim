//
//  TapClaimApp.swift
//  TapClaim — smart tags for shared dorm fridges (HCI prototype, Tsinghua University)
//
//  Shared "brains" handed to every screen:
//    • SessionStore  – sign up / log in / profile & reminder settings (Supabase)
//    • ClaimStore    – which tag belongs to whom, synced between phones (Supabase)
//    • BeaconScanner – finds nearby tags with CoreLocation (iBeacon)
//    • TheftGuard    – warns when you hold someone else's food for 10 s
//

import SwiftUI
import UserNotifications

@main
struct TapClaimApp: App {
    @StateObject private var session = SessionStore()
    @StateObject private var claims = ClaimStore()
    @StateObject private var scanner = BeaconScanner()
    @StateObject private var theftGuard = TheftGuard()
    @StateObject private var watchLink = WatchLink.shared

    private let notificationDelegate = NotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(session)
                .environmentObject(claims)
                .environmentObject(scanner)
                .environmentObject(theftGuard)
                .environmentObject(watchLink)
                .tint(Color.tsinghua)
                .preferredColorScheme(.light)
        }
    }
}
