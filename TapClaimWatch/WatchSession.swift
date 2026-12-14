//
//  WatchSession.swift  (Apple Watch)
//  The watch never asks for a password: the iPhone logs in a separate watch session
//  and sends it over WatchConnectivity. Logging out on the iPhone logs out the watch too.
//

import Foundation
import WatchConnectivity

@MainActor
final class WatchSession: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var isLoggedIn: Bool
    @Published private(set) var profile: Profile?

    private let api = SupabaseAPI.shared
    private let lastAppliedKey = "tapclaim.watch.lastContext"

    override init() {
        isLoggedIn = SupabaseAPI.shared.session != nil
        super.init()
        api.onSessionEnded = { [weak self] in
            self?.isLoggedIn = false
            self?.profile = nil
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    var userId: UUID? { api.userId }

    func loadProfile() async {
        guard isLoggedIn else { return }
        do {
            profile = try await api.fetchOrCreateProfile()
        } catch APIError.signedOut {
            isLoggedIn = false
        } catch {
            // Offline: keep showing what we have.
        }
    }

    func logOut() {
        api.forgetSession()
        profile = nil
        isLoggedIn = false
    }

    /// Applies a message from the iPhone (only if it's newer than the last one we used).
    private func apply(sessionData: Data?, logout: Bool, sentAt: Double) {
        let lastApplied = UserDefaults.standard.double(forKey: lastAppliedKey)
        guard sentAt > lastApplied else { return }
        UserDefaults.standard.set(sentAt, forKey: lastAppliedKey)

        if logout {
            logOut()
            return
        }
        guard let sessionData,
              let session = try? JSONDecoder().decode(AuthSession.self, from: sessionData) else { return }
        api.adopt(session)
        isLoggedIn = true
        Task { await loadProfile() }
    }

    // MARK: WCSessionDelegate (values are copied out before hopping to the main thread)

    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let context = session.receivedApplicationContext
        let data = context["session"] as? Data
        let logout = context["logout"] as? Bool ?? false
        let sentAt = context["sentAt"] as? Double ?? 0
        Task { @MainActor in self.apply(sessionData: data, logout: logout, sentAt: sentAt) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let data = applicationContext["session"] as? Data
        let logout = applicationContext["logout"] as? Bool ?? false
        let sentAt = applicationContext["sentAt"] as? Double ?? 0
        Task { @MainActor in self.apply(sessionData: data, logout: logout, sentAt: sentAt) }
    }
}
