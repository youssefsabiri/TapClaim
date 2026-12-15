//
//  WatchScreens.swift  (Apple Watch)
//  The three swipeable screens and the claim screen.
//

import SwiftUI

// MARK: - Nearby

struct NearbyScreen: View {
    @EnvironmentObject private var session: WatchSession
    @EnvironmentObject private var claims: ClaimStore
    @EnvironmentObject private var scanner: WatchBeaconScanner

    @State private var untagTarget: Claim?

    var body: some View {
        NavigationStack {
            List {
                if let problem = scanner.problem {
                    Label(problem, systemImage: "antenna.radiowaves.left.and.right.slash")
                        .font(.footnote)
                        .foregroundStyle(Color.orange)
                }
                if scanner.beacons.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.title2)
                            .foregroundStyle(Color.tsinghuaLight)
                            .symbolEffect(.variableColor.iterative, options: .repeating)
                        Text("Looking for tags…").font(.footnote)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                ForEach(scanner.beacons) { beacon in
                    row(for: beacon)
                }
            }
            .navigationTitle("Nearby")
            .watchUntagConfirmation(target: $untagTarget)
        }
    }

    @ViewBuilder
    private func row(for beacon: DetectedBeacon) -> some View {
        let claim = claims.claim(for: beacon.minor)
        let mine = claim.map { claims.isMine($0, session.userId) } ?? false
        let content = WatchTagRow(beacon: beacon, claim: claim, isMine: mine, isNearest: beacon.minor == nearestMinor)

        if claim == nil {
            NavigationLink { WatchClaimView(minor: beacon.minor) } label: { content }
        } else if mine {
            Button { untagTarget = claim } label: { content }
        } else {
            content.opacity(0.55)
        }
    }

    private var nearestMinor: Int? {
        scanner.beacons.filter { !$0.isStale }.max { $0.smoothedRSSI < $1.smoothedRSSI }?.minor
    }
}

struct WatchTagRow: View {
    let beacon: DetectedBeacon
    let claim: Claim?
    let isMine: Bool
    let isNearest: Bool

    var body: some View {
        HStack(spacing: 8) {
            TagBadge(minor: beacon.minor, size: 30, dimmed: claim != nil && !isMine)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text("Tag \(beacon.minor)").font(.headline)
                    if isNearest {
                        Image(systemName: "location.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.tsinghuaLight)
                    }
                }
                status
            }
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 2) {
                SignalBars(bars: beacon.bars)
                Text(beacon.distanceText)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var status: some View {
        if let claim {
            if isMine {
                Text("Yours · \(claim.foodName)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.mine)
                    .lineLimit(1)
                Text("Tap to untag")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
            } else {
                Text("🔒 \(claim.foodName)")
                    .font(.caption2)
                    .lineLimit(1)
                Text(claim.expiryText)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
            }
        } else {
            Text("Available")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.green)
        }
    }
}

// MARK: - Claim by voice (watch dictation) with quick-date fallback

struct WatchClaimView: View {
    let minor: Int

    @EnvironmentObject private var claims: ClaimStore
    @Environment(\.dismiss) private var dismiss

    /// What the user dictated (or scribbled / typed) in the system input sheet.
    @State private var spoken = ""
    @State private var food = ""
    @State private var expiry: Date?
    @State private var busy = false
    @State private var error: String?

    private let options: [(title: String, days: Int)] = [("Today", 0), ("+1 day", 1), ("+3 days", 3), ("+7 days", 7)]

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if food.isEmpty {
                    // Tapping this opens the watch's dictation (Scribble and keyboard are there too).
                    TextField("🎤 Say food & date", text: $spoken)
                        .onChange(of: spoken) { _, newValue in
                            if !newValue.isEmpty { applySpoken() }
                        }
                    Text(spoken.isEmpty
                         ? "e.g. “Yogurt, expires Friday”"
                         : "Didn't catch the food name. Try again.")
                        .font(.footnote)
                        .foregroundStyle(spoken.isEmpty ? Color.secondary : Color.orange)
                        .multilineTextAlignment(.center)
                } else {
                    Text(food)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                    if let expiry {
                        Label(expiry.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)),
                              systemImage: "calendar")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.tsinghuaLight)
                        Button {
                            Task { await claim() }
                        } label: {
                            Text("Claim Tag \(minor)").bold()
                        }
                        .tint(Color.tsinghua)
                        .disabled(busy)
                        Text("Wrong date? Pick one:")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.secondary)
                    } else {
                        Text("When does it expire?")
                            .font(.footnote)
                            .foregroundStyle(Color.secondary)
                    }
                    ForEach(0..<options.count, id: \.self) { index in
                        Button(options[index].title) {
                            expiry = Calendar.current.date(byAdding: .day, value: options[index].days,
                                                           to: Calendar.current.startOfDay(for: Date()))
                        }
                        .tint(Color.tsinghuaLight)
                        .disabled(busy)
                    }
                    Button("Say again") {
                        spoken = ""
                        food = ""
                        expiry = nil
                    }
                    .font(.footnote)
                }

                if busy { ProgressView() }
                if let error {
                    Text(error).font(.footnote).foregroundStyle(Color.red)
                }
            }
        }
        .navigationTitle("Tag \(minor)")
    }

    private func applySpoken() {
        let result = ClaimParser.parse(spoken)
        food = result.food ?? ""
        expiry = result.date
    }

    private func claim() async {
        guard let expiry, !food.isEmpty else { return }
        busy = true
        error = nil
        do {
            try await claims.claim(minor: minor, foodName: food, expiry: expiry)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}

// MARK: - My Food

struct MyFoodScreen: View {
    @EnvironmentObject private var session: WatchSession
    @EnvironmentObject private var claims: ClaimStore
    @State private var untagTarget: Claim?

    var body: some View {
        NavigationStack {
            List {
                let mine = claims.mine(session.userId)
                if !claims.alerts.isEmpty {
                    Button {
                        Task { await claims.dismissAlerts() }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Picked up", systemImage: "hand.raised.fill")
                                .font(.footnote.weight(.bold))
                            ForEach(claims.alerts.prefix(3)) { alert in
                                Text(alert.isTakenFree ? "\(alert.foodName) taken (free) · \(alert.whenText)" : "\(alert.foodName) · \(alert.whenText)")
                                    .font(.system(size: 11))
                            }
                            Text("Tap to dismiss").font(.system(size: 10)).opacity(0.8)
                        }
                    }
                    .listRowBackground(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.85)))
                }
                if mine.isEmpty {
                    Text("Nothing claimed yet. Claim a tag on the Nearby screen.")
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                        .listRowBackground(Color.clear)
                }
                ForEach(mine) { claim in
                    Button { untagTarget = claim } label: {
                        HStack(spacing: 8) {
                            TagBadge(minor: claim.tagMinor, size: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(claim.foodName).font(.headline).lineLimit(1)
                                Text(claim.expiryText)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(claim.expiryColor)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "tag.slash")
                                .foregroundStyle(Color.tsinghuaLight)
                        }
                    }
                    .listRowBackground(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(claim.isExpired ? Color.red.opacity(0.25) : Color.gray.opacity(0.2))
                    )
                }
            }
            .navigationTitle("My Food")
            .watchUntagConfirmation(target: $untagTarget)
        }
    }
}

// MARK: - Me

struct MeScreen: View {
    @EnvironmentObject private var session: WatchSession
    @EnvironmentObject private var claims: ClaimStore
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    Text(session.profile?.initials ?? "?")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                        .frame(width: 50, height: 50)
                        .background(LinearGradient.tsinghua, in: Circle())
                    Text(session.profile?.fullName ?? "")
                        .font(.headline)
                    Text("\(claims.mine(session.userId).count) in the fridge")
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)

                    VStack(alignment: .leading, spacing: 2) {
                        Label("Reminders", systemImage: "bell.badge.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.tsinghuaLight)
                        Text(session.profile?.reminderSummary ?? "–")
                            .font(.footnote)
                        Text("Change it in the iPhone app.")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.gray.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Button("Log out of watch", role: .destructive) { confirmLogout = true }
                        .padding(.top, 4)
                }
            }
            .navigationTitle("Me")
            .confirmationDialog("Log out of the watch?", isPresented: $confirmLogout) {
                Button("Log out", role: .destructive) { session.logOut() }
            }
        }
    }
}

// MARK: - Untag confirmation

private struct WatchUntagConfirmation: ViewModifier {
    @Binding var target: Claim?
    @EnvironmentObject private var claims: ClaimStore
    @State private var error: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Untag \(target?.foodName ?? "this")?",
                                isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }),
                                titleVisibility: .visible,
                                presenting: target) { claim in
                Button("Untag", role: .destructive) {
                    Task {
                        do { try await claims.untag(minor: claim.tagMinor) }
                        catch { self.error = error.localizedDescription }
                    }
                }
            } message: { claim in
                Text("Tag \(claim.tagMinor) goes back to the shared pool.")
            }
            .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            }
    }
}

extension View {
    func watchUntagConfirmation(target: Binding<Claim?>) -> some View {
        modifier(WatchUntagConfirmation(target: target))
    }
}
