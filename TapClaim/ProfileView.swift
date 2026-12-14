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
