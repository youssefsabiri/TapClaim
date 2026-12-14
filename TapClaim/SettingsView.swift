//
//  SettingsView.swift
//  "Profile" tab: who you are, beacon settings, theft-warning sensitivity, demo mode.
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner

    @AppStorage(SettingsKey.currentUser) private var currentUser = TapClaimDefaults.demoUsers[0]
    @AppStorage(SettingsKey.beaconUUID) private var beaconUUID = TapClaimDefaults.beaconUUID
    @AppStorage(SettingsKey.majorFilter) private var majorFilter = TapClaimDefaults.fridgeMajor
    @AppStorage(SettingsKey.demoMode) private var demoMode = false
    @AppStorage(SettingsKey.theftThreshold) private var theftThreshold = TapClaimDefaults.theftThreshold
    @AppStorage(SettingsKey.theftWarningsOn) private var theftWarningsOn = true

    @State private var confirmDeleteAll = false

    var body: some View {
        NavigationStack {
            Form {
                // MARK: You
                Section {
                    TextField("Your name", text: $currentUser)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                    Picker("Switch user", selection: $currentUser) {
                        ForEach(TapClaimDefaults.demoUsers, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("You")
                } footer: {
                    Text("There are no accounts in this prototype. Switch user to show the theft warning on one phone: claim a tag as Youssef, switch to Melina, then hold that tag.")
                }

                // MARK: Beacon
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("iBeacon UUID").font(.caption).foregroundStyle(.secondary)
                        TextField("UUID", text: $beaconUUID)
                            .font(.system(.footnote, design: .monospaced))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        if UUID(uuidString: beaconUUID.trimmingCharacters(in: .whitespaces)) == nil {
                            Text("Not a valid UUID (format: 8-4-4-4-12 hex characters)")
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                    Stepper(value: $majorFilter, in: 0...65535) {
                        LabeledContent("Fridge (Major)", value: majorFilter == 0 ? "Any" : "\(majorFilter)")
                    }
                    Button("Restore default UUID") {
                        beaconUUID = TapClaimDefaults.beaconUUID
                        majorFilter = TapClaimDefaults.fridgeMajor
                    }
                } header: {
                    Text("Beacon settings")
                } footer: {
                    Text("Must match Slot 1 (iBeacon) on every tag. Major 0 = listen to every fridge.")
                }

                // MARK: Theft warning
                Section {
                    Toggle("Theft warning", isOn: $theftWarningsOn)
                    Stepper(value: $theftThreshold, in: -100 ... -30, step: 5) {
                        LabeledContent("Warn when stronger than", value: "\(theftThreshold) dBm")
                    }
                    .disabled(!theftWarningsOn)
                } header: {
                    Text("Ownership check")
                } footer: {
                    Text("Warns when a tag claimed by someone else is stronger than this. Your tags read about -55 dBm at 1 m, so -70 can fire from 2–4 m away; -60 ≈ arm's length, -50 ≈ in your hand. Test at the fridge and adjust.")
                }

                // MARK: Demo
                Section {
                    Toggle("Demo mode (simulated tags)", isOn: $demoMode)
                } footer: {
                    Text("Use this in the Xcode Simulator or when you don't have the tags with you. Tags 1–5 appear with random signal strength.")
                }

                // MARK: Tags
                Section("Your tag inventory") {
                    LabeledContent("Minor 1–3", value: "Black Holyiot · motion")
                    LabeledContent("Minor 4–9", value: "White Radioland B4")
                    LabeledContent("Claimed on this phone", value: "\(store.items.count)")
                }

                // MARK: Data
                Section {
                    Button("Delete all claims (all users)", role: .destructive) {
                        confirmDeleteAll = true
                    }
                    .disabled(store.items.isEmpty)
                }
            }
            .navigationTitle("Profile")
            .confirmationDialog("Delete all \(store.items.count) claims?",
                                isPresented: $confirmDeleteAll,
                                titleVisibility: .visible) {
                Button("Delete all", role: .destructive) { store.removeAll() }
            } message: {
                Text("Every tag goes back to Available. This can't be undone.")
            }
        }
    }
}
