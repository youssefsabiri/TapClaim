//
//  ReminderSetupView.swift
//  Last sign-up step (and editable later from Profile):
//  "When should we remind you before your food expires?"
//

import SwiftUI

struct ReminderSetupView: View {
    /// true during sign-up, false when opened from Profile.
    var isOnboarding: Bool

    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss

    private enum Choice: Hashable { case sameDay, oneDay, threeDays, oneWeek, custom }

    @State private var choice: Choice = .oneDay
    @State private var customDays = 2
    @State private var time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if isOnboarding {
                        Text("STEP 2 OF 2")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(Color.tsinghua)
                    }
                    Text("When should we remind you?")
                        .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                        .foregroundStyle(Color.tsinghuaDeep)
                    Text("We'll send one reminder for each food you claim, before it expires.")
                        .foregroundStyle(Color.secondary)

                    VStack(spacing: 10) {
                        option(.sameDay, "On the expiry day", "Morning of the day it expires", "sun.max.fill")
                        option(.oneDay, "1 day before", "The day before it expires", "1.circle.fill")
                        option(.threeDays, "3 days before", "Plenty of time to plan meals", "3.circle.fill")
                        option(.oneWeek, "1 week before", "For long-lasting food", "calendar")
                        option(.custom, "Custom", "Choose the number of days", "slider.horizontal.3")
                        if choice == .custom {
                            Stepper(value: $customDays, in: 0...30) {
                                Text(customDays == 0 ? "On the expiry day" : "\(customDays) day\(customDays == 1 ? "" : "s") before")
                                    .font(.headline)
                            }
                            .card()
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("At what time?").font(.headline).foregroundStyle(Color.tsinghuaDeep)
                        DatePicker("Reminder time", selection: $time, displayedComponents: .hourAndMinute)
                            .font(.body)
                            .card()
                    }

                    Label("If something is already past its date, we'll remind you every 12 hours to throw it away and untag it.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.orange)

                    ErrorText(message: error)

                    Button {
                        Task { await save() }
                    } label: {
                        if busy { ProgressView().tint(Color.white) } else { Text(isOnboarding ? "Finish" : "Save") }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(busy)
                }
                .padding(24)
            }
            .plumBackground()
            .toolbar {
                if !isOnboarding {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Log out") { Task { await session.signOut() } }
                    }
                }
            }
            .onAppear(perform: loadCurrent)
        }
        .tint(Color.tsinghua)
    }

    private func option(_ value: Choice, _ title: String, _ subtitle: String, _ icon: String) -> some View {
        let selected = choice == value
        return Button {
            withAnimation(.snappy) { choice = value }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(selected ? Color.white : Color.tsinghua)
                    .frame(width: 42, height: 42)
                    .background(selected ? AnyShapeStyle(LinearGradient.tsinghua) : AnyShapeStyle(Color.plumSoft),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Color.primary)
                    Text(subtitle).font(.caption).foregroundStyle(Color.secondary)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Color.tsinghua : Color.gray.opacity(0.4))
            }
            .padding(14)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(selected ? Color.tsinghua : Color.clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }

    private var daysBefore: Int {
        switch choice {
        case .sameDay: return 0
        case .oneDay: return 1
        case .threeDays: return 3
        case .oneWeek: return 7
        case .custom: return customDays
        }
    }

    private var minutes: Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        return (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
    }

    private func loadCurrent() {
        guard let profile = session.profile, profile.remindersSet else { return }
        switch profile.remindDaysBefore {
        case 0: choice = .sameDay
        case 1: choice = .oneDay
        case 3: choice = .threeDays
        case 7: choice = .oneWeek
        default:
            choice = .custom
            customDays = profile.remindDaysBefore
        }
        time = Calendar.current.date(bySettingHour: profile.remindMinutes / 60,
                                     minute: profile.remindMinutes % 60, second: 0, of: Date()) ?? time
    }

    private func save() async {
        busy = true
        error = nil
        do {
            try await session.saveReminders(daysBefore: daysBefore, minutes: minutes)
            if !isOnboarding { dismiss() }
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}
