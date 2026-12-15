//
//  FridgeView.swift
//  Home tab: the tags your phone can hear right now.
//  • Available → tap to claim
//  • Yours (blue) → one-tap Untag next to the signal
//  • Someone else's → greyed out: food + expiry only, never the owner's name
//

import SwiftUI
import UIKit

struct FridgeView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var claims: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner

    @State private var claimTarget: TagRef?
    @State private var untagTarget: Claim?
    @State private var actionError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    PickupAlertBanner()

                    if let problem = scanner.problem {
                        problemCard(problem)
                    }

                    SectionTitle(text: "Tags near you")

                    if scanner.beacons.isEmpty {
                        searchingCard
                    } else {
                        ForEach(scanner.beacons) { beacon in
                            TagCard(beacon: beacon,
                                    claim: claims.claim(for: beacon.minor),
                                    me: session.userId,
                                    isNearest: beacon.minor == nearestMinor,
                                    onClaim: { claimTarget = TagRef(minor: beacon.minor) },
                                    onUntag: { untagTarget = claims.claim(for: beacon.minor) })
                        }
                        Text("Tip: hold your phone right next to a tag – it's marked NEAREST.")
                            .font(.footnote)
                            .foregroundStyle(Color.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .plumBackground()
            .navigationTitle("Fridge")
            .refreshable { await claims.refresh() }
            .sheet(item: $claimTarget) { target in
                ClaimSheet(minor: target.minor)
            }
            .untagConfirmation(target: $untagTarget, error: $actionError)
        }
    }

    private var nearestMinor: Int? {
        scanner.beacons.filter { !$0.isStale }.max { $0.smoothedRSSI < $1.smoothedRSSI }?.minor
    }

    // MARK: Pieces

    private var hero: some View {
        let mine = claims.mine(session.userId)
        let soon = mine.filter { $0.daysLeft <= 1 }.count
        return VStack(alignment: .leading, spacing: 10) {
            Text("Hi, \(session.profile?.firstName ?? "there") 👋")
                .font(.system(.title, design: .rounded).weight(.heavy))
            Text(mine.isEmpty
                 ? "Clip a tag on your food and tap it below to claim it."
                 : "You have \(mine.count) item\(mine.count == 1 ? "" : "s") in the fridge.")
                .font(.subheadline)
                .opacity(0.9)
            if soon > 0 {
                Label("\(soon) need\(soon == 1 ? "s" : "") eating soon", systemImage: "clock.badge.exclamationmark.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.18), in: Capsule())
            }
        }
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient.tsinghua, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.tsinghua.opacity(0.3), radius: 14, y: 8)
        .padding(.top, 4)
    }

    private var searchingCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(Color.tsinghua)
                .symbolEffect(.variableColor.iterative, options: .repeating)
            Text("Looking for tags…").font(.headline)
            Text("Stand near the fridge with Bluetooth on.")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .card()
    }

    private func problemCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(text, systemImage: "location.slash.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.orange)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color.tsinghua)
        }
        .card()
    }
}

// MARK: - One tag

struct TagCard: View {
    let beacon: DetectedBeacon
    let claim: Claim?
    let me: UUID?
    let isNearest: Bool
    let onClaim: () -> Void
    let onUntag: () -> Void

    private var isMine: Bool { claim != nil && claim?.ownerId == me }
    private var isOthers: Bool { claim != nil && !isMine }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            TagBadge(minor: beacon.minor, dimmed: isOthers)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text("Tag \(beacon.minor)").font(.headline)
                    if isNearest { Pill(text: "NEAREST") }
                }
                status
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 6) {
                SignalBars(bars: beacon.bars)
                Text(beacon.distanceText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.secondary)
                if isMine {
                    Button(action: onUntag) {
                        Label("Untag", systemImage: "tag.slash.fill")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.tsinghua, in: Capsule())
                            .foregroundStyle(Color.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(isMine ? Color.mine.opacity(0.5) : Color.clear, lineWidth: 1.5))
        .opacity(isOthers ? 0.6 : (beacon.isStale ? 0.75 : 1))
        .contentShape(Rectangle())
        .onTapGesture {
            if claim == nil { onClaim() }
        }
        .animation(.snappy, value: claim)
    }

    @ViewBuilder
    private var status: some View {
        if let claim {
            if isMine {
                HStack(spacing: 6) {
                    Pill(text: "YOURS", color: .mine)
                    Text(claim.foodName).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                ExpiryPill(claim: claim)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "lock.fill").font(.caption)
                    Text(claim.foodName).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                .foregroundStyle(Color.gray)
                Text("Taken · \(claim.expiryText.lowercased())")
                    .font(.caption)
                    .foregroundStyle(Color.gray)
            }
        } else {
            Label("Available · tap to claim", systemImage: "plus.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.fresh)
        }
    }
}

struct TagRef: Identifiable, Hashable {
    let minor: Int
    var id: Int { minor }
}

// MARK: - Untag confirmation (shared by Fridge and My Food)

private struct UntagConfirmation: ViewModifier {
    @Binding var target: Claim?
    @Binding var error: String?
    @EnvironmentObject private var claims: ClaimStore

    func body(content: Content) -> some View {
        content
            .alert("Untag \(target?.foodName ?? "this item")?",
                   isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }),
                   presenting: target) { claim in
                Button("Untag", role: .destructive) {
                    Task {
                        do { try await claims.untag(minor: claim.tagMinor) }
                        catch { self.error = error.localizedDescription }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { claim in
                Text("Tag \(claim.tagMinor) goes back to the shared pool so others can use it.")
            }
            .alert("Something went wrong",
                   isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
    }
}

extension View {
    func untagConfirmation(target: Binding<Claim?>, error: Binding<String?>) -> some View {
        modifier(UntagConfirmation(target: target, error: error))
    }
}

// MARK: - "Someone picked up your food" banner (owner only)

struct PickupAlertBanner: View {
    @EnvironmentObject private var claims: ClaimStore

    var body: some View {
        if !claims.alerts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Someone handled your food", systemImage: "hand.raised.fill")
                    .font(.headline)
                    .foregroundStyle(Color.white)
                ForEach(claims.alerts.prefix(4)) { alert in
                    Text("• \(alert.foodName) (Tag \(alert.tagMinor)) was picked up at \(alert.whenText)")
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.95))
                }
                Button("Got it") { Task { await claims.dismissAlerts() } }
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color.white, in: Capsule())
                    .foregroundStyle(Color.orange)
                    .buttonStyle(.plain)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}
