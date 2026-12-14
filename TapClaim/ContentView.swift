//
//  ContentView.swift
//  The tab bar (Nearby · My Food · Profile), plus the global theft warning popup.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner
    @EnvironmentObject private var theftGuard: TheftGuard

    @AppStorage(SettingsKey.currentUser) private var currentUser = TapClaimDefaults.demoUsers[0]
    @AppStorage(SettingsKey.beaconUUID) private var beaconUUID = TapClaimDefaults.beaconUUID
    @AppStorage(SettingsKey.majorFilter) private var majorFilter = TapClaimDefaults.fridgeMajor
    @AppStorage(SettingsKey.demoMode) private var demoMode = false
    @AppStorage(SettingsKey.theftThreshold) private var theftThreshold = TapClaimDefaults.theftThreshold
    @AppStorage(SettingsKey.theftWarningsOn) private var theftWarningsOn = true

    var body: some View {
        TabView {
            ScanView()
                .tabItem { Label("Nearby", systemImage: "dot.radiowaves.left.and.right") }

            MyFoodView()
                .tabItem { Label("My Food", systemImage: "refrigerator") }
                .badge(expiringSoonCount)

            SettingsView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
        }
        .onAppear(perform: restartScanner)
        .onChange(of: beaconUUID) { _, _ in restartScanner() }
        .onChange(of: majorFilter) { _, _ in restartScanner() }
        .onChange(of: demoMode) { _, _ in restartScanner() }
        .onChange(of: currentUser) { _, _ in theftGuard.reset() }
        // Every time the scanner publishes new signal strengths, run the ownership check.
        .onChange(of: scanner.beacons) { _, newBeacons in
            theftGuard.evaluate(beacons: newBeacons,
                                store: store,
                                currentUser: currentUser,
                                threshold: theftThreshold,
                                enabled: theftWarningsOn)
        }
        .alert("Warning: This item belongs to someone else!",
               isPresented: warningIsShown,
               presenting: theftGuard.activeWarning) { _ in
            Button("OK, I'll leave it", role: .cancel) { theftGuard.activeWarning = nil }
        } message: { warning in
            Text("\(TagInfo(minor: warning.minor).name) (\(warning.foodName)) is claimed by \(warning.owner).\nSignal: \(warning.rssi) dBm – you are very close to it.")
        }
    }

    private var warningIsShown: Binding<Bool> {
        Binding(get: { theftGuard.activeWarning != nil },
                set: { if !$0 { theftGuard.activeWarning = nil } })
    }

    private var expiringSoonCount: Int {
        store.items(ownedBy: currentUser).filter { $0.daysLeft <= 1 }.count
    }

    private func restartScanner() {
        scanner.start(uuidString: beaconUUID,
                      major: majorFilter == 0 ? nil : majorFilter,
                      demo: demoMode)
    }
}
