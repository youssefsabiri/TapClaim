//
//  ProfileView.swift
//  Your name, phone, reminder preference and log out. Nothing technical.
//

import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var claims: ClaimStore

    @State private var editingReminders = false
    @State private var confirmLogout = false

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

    private func stat(_ value: String, _ label: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).foregroundStyle(Color.tsinghua)
            Text(value).font(.system(.title, design: .rounded).weight(.heavy)).foregroundStyle(Color.tsinghuaDeep)
            Text(label).font(.caption).foregroundStyle(Color.secondary)
        }
        .card()
    }
}
