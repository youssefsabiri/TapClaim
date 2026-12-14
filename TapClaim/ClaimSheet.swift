//
//  ClaimSheet.swift
//  Tagging: food name + expiry date → the tag becomes yours on every phone.
//

import SwiftUI

struct ClaimSheet: View {
    let minor: Int

    @EnvironmentObject private var claims: ClaimStore
    @Environment(\.dismiss) private var dismiss

    @State private var foodName = ""
    @State private var expiry = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    @State private var busy = false
    @State private var error: String?
    @FocusState private var nameFocused: Bool

    private struct QuickPick: Hashable { let title: String; let days: Int }
    private let quickPicks = [QuickPick(title: "Today", days: 0), QuickPick(title: "Tomorrow", days: 1),
                              QuickPick(title: "3 days", days: 3), QuickPick(title: "1 week", days: 7)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        TagBadge(minor: minor, size: 58)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Claim Tag \(minor)")
                                .font(.system(.title2, design: .rounded).weight(.heavy))
                                .foregroundStyle(Color.tsinghuaDeep)
                            Text("Clip it on your box, then tell us what's inside.")
                                .font(.subheadline)
                                .foregroundStyle(Color.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("What's the food?").font(.headline).foregroundStyle(Color.tsinghuaDeep)
                        TextField("e.g. Greek yogurt", text: $foodName)
                            .textInputAutocapitalization(.sentences)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .fieldStyle()
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("When does it expire?").font(.headline).foregroundStyle(Color.tsinghuaDeep)
                        HStack(spacing: 8) {
                            ForEach(quickPicks, id: \.self) { pick in
                                let selected = isSelected(days: pick.days)
                                Button(pick.title) { setExpiry(days: pick.days) }
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(selected ? AnyShapeStyle(LinearGradient.tsinghua) : AnyShapeStyle(Color.white),
                                                in: Capsule())
                                    .foregroundStyle(selected ? Color.white : Color.tsinghua)
                                    .buttonStyle(.plain)
                            }
                        }
                        DatePicker("Expiry date",
                                   selection: $expiry,
                                   in: Calendar.current.startOfDay(for: Date())...,
                                   displayedComponents: .date)
                            .card(padding: 14)
                    }

                    ErrorText(message: error)

                    Button {
                        Task { await claim() }
                    } label: {
                        if busy { ProgressView().tint(Color.white) } else { Text("Claim Tag \(minor)") }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(trimmed.isEmpty || busy)
                }
                .padding(24)
            }
            .plumBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear { nameFocused = true }
        }
        .tint(Color.tsinghua)
        .presentationDetents([.large])
    }

    private var trimmed: String { foodName.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func setExpiry(days: Int) {
        expiry = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
    }

    private func isSelected(days: Int) -> Bool {
        guard let target = Calendar.current.date(byAdding: .day, value: days, to: Date()) else { return false }
        return Calendar.current.isDate(target, inSameDayAs: expiry)
    }

    private func claim() async {
        busy = true
        error = nil
        do {
            try await claims.claim(minor: minor, foodName: trimmed, expiry: expiry)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}
