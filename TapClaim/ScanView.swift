//
//  ScanView.swift
//  "Nearby" tab: live list of detected tags with Minor ID, RSSI and claim status.
//

import SwiftUI
import UIKit
import CoreLocation

struct ScanView: View {
    @EnvironmentObject private var scanner: BeaconScanner
    @EnvironmentObject private var store: ClaimStore
    @AppStorage(SettingsKey.currentUser) private var currentUser = TapClaimDefaults.demoUsers[0]

    @State private var claimTarget: TagRef?    // opens the Claim sheet
    @State private var detailTarget: TagRef?   // opens the item details

    var body: some View {
        NavigationStack {
            List {
                Section {
                    statusCard
                }

                if scanner.beacons.isEmpty {
                    Section {
                        emptyState
                    }
                } else {
                    Section {
                        ForEach(scanner.beacons) { beacon in
                            BeaconRow(beacon: beacon,
                                      item: store.item(for: beacon.minor),
                                      currentUser: currentUser,
                                      isNearest: beacon.minor == nearestMinor)
                                .contentShape(Rectangle())
                                .onTapGesture { open(beacon) }
                        }
                    } header: {
                        Text("Tags nearby (\(scanner.beacons.count))")
                    } footer: {
                        Text("Tap an available tag to claim it. To find which tag is which, hold your phone right next to it – it becomes NEAREST.")
                    }
                }
            }
            .navigationTitle("TapClaim")
            .sheet(item: $claimTarget) { target in
                ClaimSheet(minor: target.minor)
            }
            .navigationDestination(item: $detailTarget) { target in
                ItemDetailView(minor: target.minor)
            }
        }
    }

    /// The tag with the strongest signal (= probably the one in your hand).
    private var nearestMinor: Int? {
        scanner.beacons
            .filter { !$0.isStale }
            .max { $0.smoothedRSSI < $1.smoothedRSSI }?
            .minor
    }

    private func open(_ beacon: DetectedBeacon) {
        if store.item(for: beacon.minor) == nil {
            claimTarget = TagRef(minor: beacon.minor)    // available → claim it
        } else {
            detailTarget = TagRef(minor: beacon.minor)   // claimed → show who owns it
        }
    }

    // MARK: Status card

    @ViewBuilder
    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if scanner.isScanning && scanner.lastError == nil {
                    ProgressView()
                } else {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle).font(.headline)
                    Text("Signed in as \(currentUser)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if scanner.isDemo {
                Label("Demo mode: these tags are simulated. Turn it off in Profile to use real tags.",
                      systemImage: "theatermasks")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            if let error = scanner.lastError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if scanner.authorization == .denied || scanner.authorization == .restricted {
                Button("Open iPhone Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 4)
    }

    private var statusTitle: String {
        if scanner.isDemo { return "Scanning (demo)…" }
        if scanner.isScanning { return "Scanning the fridge for tags…" }
        if scanner.authorization == .notDetermined { return "Waiting for location permission" }
        return "Not scanning"
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("No tags found yet", systemImage: "magnifyingglass")
                .font(.headline)
            Text("• Bluetooth and Location Services are ON\n• Tags have a battery and are within a few metres\n• The UUID and Major in Profile match your tags\n• Using the Simulator? Turn on Demo mode in Profile")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - One row in the list

struct BeaconRow: View {
    let beacon: DetectedBeacon
    let item: ClaimedItem?
    let currentUser: String
    let isNearest: Bool

    var body: some View {
        HStack(spacing: 12) {
            TagIcon(minor: beacon.minor)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("\(TagInfo(minor: beacon.minor).name)  ·  Minor \(beacon.minor)")
                        .font(.headline)
                    if isNearest {
                        Text("NEAREST")
                            .font(.caption2.bold())
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.teal, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                status
                Text(beacon.isStale ? "Out of range" : TagInfo(minor: beacon.minor).model)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                SignalBars(level: beacon.isStale ? 0 : beacon.signalLevel)
                Text("\(beacon.rssi) dBm")
                    .font(.caption.monospacedDigit())
                Text(beacon.distanceText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .opacity(beacon.isStale ? 0.45 : 1)
    }

    @ViewBuilder
    private var status: some View {
        if let item {
            if item.isOwned(by: currentUser) {
                Label("Yours · \(item.foodName) · \(item.expiryText)", systemImage: "person.fill.checkmark")
                    .font(.subheadline)
                    .foregroundStyle(.blue)
            } else {
                Label("\(item.owner)'s · not yours", systemImage: "lock.fill")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
        } else {
            Label("Available · tap to claim", systemImage: "plus.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.green)
        }
    }
}
