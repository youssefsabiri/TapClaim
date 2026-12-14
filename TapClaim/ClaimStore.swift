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

    private let api = SupabaseAPI.shared
    private var pollTask: Task<Void, Never>?

    func claim(for minor: Int) -> Claim? { claims[minor] }

    /// The user's own items, soonest expiry first.
    func mine(_ userId: UUID?) -> [Claim] {
        guard let userId else { return [] }
        return claims.values
            .filter { $0.ownerId == userId }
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
        } catch {
            syncError = error.localizedDescription
        }
    }

    func reset() {
        stopSyncing()
        claims = [:]
    }

    // MARK: Tagging / untagging

    func claim(minor: Int, foodName: String, expiry: Date) async throws {
        let created = try await api.insertClaim(minor: minor, foodName: foodName, expiry: expiry)
        claims[minor] = created
    }

    func untag(minor: Int) async throws {
        try await api.deleteClaim(minor: minor)
        claims[minor] = nil
    }
}
