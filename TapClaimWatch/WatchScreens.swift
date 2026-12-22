//
//  WatchScreens.swift  (Apple Watch)
//  Three swipeable screens (Nearby, My Food, Me) and the claim screen.
//
//  Claiming is one gesture: tap an available tag -> the watch's dictation opens
//  straight away -> say "Yogurt, expires Friday" -> confirm (turn the Digital
//  Crown to change the date) -> Claim. A success tap on the wrist confirms it.
//

import SwiftUI
import WatchKit

/// What the user said for a tag, used to open the confirmation screen.
struct SpokenClaim: Identifiable, Hashable {
    let minor: Int
    let text: String
    var id: String { "\(minor)-\(text)" }
}

// MARK: - Nearby

struct NearbyScreen: View {
    @EnvironmentObject private var session: WatchSession
    @EnvironmentObject private var claims: ClaimStore
    @EnvironmentObject private var scanner: WatchBeaconScanner

    @State private var untagTarget: Claim?
    @State private var takeTarget: Claim?
    @State private var spoken: SpokenClaim?

    var body: some View {
        NavigationStack {
            List {
                if let problem = scanner.problem {
                    Label(problem, systemImage: "antenna.radiowaves.left.and.right.slash")
                        .font(.footnote)
                        .foregroundStyle(Color.orange)
                }

                let free = claims.freeItems(for: session.userId)
                if !free.isEmpty {
                    Section("Free on your floor") {
                        ForEach(free) { claim in
                            Button { takeTarget = claim } label: { FreeRow(claim: claim) }
                                .listRowBackground(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.fresh.opacity(0.3)))
                        }
                    }
                }

                Section(free.isEmpty ? "" : "Tags near you") {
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
            }
            .navigationTitle("Nearby")
            .navigationDestination(item: $spoken) { claim in
                WatchClaimView(minor: claim.minor, initialSpoken: claim.text)
            }
            .watchUntagConfirmation(target: $untagTarget)
            .watchTakeConfirmation(target: $takeTarget)
        }
    }

    @ViewBuilder
    private func row(for beacon: DetectedBeacon) -> some View {
        let claim = claims.claim(for: beacon.minor)
        let mine = claim.map { claims.isMine($0, session.userId) } ?? false
        let content = WatchTagRow(beacon: beacon, claim: claim, isMine: mine, isNearest: beacon.minor == nearestMinor)

        if claim == nil {
            // One tap opens dictation directly (Scribble and keyboard are there too).
            TextFieldLink(prompt: Text("Food and expiry date")) {
                content
            } onSubmit: { text in
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { spoken = SpokenClaim(minor: beacon.minor, text: trimmed) }
            }
        } else if let claim, mine {
            Button { untagTarget = claim } label: { content }
        } else if let claim, claim.isFree {
            Button { takeTarget = claim } label: { content }
        } else {
            content.opacity(0.55)
        }
    }

    private var nearestMinor: Int? {
        scanner.beacons.filter { !$0.isStale }.max { $0.smoothedRSSI < $1.smoothedRSSI }?.minor
    }
}

private struct FreeRow: View {
    let claim: Claim
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "gift.fill").foregroundStyle(Color.white)
            VStack(alignment: .leading, spacing: 1) {
                Text(claim.foodName).font(.headline).lineLimit(1)
                Text("Tag \(claim.tagMinor) · \(claim.expiryText.lowercased())")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 0)
            Text("Take").font(.caption2.bold())
        }
    }
}

struct WatchTagRow: View {
    let beacon: DetectedBeacon
    let claim: Claim?
    let isMine: Bool
    let isNearest: Bool

    var body: some View {
        HStack(spacing: 8) {
            TagBadge(minor: beacon.minor, size: 30, dimmed: claim != nil && !isMine && !(claim?.isFree ?? false))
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
            } else if claim.isFree {
                Text("Free · \(claim.foodName)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.fresh)
                    .lineLimit(1)
                Text("Tap to take")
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
            Text("Available · tap & speak")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.green)
        }
    }
}

// MARK: - Claim confirmation (Digital Crown sets the date)

struct WatchClaimView: View {
    let minor: Int
    let initialSpoken: String

    @EnvironmentObject private var claims: ClaimStore
    @Environment(\.dismiss) private var dismiss

    @State private var heard = ""
    @State private var food = ""
    /// Days from today; nil until the parser found a date or the user picked one.
    @State private var daysAhead: Int?
    @State private var crown = 3.0
    @State private var busy = false
    @State private var error: String?
    @FocusState private var dateFocused: Bool

    private let quickDays: [(title: String, days: Int)] = [("Today", 0), ("Tmrw", 1), ("3 d", 3), ("1 wk", 7)]

    private var expiry: Date? {
        guard let daysAhead else { return nil }
        return Calendar.current.date(byAdding: .day, value: daysAhead, to: Calendar.current.startOfDay(for: Date()))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("“\(heard)”")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if food.isEmpty {
                    Text("I didn't catch the food name.")
                        .font(.footnote)
                        .foregroundStyle(Color.orange)
                        .multilineTextAlignment(.center)
                    TextFieldLink(prompt: Text("Food and expiry date")) {
                        Label("Say it again", systemImage: "mic.fill")
                    } onSubmit: { text in apply(text) }
                    .tint(Color.tsinghua)
                } else {
                    Text(food)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)

                    // Tap the date, then turn the Digital Crown to change it.
                    VStack(spacing: 2) {
                        Label(expiry.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
                              ?? "Set expiry",
                              systemImage: "calendar")
                            .font(.headline)
                            .foregroundStyle(expiry == nil ? Color.orange : Color.tsinghuaLight)
                        Text(dateFocused ? "Turn the crown" : "Tap, then turn the crown")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.secondary)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(dateFocused ? Color.tsinghuaLight : Color.gray.opacity(0.4), lineWidth: 1.5))
                    .focusable(true)
                    .focused($dateFocused)
                    .digitalCrownRotation($crown, from: 0, through: 60, by: 1, sensitivity: .low,
                                          isContinuous: false, isHapticFeedbackEnabled: true)
                    .onChange(of: crown) { _, value in
                        if dateFocused { daysAhead = Int(value.rounded()) }
                    }
                    .onTapGesture {
                        dateFocused = true
                        if daysAhead == nil { daysAhead = Int(crown) }
                    }

                    HStack(spacing: 4) {
                        ForEach(0..<quickDays.count, id: \.self) { index in
                            Button(quickDays[index].title) { setDays(quickDays[index].days) }
                                .font(.system(size: 11, weight: .semibold))
                                .buttonStyle(.bordered)
                                .tint(Color.tsinghuaLight)
                        }
                    }

                    Button {
                        Task { await claim() }
                    } label: {
                        Text("Claim Tag \(minor)").bold().frame(maxWidth: .infinity)
                    }
                    .tint(Color.tsinghua)
                    .disabled(busy || expiry == nil)

                    TextFieldLink(prompt: Text("Food and expiry date")) {
                        Label("Say again", systemImage: "mic")
                            .font(.footnote)
                    } onSubmit: { text in apply(text) }
                }

                if busy { ProgressView() }
                if let error {
                    Text(error).font(.footnote).foregroundStyle(Color.red)
                }
            }
        }
        .navigationTitle("Tag \(minor)")
        .onAppear { if heard.isEmpty { apply(initialSpoken) } }
    }

    private func setDays(_ days: Int) {
        daysAhead = days
        crown = Double(days)
    }

    private func apply(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        heard = trimmed
        let result = ClaimParser.parse(trimmed)
        food = result.food ?? ""
        if let date = result.date {
            let today = Calendar.current.startOfDay(for: Date())
            let days = Calendar.current.dateComponents([.day], from: today, to: Calendar.current.startOfDay(for: date)).day ?? 0
            setDays(max(0, min(60, days)))
        } else {
            daysAhead = nil
        }
        if !food.isEmpty { WKInterfaceDevice.current().play(.click) }
    }

    private func claim() async {
        guard let expiry, !food.isEmpty else { return }
        busy = true
        error = nil
        do {
            try await claims.claim(minor: minor, foodName: food, expiry: expiry)
            WKInterfaceDevice.current().play(.success)
            dismiss()
        } catch {
            WKInterfaceDevice.current().play(.failure)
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
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                let mine = claims.mine(session.userId)
                if !claims.alerts.isEmpty {
                    Button {
                        Task { await claims.dismissAlerts() }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Updates", systemImage: "bell.fill")
                                .font(.footnote.weight(.bold))
                            ForEach(claims.alerts.prefix(3)) { alert in
                                Text(alert.isTakenFree
                                     ? "\(alert.foodName) was taken (free) · \(alert.whenText)"
                                     : "\(alert.foodName) picked up · \(alert.whenText)")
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
                    let owner = claims.isOwner(claim, session.userId)
                    Button { untagTarget = claim } label: { MyFoodRow(claim: claim, isOwner: owner,
                                                                       sharedWith: claims.shareNames[claim.tagMinor] ?? []) }
                        .listRowBackground(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(claim.isExpired ? Color.red.opacity(0.25) : Color.gray.opacity(0.2))
                        )
                        .swipeActions {
                            if owner {
                                Button {
                                    Task { await toggleFree(claim) }
                                } label: {
                                    Label(claim.isFree ? "Keep" : "Free", systemImage: claim.isFree ? "xmark" : "gift")
                                }
                                .tint(claim.isFree ? Color.gray : Color.fresh)
                            }
                        }
                }
                if !mine.isEmpty {
                    Text("Swipe left on your item to offer it free.")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.secondary)
                        .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("My Food")
            .watchUntagConfirmation(target: $untagTarget)
            .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func toggleFree(_ claim: Claim) async {
        do {
            try await claims.setFree(minor: claim.tagMinor, free: !claim.isFree)
            WKInterfaceDevice.current().play(.success)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct MyFoodRow: View {
    let claim: Claim
    let isOwner: Bool
    let sharedWith: [String]

    var body: some View {
        HStack(spacing: 8) {
            TagBadge(minor: claim.tagMinor, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(claim.foodName).font(.headline).lineLimit(1)
                Text(claim.expiryText)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(claim.expiryColor)
                if claim.isFree {
                    Text("Offered free").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.fresh)
                } else if !isOwner {
                    Text("Shared with you").font(.system(size: 10)).foregroundStyle(Color.mine)
                } else if !sharedWith.isEmpty {
                    Text("Shared with \(sharedWith.joined(separator: ", "))")
                        .font(.system(size: 10)).foregroundStyle(Color.mine).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "tag.slash")
                .foregroundStyle(Color.tsinghuaLight)
        }
    }
}

// MARK: - Me

struct MeScreen: View {
    @EnvironmentObject private var session: WatchSession
    @EnvironmentObject private var claims: ClaimStore
    @State private var confirmLogout = false
    @State private var week: [FoodLogEntry] = []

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

                    VStack(alignment: .leading, spacing: 4) {
                        Label("This week", systemImage: "leaf.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.tsinghuaLight)
                        HStack {
                            tile(count(.eaten), "Eaten", Color.fresh)
                            tile(count(.shared), "Shared", Color.mine)
                            tile(count(.wasted), "Wasted", Color.orange)
                        }
                        Text("Only you see this.")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.gray.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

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
            .task { await loadWeek() }
            .onChange(of: claims.claims) { _, _ in Task { await loadWeek() } }
            .confirmationDialog("Log out of the watch?", isPresented: $confirmLogout) {
                Button("Log out", role: .destructive) { session.logOut() }
            }
        }
    }

    private func tile(_ value: Int, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text("\(value)").font(.system(.title3, design: .rounded).weight(.heavy)).foregroundStyle(color)
            Text(label).font(.system(size: 9)).foregroundStyle(Color.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func count(_ outcome: FoodOutcome) -> Int { week.filter { $0.outcome == outcome }.count }

    private func loadWeek() async {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Calendar.current.startOfDay(for: Date())
        week = await claims.foodLog(since: start)
    }
}

// MARK: - Untag confirmation ("I ate it" / "I threw it away")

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
                if claim.isExpired {
                    Button("I threw it away") { untag(claim, .wasted) }
                    Button("I ate it") { untag(claim, .eaten) }
                } else {
                    Button("I ate it") { untag(claim, .eaten) }
                    Button("I threw it away") { untag(claim, .wasted) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { claim in
                Text("Tag \(claim.tagMinor) goes back to the shared pool.")
            }
            .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            }
    }

    private func untag(_ claim: Claim, _ outcome: FoodOutcome) {
        Task {
            do {
                try await claims.untag(minor: claim.tagMinor, outcome: outcome)
                WKInterfaceDevice.current().play(.success)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - Take a free item

private struct WatchTakeConfirmation: ViewModifier {
    @Binding var target: Claim?
    @EnvironmentObject private var claims: ClaimStore
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Take \(target?.foodName ?? "this")?",
                                isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }),
                                titleVisibility: .visible,
                                presenting: target) { claim in
                Button("Take it") {
                    Task {
                        do {
                            let name = try await claims.takeFree(minor: claim.tagMinor)
                            WKInterfaceDevice.current().play(.success)
                            message = "\(name) is yours. Put Tag \(claim.tagMinor) back for others."
                        } catch {
                            message = error.localizedDescription
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { claim in
                Text("It's free from Tag \(claim.tagMinor). The owner will be thanked.")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
    }
}

extension View {
    func watchUntagConfirmation(target: Binding<Claim?>) -> some View {
        modifier(WatchUntagConfirmation(target: target))
    }

    func watchTakeConfirmation(target: Binding<Claim?>) -> some View {
        modifier(WatchTakeConfirmation(target: target))
    }
}
