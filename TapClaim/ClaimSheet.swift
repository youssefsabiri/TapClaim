//
//  ClaimSheet.swift
//  Tagging: enter Food Name + Expiry Date (and optionally shelf / shared owners)
//  to link this tag to the current user.
//

import SwiftUI

struct ClaimSheet: View {
    let minor: Int

    @EnvironmentObject private var store: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.currentUser) private var currentUser = TapClaimDefaults.demoUsers[0]

    @State private var foodName = ""
    @State private var expiryDate = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    @State private var shelf = TapClaimDefaults.shelves[0]
    @State private var sharedWithText = ""
    @State private var remindMe = true
    @FocusState private var nameFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        TagIcon(minor: minor, size: 48)
                        VStack(alignment: .leading) {
                            Text(TagInfo(minor: minor).name).font(.headline)
                            Text(TagInfo(minor: minor).model)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let beacon = scanner.beacons.first(where: { $0.minor == minor }) {
                                Text("Signal \(beacon.rssi) dBm · \(beacon.distanceText)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("Claiming as \(currentUser).")
                }

                Section("Food") {
                    TextField("Food name (e.g. Greek yogurt)", text: $foodName)
                        .textInputAutocapitalization(.sentences)
                        .focused($nameFocused)
                        .submitLabel(.done)

                    DatePicker("Expiry date",
                               selection: $expiryDate,
                               in: Calendar.current.startOfDay(for: Date())...,
                               displayedComponents: .date)

                    HStack {
                        Text("Quick pick").foregroundStyle(.secondary)
                        Spacer()
                        quickPick("Today", days: 0)
                        quickPick("+2d", days: 2)
                        quickPick("+1 wk", days: 7)
                    }
                }

                Section("Where in the fridge") {
                    Picker("Shelf", selection: $shelf) {
                        ForEach(TapClaimDefaults.shelves, id: \.self) { Text($0).tag($0) }
                    }
                }

                Section {
                    TextField("Shared with (optional), e.g. Arda, Melina", text: $sharedWithText)
                        .textInputAutocapitalization(.words)
                } footer: {
                    Text("People listed here also see it in My Food and won't get a theft warning for it.")
                }

                Section {
                    Toggle("Remind me before it expires", isOn: $remindMe)
                }
            }
            .navigationTitle("Claim food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Claim") { claim() }
                        .bold()
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear { nameFocused = true }
        }
    }

    private var trimmedName: String {
        foodName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func quickPick(_ title: String, days: Int) -> some View {
        Button(title) {
            expiryDate = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private func claim() {
        // Safety check: someone may have claimed it in the meantime.
        if let existing = store.item(for: minor), !existing.isOwned(by: currentUser) {
            dismiss()
            return
        }
        let shared = sharedWithText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let item = store.claim(minor: minor,
                               foodName: trimmedName,
                               expiryDate: expiryDate,
                               owner: currentUser,
                               sharedWith: shared,
                               shelf: shelf)
        if remindMe {
            Task { await ExpiryReminders.schedule(for: item) }
        }
        dismiss()
    }
}
