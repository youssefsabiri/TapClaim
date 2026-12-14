//
//  ClaimStore.swift
//  Keeps the list of claimed items and saves it in UserDefaults.
//  (A real version would use a shared cloud database so every phone sees the same claims.)
//

import Foundation

@MainActor
final class ClaimStore: ObservableObject {
    /// Every claimed item on this phone, for every user.
    @Published private(set) var items: [ClaimedItem] = []

    private let storageKey = "tapclaim.claimedItems.v1"
    private let defaults = UserDefaults.standard

    init() {
        load()
    }

    // MARK: Reading

    /// The claim attached to a tag, or nil if the tag is available.
    func item(for minor: Int) -> ClaimedItem? {
        items.first { $0.minor == minor }
    }

    /// The items a user owns (or shares), soonest expiry first.
    func items(ownedBy user: String) -> [ClaimedItem] {
        items
            .filter { $0.isOwned(by: user) }
            .sorted { $0.expiryDate < $1.expiryDate }
    }

    // MARK: Changing

    /// Tagging: link a tag (Minor) to a user and a food.
    @discardableResult
    func claim(minor: Int,
               foodName: String,
               expiryDate: Date,
               owner: String,
               sharedWith: [String],
               shelf: String) -> ClaimedItem {
        let item = ClaimedItem(minor: minor,
                               foodName: foodName,
                               expiryDate: expiryDate,
                               owner: owner,
                               sharedWith: sharedWith,
                               shelf: shelf,
                               claimedAt: Date())
        items.removeAll { $0.minor == minor }
        items.append(item)
        save()
        return item
    }

    /// Untagging: the tag goes back to the shared "available" pool.
    func untag(minor: Int) {
        items.removeAll { $0.minor == minor }
        ExpiryReminders.cancel(minor: minor)
        save()
    }

    /// Wipe every claim (Profile tab → Delete all claims).
    func removeAll() {
        for item in items { ExpiryReminders.cancel(minor: item.minor) }
        items = []
        save()
    }

    // MARK: Saving (UserDefaults stands in for a backend database)

    private func load() {
        guard let data = defaults.data(forKey: storageKey) else { return }
        do {
            items = try JSONDecoder().decode([ClaimedItem].self, from: data)
        } catch {
            print("TapClaim: could not read saved claims – starting empty. \(error)")
            items = []
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(items)
            defaults.set(data, forKey: storageKey)
        } catch {
            print("TapClaim: could not save claims. \(error)")
        }
    }
}
