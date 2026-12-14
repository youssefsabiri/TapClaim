//
//  ItemDetailView.swift
//  Details of one claimed tag, with the "Eaten / Untag" button for the owner.
//

import SwiftUI

struct ItemDetailView: View {
    let minor: Int

    @EnvironmentObject private var store: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.currentUser) private var currentUser = TapClaimDefaults.demoUsers[0]
    @State private var confirmUntag = false

    var body: some View {
        if let item = store.item(for: minor) {
            List {
                Section {
                    HStack(spacing: 14) {
                        TagIcon(minor: minor, size: 56)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.foodName).font(.title2.bold())
                            ExpiryBadge(item: item)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if !item.isOwned(by: currentUser) {
                    Section {
                        Label("This item belongs to \(item.owner). Please don't take it.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }

                Section("Details") {
                    LabeledContent("Owner", value: item.owner)
                    if !item.sharedWith.isEmpty {
                        LabeledContent("Shared with", value: item.sharedWith.joined(separator: ", "))
                    }
                    LabeledContent("Shelf", value: item.shelf)
                    LabeledContent("Expiry date",
                                   value: item.expiryDate.formatted(date: .abbreviated, time: .omitted))
                    LabeledContent("Claimed",
                                   value: item.claimedAt.formatted(.relative(presentation: .named)))
                    LabeledContent("Tag", value: "\(TagInfo(minor: minor).name) · \(TagInfo(minor: minor).model)")
                }

                Section("Live signal") {
                    if let beacon = scanner.beacons.first(where: { $0.minor == minor && !$0.isStale }) {
                        LabeledContent("RSSI", value: "\(beacon.rssi) dBm")
                        LabeledContent("Distance", value: beacon.distanceText)
                        LabeledContent("Proximity", value: beacon.proximity)
                    } else {
                        Text("Not detected right now").foregroundStyle(.secondary)
                    }
                }

                if item.isOwned(by: currentUser) {
                    Section {
                        Button(role: .destructive) {
                            confirmUntag = true
                        } label: {
                            Label("Eaten / Untag", systemImage: "tag.slash")
                        }
                    } footer: {
                        Text("Untagging removes the item from My Food and puts the tag back in the shared Available pool.")
                    }
                }
            }
            .navigationTitle(item.foodName)
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Untag \(item.foodName)?",
                                isPresented: $confirmUntag,
                                titleVisibility: .visible) {
                Button("Untag and return tag", role: .destructive) {
                    store.untag(minor: minor)
                    dismiss()
                }
            }
        } else {
            ContentUnavailableView {
                Label("\(TagInfo(minor: minor).name) is available", systemImage: "tag")
            } description: {
                Text("Nobody has claimed this tag.")
            }
        }
    }
}
