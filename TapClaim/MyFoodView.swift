//
//  MyFoodView.swift
//  Everything you own or share, soonest expiry first, with one-tap Untag.
//  • "Use it up": simple recipes for food expiring within 2 days
//  • Item menu (owners): Share with a housemate · Offer free to the floor
//

import SwiftUI

struct MyFoodView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var claims: ClaimStore
    @EnvironmentObject private var scanner: BeaconScanner

    @State private var untagTarget: Claim?
    @State private var actionError: String?
    @State private var shareTarget: Claim?
    @State private var recipe: Recipe?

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
                            ForEach(expired) { card(for: $0) }
                        }
                        if !useItUp.isEmpty {
                            useItUpSection
                        }
                        if !fresh.isEmpty {
                            SectionTitle(text: expired.isEmpty ? "Soonest first" : "Still good")
                            ForEach(fresh) { card(for: $0) }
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
            .sheet(item: $shareTarget) { claim in
                ShareItemSheet(claim: claim)
                    .presentationDetents([.medium])
            }
            .sheet(item: $recipe) { recipe in
                RecipeSheet(recipe: recipe)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private var mine: [Claim] { claims.mine(session.userId) }
    private var expired: [Claim] { mine.filter(\.isExpired) }
    private var fresh: [Claim] { mine.filter { !$0.isExpired } }
    private var useItUp: [Claim] { mine.filter { (0...2).contains($0.daysLeft) } }

    private func card(for claim: Claim) -> some View {
        FoodCard(claim: claim,
                 inRange: scanner.beacons.contains { $0.minor == claim.tagMinor && !$0.isStale },
                 isOwner: claims.isOwner(claim, session.userId),
                 sharedWith: claims.shareNames[claim.tagMinor] ?? [],
                 onUntag: { untagTarget = claim },
                 onShare: { shareTarget = claim },
                 onToggleFree: { Task { await toggleFree(claim) } })
    }

    private func toggleFree(_ claim: Claim) async {
        do { try await claims.setFree(minor: claim.tagMinor, free: !claim.isFree) }
        catch { actionError = error.localizedDescription }
    }

    // MARK: Use it up

    private var useItUpSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Use it up")
            Text("Simple dorm recipes for food that expires soon.")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(useItUp) { claim in
                        ForEach(RecipeBook.recipes(for: claim.foodName)) { item in
                            Button { recipe = item } label: {
                                RecipeChip(recipe: item, forFood: claim.foodName)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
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

// MARK: - One item

struct FoodCard: View {
    let claim: Claim
    let inRange: Bool
    let isOwner: Bool
    let sharedWith: [String]
    let onUntag: () -> Void
    let onShare: () -> Void
    let onToggleFree: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            TagBadge(minor: claim.tagMinor, size: 44)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(claim.foodName).font(.headline).lineLimit(1)
                    if isOwner {
                        Menu {
                            Button(action: onShare) {
                                Label("Share with a housemate", systemImage: "person.2.fill")
                            }
                            Button(action: onToggleFree) {
                                Label(claim.isFree ? "Stop offering it" : "Offer free to my floor",
                                      systemImage: claim.isFree ? "gift" : "gift.fill")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Color.tsinghua.opacity(0.8))
                        }
                    }
                }
                Text("Tag \(claim.tagMinor) · best before \(claim.expiryDateText)")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                HStack(spacing: 6) {
                    ExpiryPill(claim: claim)
                    if claim.isFree { Pill(text: "OFFERED FREE", color: .fresh, filled: false) }
                    if inRange {
                        Label("Nearby", systemImage: "wave.3.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.tsinghua)
                    }
                }
                if !isOwner {
                    Label("Shared with you", systemImage: "person.2.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.mine)
                } else if !sharedWith.isEmpty {
                    Label("Shared with \(sharedWith.joined(separator: ", "))", systemImage: "person.2.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.mine)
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

// MARK: - Share with a housemate

struct ShareItemSheet: View {
    let claim: Claim

    @EnvironmentObject private var claims: ClaimStore
    @Environment(\.dismiss) private var dismiss

    @State private var countryCode = "+86"
    @State private var number = ""
    @State private var busy = false
    @State private var error: String?
    @State private var doneName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Share \(claim.foodName)")
                .font(.system(.title2, design: .rounded).weight(.heavy))
                .foregroundStyle(Color.tsinghuaDeep)
            Text("Enter your housemate's phone number. They'll see it as theirs too, can untag it, get its reminders, and never get a \"not yours\" nudge for it.")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
            PhoneField(countryCode: $countryCode, number: $number)
            if let doneName {
                Label("Shared with \(doneName)", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(Color.fresh)
            }
            ErrorText(message: error)
            Button {
                Task { await share() }
            } label: {
                if busy { ProgressView().tint(Color.white) } else { Text(doneName == nil ? "Share" : "Done") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled((number.filter(\.isNumber).count < 6 && doneName == nil) || busy)
        }
        .padding(24)
        .plumBackground()
    }

    private func share() async {
        if doneName != nil { dismiss(); return }
        busy = true
        error = nil
        do {
            doneName = try await claims.share(minor: claim.tagMinor,
                                              phone: PhoneFormat.e164(code: countryCode, number: number))
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}

// MARK: - Recipes

struct RecipeChip: View {
    let recipe: Recipe
    let forFood: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "fork.knife.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.tsinghua)
            Text(recipe.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text("For your \(forFood.lowercased()) · \(recipe.minutes) min")
                .font(.caption)
                .foregroundStyle(Color.secondary)
                .lineLimit(2)
        }
        .frame(width: 170, height: 130, alignment: .topLeading)
        .card(padding: 14)
    }
}

struct RecipeSheet: View {
    let recipe: Recipe

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(recipe.title)
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .foregroundStyle(Color.tsinghuaDeep)
                HStack(spacing: 8) {
                    Pill(text: "\(recipe.minutes) MIN", color: .tsinghua)
                    Pill(text: recipe.equipment.uppercased(), color: .tsinghua, filled: false)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("You need").font(.headline)
                    ForEach(recipe.ingredients, id: \.self) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("•").foregroundStyle(Color.tsinghua)
                            Text(item)
                        }
                        .font(.subheadline)
                    }
                }
                .card()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Steps").font(.headline)
                    ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(Color.white)
                                .frame(width: 22, height: 22)
                                .background(Color.tsinghua, in: Circle())
                            Text(step).font(.body)
                        }
                    }
                }
                .card()
            }
            .padding(24)
        }
        .plumBackground()
    }
}
