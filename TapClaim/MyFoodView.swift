//
//  MyFoodView.swift
//  Everything you've claimed, soonest expiry first, with one-tap Untag.
//

import SwiftUI

struct MyFoodView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var claims: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner

    @State private var untagTarget: Claim?
    @State private var actionError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    PickupAlertBanner()
                    if mine.isEmpty {
                        emptyState
                    } else {
                        if !expired.isEmpty {
                            expiredBanner
                            ForEach(expired) { FoodCard(claim: $0, inRange: inRange($0), onUntag: untag($0)) }
                        }
                        if !fresh.isEmpty {
                            SectionTitle(text: expired.isEmpty ? "Soonest first" : "Still good")
                            ForEach(fresh) { FoodCard(claim: $0, inRange: inRange($0), onUntag: untag($0)) }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
            }
            .plumBackground()
            .navigationTitle("My Food")
            .refreshable { await claims.refresh() }
            .untagConfirmation(target: $untagTarget, error: $actionError)
        }
    }

    private var mine: [Claim] { claims.mine(session.userId) }
    private var expired: [Claim] { mine.filter(\.isExpired) }
    private var fresh: [Claim] { mine.filter { !$0.isExpired } }

    private func inRange(_ claim: Claim) -> Bool {
        scanner.beacons.contains { $0.minor == claim.tagMinor && !$0.isStale }
    }

    private func untag(_ claim: Claim) -> () -> Void {
        { untagTarget = claim }
    }

    private var expiredBanner: some View {
        Label("Past its date – please throw it away and untag.", systemImage: "trash.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.white)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, 6)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "refrigerator.fill")
                .font(.system(size: 54))
                .foregroundStyle(Color.tsinghua.opacity(0.85))
            Text("Nothing claimed yet").font(.title3.bold())
            Text("Clip a tag on your food, then open the Fridge tab and tap the tag to claim it.")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 30)
        .frame(maxWidth: .infinity)
        .card()
        .padding(.top, 20)
    }
}

struct FoodCard: View {
    let claim: Claim
    let inRange: Bool
    let onUntag: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            TagBadge(minor: claim.tagMinor, size: 44)
            VStack(alignment: .leading, spacing: 5) {
                Text(claim.foodName).font(.headline).lineLimit(1)
                Text("Tag \(claim.tagMinor) · best before \(claim.expiryDateText)")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                HStack(spacing: 8) {
                    ExpiryPill(claim: claim)
                    if inRange {
                        Label("Nearby", systemImage: "wave.3.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.tsinghua)
                    }
                }
            }
            Spacer(minLength: 6)
            Button(action: onUntag) {
                VStack(spacing: 3) {
                    Image(systemName: "tag.slash.fill").font(.title3)
                    Text("Untag").font(.caption2.weight(.bold))
                }
                .frame(width: 58, height: 54)
                .background(Color.plumSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(Color.tsinghua)
            }
            .buttonStyle(.plain)
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(claim.isExpired ? Color.red.opacity(0.6) : Color.clear, lineWidth: 1.5))
    }
}
