//
//  ClaimStore.swift
//  The shared list of claimed tags, kept in sync with Supabase.
//  While the app is open it re-downloads the list every few seconds, so every
//  phone sees new claims and untags almost immediately.
//

import Foundation

@MainActor
final class ClaimStore: ObservableObject {
    /// Claimed tags by tag number. A tag that isn't here is available.
    @Published private(set) var claims: [Int: Claim] = [:]
    @Published private(set) var syncError: String?
    /// "Someone picked up your …" alerts for the current user (not yet dismissed).
    @Published private(set) var alerts: [ClaimAlert] = []
    /// Tags other people shared with me (I'm a co-owner).
    @Published private(set) var sharedWithMe: Set<Int> = []
    /// For my own items: names of the people I shared each one with.
    @Published private(set) var shareNames: [Int: [String]] = [:]
    private var announcedAlertIDs: Set<Int> = []

    private let api = SupabaseAPI.shared
    private var pollTask: Task<Void, Never>?

    func claim(for minor: Int) -> Claim? { claims[minor] }

    /// True if I own the item or it was shared with me.
    func isMine(_ claim: Claim, _ userId: UUID?) -> Bool {
        claim.ownerId == userId || sharedWithMe.contains(claim.tagMinor)
    }

    /// True if I'm the original owner (only owners can share or offer an item).
    func isOwner(_ claim: Claim, _ userId: UUID?) -> Bool {
        claim.ownerId == userId
    }

    /// My items (owned or shared with me), soonest expiry first.
    func mine(_ userId: UUID?) -> [Claim] {
        guard userId != nil else { return [] }
        return claims.values
            .filter { isMine($0, userId) }
            .sorted { $0.expiry < $1.expiry }
    }

    /// Food other people offered to the floor.
    func freeItems(for userId: UUID?) -> [Claim] {
        claims.values
            .filter { $0.isFree && !isMine($0, userId) }
            .sorted { $0.expiry < $1.expiry }
    }

    // MARK: Sync

    func startSyncing() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: AppConfig.pollSeconds * 1_000_000_000)
            }
        }
    }

    func stopSyncing() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refresh() async {
        do {
            let list = try await api.fetchClaims()
            let byTag = Dictionary(list.map { ($0.tagMinor, $0) }, uniquingKeysWith: { first, _ in first })
            if byTag != claims { claims = byTag }
            syncError = nil
            if let fresh = try? await api.fetchUnseenAlerts(), fresh != alerts { alerts = fresh }
            if let shares = try? await api.fetchShares() { applyShares(shares) }
        } catch {
            syncError = error.localizedDescription
        }
    }

    func reset() {
        stopSyncing()
        claims = [:]
        alerts = []
        announcedAlertIDs = []
        sharedWithMe = []
        shareNames = [:]
    }

    // MARK: Pickup alerts

    /// Called when this device held someone else's item for a few seconds.
    func reportPickup(_ claim: Claim) async {
        try? await api.reportPickup(of: claim)
    }

    /// Alerts not yet announced with a sound/vibration on this device.
    func takeUnannouncedAlerts() -> [ClaimAlert] {
        let new = alerts.filter { !announcedAlertIDs.contains($0.id) }
        announcedAlertIDs.formUnion(new.map(\.id))
        return new
    }

    func dismissAlerts() async {
        let ids = alerts.map(\.id)
        alerts = []
        try? await api.markAlertsSeen(ids: ids)
    }

    // MARK: Tagging / untagging

    func claim(minor: Int, foodName: String, expiry: Date) async throws {
        let created = try await api.insertClaim(minor: minor, foodName: foodName, expiry: expiry)
        claims[minor] = created
    }

    /// Untag and record privately what happened to the food (for the weekly summary).
    func untag(minor: Int, outcome: FoodOutcome = .eaten) async throws {
        let claim = claims[minor]
        try await api.deleteClaim(minor: minor)
        claims[minor] = nil
        if let claim {
            try? await api.logFood(name: claim.foodName, outcome: outcome, expiry: claim.expiryDate)
        }
    }

    // MARK: Sharing and free food

    private func applyShares(_ shares: [ClaimShare]) {
        guard let me = api.userId else { return }
        let mineShared = Set(shares.filter { $0.userId == me }.map(\.tagMinor))
        var names: [Int: [String]] = [:]
        for share in shares where share.userId != me {
            names[share.tagMinor, default: []].append(share.displayName ?? "a housemate")
        }
        if mineShared != sharedWithMe { sharedWithMe = mineShared }
        if names != shareNames { shareNames = names }
    }

    /// Owner shares an item with a housemate (by phone number). Returns their name.
    func share(minor: Int, phone: String) async throws -> String {
        let name = try await api.shareClaim(minor: minor, phone: phone)
        if let shares = try? await api.fetchShares() { applyShares(shares) }
        return name
    }

    func setFree(minor: Int, free: Bool) async throws {
        try await api.setFree(minor: minor, free: free)
        claims[minor]?.isFree = free
    }

    /// Take food someone offered to the floor. Returns its name.
    func takeFree(minor: Int) async throws -> String {
        let name = try await api.takeFree(minor: minor)
        claims[minor] = nil
        return name
    }

    // MARK: Weekly summary

    func foodLog(since date: Date) async -> [FoodLogEntry] {
        (try? await api.fetchFoodLog(since: date)) ?? []
    }
}
