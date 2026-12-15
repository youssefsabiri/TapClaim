//
//  TapClaimWatchApp.swift  (Apple Watch)
//  Minimal TapClaim for the wrist: Nearby · My Food · Me.
//  Uses the same Supabase database and the same claim/theft logic as the iPhone app.
//

import SwiftUI
import Combine
import WatchKit

@main
struct TapClaimWatchApp: App {
    @StateObject private var session = WatchSession()
    @StateObject private var claims = ClaimStore()
    @StateObject private var scanner = WatchBeaconScanner()
    @StateObject private var theftGuard = TheftGuard()

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environmentObject(session)
                .environmentObject(claims)
                .environmentObject(scanner)
                .environmentObject(theftGuard)
                .tint(Color.tsinghuaLight)
        }
    }
}

struct WatchRootView: View {
    @EnvironmentObject private var session: WatchSession

    var body: some View {
        if session.isLoggedIn {
            WatchMainView()
        } else {
            NotConnectedView()
        }
    }
}

/// Shown until the iPhone sends a login.
struct NotConnectedView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                LogoMark(size: 52)
                Text("TapClaim").font(.headline)
                Text("On your iPhone, open TapClaim → Profile → Connect Apple Watch.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.secondary)
            }
            .padding(.top, 6)
        }
    }
}

struct WatchMainView: View {
    @EnvironmentObject private var session: WatchSession
    @EnvironmentObject private var claims: ClaimStore
    @EnvironmentObject private var scanner: WatchBeaconScanner
    @EnvironmentObject private var theftGuard: TheftGuard
    @Environment(\.scenePhase) private var scenePhase

    private let everySecond = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView {
            NearbyScreen()
            MyFoodScreen()
            MeScreen()
        }
        .tabViewStyle(.verticalPage)
        .onAppear { startAll() }
        .onDisappear { stopAll() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { startAll() } else { stopAll() }
        }
        .onReceive(everySecond) { _ in
            theftGuard.evaluate(beacons: scanner.beacons, claims: claims.claims, me: session.userId,
                                sharedWithMe: claims.sharedWithMe)
        }
        .onChange(of: claims.alerts) { _, _ in
            if !claims.takeUnannouncedAlerts().isEmpty {
                WKInterfaceDevice.current().play(.notification)
            }
        }
        .fullScreenCover(item: $theftGuard.warning) { warning in
            TheftAlertView(warning: warning) { theftGuard.warning = nil }
        }
    }

    private func startAll() {
        theftGuard.onPickup = { [claims] claim in
            Task { await claims.reportPickup(claim) }
        }
        scanner.start()
        claims.startSyncing()
        Task { await session.loadProfile() }
    }

    private func stopAll() {
        scanner.stop()
        claims.stopSyncing()
    }
}

/// Full-screen theft warning (the wrist tap is played by TheftGuard).
struct TheftAlertView: View {
    let warning: TheftWarning
    let onDismiss: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Color.red)
                Text("Someone else's")
                    .font(.title3.bold())
                Text("\"\(warning.foodName)\" on Tag \(warning.minor) belongs to another resident. Its owner will see it was picked up.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                Button("I'll put it back", action: onDismiss)
                    .tint(Color.tsinghuaLight)
                    .padding(.top, 4)
            }
        }
    }
}
