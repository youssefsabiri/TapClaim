//
//  ContentView.swift
//  Decides which screen to show (launch → welcome → reminder setup → main app),
//  and runs the background jobs of the main app: scanning, syncing, theft check,
//  and keeping reminders up to date.
//

import SwiftUI
import Combine

struct ContentView: View {
    @EnvironmentObject private var session: SessionStore

    var body: some View {
        Group {
            switch session.phase {
            case .launching: LaunchView()
            case .signedOut: WelcomeView()
            case .needsReminders: ReminderSetupView(isOnboarding: true)
            case .ready: MainTabView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.phase)
        .task { await session.start() }
    }
}

struct LaunchView: View {
    @EnvironmentObject private var session: SessionStore

    var body: some View {
        VStack(spacing: 20) {
            LogoMark(size: 96)
            if let error = session.launchError {
                Text(error)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.secondary)
                Button("Try again") { Task { await session.start() } }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: 220)
                Button("Log out") { Task { await session.signOut() } }
                    .foregroundStyle(Color.tsinghua)
            } else {
                ProgressView().tint(Color.tsinghua)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .plumBackground()
    }
}

struct MainTabView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var claims: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner
    @EnvironmentObject private var theftGuard: TheftGuard
    @Environment(\.scenePhase) private var scenePhase

    private let everySecond = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView {
            FridgeView()
                .tabItem { Label("Fridge", systemImage: "refrigerator") }
            MyFoodView()
                .tabItem { Label("My Food", systemImage: "fork.knife") }
                .badge(myClaims.filter { $0.daysLeft <= 1 }.count)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
        }
        .tint(Color.tsinghua)
        .onAppear {
            scanner.start()
            claims.startSyncing()
        }
        .onDisappear {
            scanner.stop()
            claims.reset()
            theftGuard.reset()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                scanner.start()
                claims.startSyncing()
                Task { await claims.refresh(); await updateReminders() }
            } else if phase == .background {
                claims.stopSyncing()
            }
        }
        .onReceive(everySecond) { _ in
            theftGuard.evaluate(beacons: scanner.beacons, claims: claims.claims, me: session.userId)
        }
        // Keep this phone's reminders in step with the user's claims and settings.
        .onChange(of: myClaims) { _, _ in Task { await updateReminders() } }
        .onChange(of: session.profile) { _, _ in Task { await updateReminders() } }
        .alert("This food belongs to someone else!",
               isPresented: Binding(get: { theftGuard.warning != nil },
                                    set: { if !$0 { theftGuard.warning = nil } }),
               presenting: theftGuard.warning) { _ in
            Button("OK, I'll put it back", role: .cancel) { theftGuard.warning = nil }
        } message: { warning in
            Text("\"\(warning.foodName)\" on Tag \(warning.minor) has been claimed by another resident. Please leave it in the fridge.")
        }
    }

    private var myClaims: [Claim] { claims.mine(session.userId) }

    private func updateReminders() async {
        guard let profile = session.profile else { return }
        await Reminders.reschedule(claims: myClaims, profile: profile)
    }
}
