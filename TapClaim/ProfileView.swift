//
//  ProfileView.swift
//  Your name, phone, reminder preference and log out. Nothing technical.
//

import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var claims: ClaimStore
    @EnvironmentObject private var watchLink: WatchLink

    @State private var editingReminders = false
    @State private var confirmLogout = false
    @State private var connectingWatch = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        Text(session.profile?.initials ?? "?")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color.white)
                            .frame(width: 92, height: 92)
                            .background(LinearGradient.tsinghua, in: Circle())
                            .shadow(color: Color.tsinghua.opacity(0.3), radius: 12, y: 6)
                        Text(session.profile?.fullName ?? "")
                            .font(.title2.bold())
                        Text(session.profile?.phone ?? "")
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                    }
                    .padding(.vertical, 10)

                    HStack(spacing: 12) {
                        stat("\(mine.count)", "In the fridge", "refrigerator.fill")
                        stat("\(mine.filter { $0.daysLeft <= 1 }.count)", "Eat soon", "clock.fill")
                    }

                    WeeklySummaryCard()

                    Button { editingReminders = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "bell.badge.fill")
                                .font(.title3)
                                .foregroundStyle(Color.tsinghua)
                                .frame(width: 44, height: 44)
                                .background(Color.plumSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Expiry reminders").font(.headline).foregroundStyle(Color.primary)
                                Text(session.profile?.reminderSummary ?? "")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            Text("Change")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.tsinghua)
                        }
                        .card()
                    }
                    .buttonStyle(.plain)

                    watchCard

                    Button("Log out") { confirmLogout = true }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, 8)

                    Text("TapClaim · HCI prototype · Tsinghua University")
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .plumBackground()
            .navigationTitle("Profile")
            .sheet(isPresented: $editingReminders) {
                ReminderSetupView(isOnboarding: false)
            }
            .sheet(isPresented: $connectingWatch) {
                ConnectWatchSheet()
                    .presentationDetents([.medium])
            }
            .confirmationDialog("Log out of TapClaim?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Log out", role: .destructive) {
                    Task { await session.signOut() }
                }
                if WatchLink.shared.isLinked {
                    Button("Log out, keep watch signed in") {
                        Task { await session.signOut(keepWatch: true) }
                    }
                }
            } message: {
                Text("Your claimed food stays claimed. You won't get reminders on this phone until you log in again.")
            }
        }
    }

    private var mine: [Claim] { claims.mine(session.userId) }

    private var watchCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "applewatch")
                .font(.title3)
                .foregroundStyle(Color.tsinghua)
                .frame(width: 44, height: 44)
                .background(Color.plumSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Apple Watch").font(.headline)
                Text(watchStatus)
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
            }
            Spacer()
            if watchLink.isPaired {
                Button(watchLink.isLinked ? "Reconnect" : "Connect") { connectingWatch = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.tsinghua)
            }
        }
        .card()
    }

    private var watchStatus: String {
        if !watchLink.isPaired { return "No watch paired with this iPhone" }
        if !watchLink.isAppInstalled { return "Install TapClaim on the watch first" }
        return watchLink.isLinked ? "Connected – your watch is logged in" : "Not connected yet"
    }

    private func stat(_ value: String, _ label: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).foregroundStyle(Color.tsinghua)
            Text(value).font(.system(.title, design: .rounded).weight(.heavy)).foregroundStyle(Color.tsinghuaDeep)
            Text(label).font(.caption).foregroundStyle(Color.secondary)
        }
        .card()
    }
}


/// Asks for the password once, then logs the watch in.
struct ConnectWatchSheet: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var watchLink: WatchLink
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var show = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connect Apple Watch")
                .font(.system(.title2, design: .rounded).weight(.heavy))
                .foregroundStyle(Color.tsinghuaDeep)
            Text("Enter your password once. Your watch logs in automatically – no typing on the watch.")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
            PasswordField(placeholder: "Your password", text: $password, show: $show)
            ErrorText(message: error)
            Button {
                Task { await connect() }
            } label: {
                if busy { ProgressView().tint(Color.white) } else { Text("Connect watch") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(password.isEmpty || busy)
        }
        .padding(24)
        .plumBackground()
    }

    private func connect() async {
        guard let phone = session.profile?.phone else {
            error = "Couldn't find your phone number. Log out and in again."
            return
        }
        busy = true
        error = nil
        do {
            try await watchLink.link(phone: phone, password: password)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}


// MARK: - Weekly waste and savings summary (private, no penalties)

struct WeeklySummaryCard: View {
    @EnvironmentObject private var claims: ClaimStore
    @State private var entries: [FoodLogEntry] = []
    @State private var loaded = false

    /// Rough value of one item of dorm food, for the "kept out of the bin" estimate.
    private let yuanPerItem = 15

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("This week", systemImage: "leaf.fill")
                    .font(.headline)
                    .foregroundStyle(Color.tsinghuaDeep)
                Spacer()
                Text("Only you see this")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
            HStack(spacing: 10) {
                tile("\(count(.eaten, in: thisWeek))", "Eaten", Color.fresh)
                tile("\(count(.shared, in: thisWeek))", "Shared", Color.mine)
                tile("\(count(.wasted, in: thisWeek))", "Wasted", Color.orange)
            }
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Color.primary)
            let saved = count(.eaten, in: thisWeek) + count(.shared, in: thisWeek)
            if saved > 0 {
                Text("≈ ¥\(saved * yuanPerItem) of food kept out of the bin (rough estimate, ¥\(yuanPerItem) per item)")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
            if !lastFourWeeks.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Last 4 weeks").font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                    ForEach(lastFourWeeks, id: \.label) { week in
                        HStack(spacing: 8) {
                            Text(week.label).font(.caption).frame(width: 64, alignment: .leading)
                            GeometryReader { geo in
                                let total = max(1, week.eaten + week.shared + week.wasted)
                                HStack(spacing: 1) {
                                    Rectangle().fill(Color.fresh).frame(width: geo.size.width * CGFloat(week.eaten) / CGFloat(maxWeekTotal))
                                    Rectangle().fill(Color.mine).frame(width: geo.size.width * CGFloat(week.shared) / CGFloat(maxWeekTotal))
                                    Rectangle().fill(Color.orange).frame(width: geo.size.width * CGFloat(week.wasted) / CGFloat(maxWeekTotal))
                                }
                                .clipShape(Capsule())
                                .opacity(total > 0 ? 1 : 0.3)
                            }
                            .frame(height: 10)
                            Text("\(week.eaten + week.shared)/\(week.eaten + week.shared + week.wasted)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Color.secondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                    Text("Green eaten · blue shared · orange wasted. Numbers = used / total.")
                        .font(.caption2)
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .card()
        .task { await load() }
        .onChange(of: claims.claims) { _, _ in Task { await load() } }
    }

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.title, design: .rounded).weight(.heavy)).foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(Color.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Numbers

    private var weekStart: Date {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Calendar.current.startOfDay(for: Date())
    }

    private var thisWeek: [FoodLogEntry] { entries.filter { $0.date >= weekStart } }

    private func count(_ outcome: FoodOutcome, in list: [FoodLogEntry]) -> Int {
        list.filter { $0.outcome == outcome }.count
    }

    private struct Week { let label: String; let eaten: Int; let shared: Int; let wasted: Int }

    private var lastFourWeeks: [Week] {
        guard loaded, !entries.isEmpty else { return [] }
        return (0..<4).map { offset in
            let start = Calendar.current.date(byAdding: .day, value: -7 * offset, to: weekStart) ?? weekStart
            let end = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start
            let list = entries.filter { $0.date >= start && $0.date < end }
            let label = offset == 0 ? "This week" : start.formatted(.dateTime.day().month(.abbreviated))
            return Week(label: label, eaten: count(.eaten, in: list), shared: count(.shared, in: list), wasted: count(.wasted, in: list))
        }
    }

    private var maxWeekTotal: Int {
        max(1, lastFourWeeks.map { $0.eaten + $0.shared + $0.wasted }.max() ?? 1)
    }

    private var message: String {
        let eaten = count(.eaten, in: thisWeek), shared = count(.shared, in: thisWeek), wasted = count(.wasted, in: thisWeek)
        if eaten + shared + wasted == 0 { return "Nothing untagged yet this week. Your summary fills in as you eat, share or clear food." }
        if wasted == 0 { return "Nothing wasted this week. Nice work!" }
        if shared == 0 { return "\(wasted) item\(wasted == 1 ? "" : "s") went to waste. Offering food to your floor before it expires can help." }
        return "\(wasted) item\(wasted == 1 ? "" : "s") went to waste. Earlier reminders (Expiry reminders below) may help."
    }

    private func load() async {
        let since = Calendar.current.date(byAdding: .day, value: -28, to: weekStart) ?? weekStart
        entries = await claims.foodLog(since: since)
        loaded = true
    }
}
