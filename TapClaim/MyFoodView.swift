//
//  MyFoodView.swift
//  "My Food" dashboard: only the current user's items, sorted by expiry date.
//

import SwiftUI

struct MyFoodView: View {
    @EnvironmentObject private var store: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner
    @AppStorage(SettingsKey.currentUser) private var currentUser = TapClaimDefaults.demoUsers[0]

    var body: some View {
        NavigationStack {
            Group {
                if myItems.isEmpty {
                    ContentUnavailableView {
                        Label("No food claimed yet", systemImage: "refrigerator")
                    } description: {
                        Text("Open the Nearby tab, tap an available tag and claim your food.")
                    }
                } else {
                    List {
                        Section {
                            summary
                        }
                        Section("Soonest expiry first") {
                            ForEach(myItems) { item in
                                NavigationLink(value: TagRef(minor: item.minor)) {
                                    FoodRow(item: item, inRange: isInRange(item.minor))
                                }
                                .swipeActions {
                                    Button(role: .destructive) {
                                        store.untag(minor: item.minor)
                                    } label: {
                                        Label("Untag", systemImage: "tag.slash")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("My Food")
            .navigationDestination(for: TagRef.self) { ref in
                ItemDetailView(minor: ref.minor)
            }
        }
    }

    private var myItems: [ClaimedItem] {
        store.items(ownedBy: currentUser)
    }

    private func isInRange(_ minor: Int) -> Bool {
        scanner.beacons.contains { $0.minor == minor && !$0.isStale }
    }

    private var summary: some View {
        let soon = myItems.filter { $0.daysLeft <= 1 }.count
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(myItems.count) item\(myItems.count == 1 ? "" : "s") in the fridge")
                    .font(.headline)
                Text(soon == 0 ? "Nothing expiring soon 👍" : "\(soon) expiring today/tomorrow – eat these first")
                    .font(.subheadline)
                    .foregroundStyle(soon == 0 ? Color.secondary : Color.orange)
            }
            Spacer()
            Image(systemName: "person.crop.circle.fill")
            Text(currentUser).font(.subheadline)
        }
    }
}

struct FoodRow: View {
    let item: ClaimedItem
    let inRange: Bool

    var body: some View {
        HStack(spacing: 12) {
            TagIcon(minor: item.minor, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.foodName).font(.headline)
                Text("\(TagInfo(minor: item.minor).name) · \(item.shelf)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !item.sharedWith.isEmpty {
                    Text("Shared: \(([item.owner] + item.sharedWith).joined(separator: ", "))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                ExpiryBadge(item: item)
                Label(inRange ? "In range" : "Not detected",
                      systemImage: inRange ? "wave.3.right" : "wave.3.right.circle")
                    .font(.caption2)
                    .foregroundStyle(inRange ? Color.teal : Color.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
