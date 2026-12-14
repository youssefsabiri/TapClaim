//
//  WatchLink.swift  (iPhone)
//  Sends a login to the TapClaim Apple Watch app so nobody types on the watch.
//  The phone logs in a SECOND session just for the watch (each device renews its own),
//  then delivers it with WatchConnectivity.
//

import Foundation
import WatchConnectivity

@MainActor
final class WatchLink: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchLink()

    @Published private(set) var isPaired = false
    @Published private(set) var isAppInstalled = false
    @Published private(set) var isLinked = UserDefaults.standard.bool(forKey: "tapclaim.watchLinked")

    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    var canLink: Bool { isPaired && isAppInstalled }

    func link(phone: String, password: String) async throws {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
            throw APIError.message("Your iPhone isn't connected to an Apple Watch.")
        }
        guard WCSession.default.isPaired else {
            throw APIError.message("No Apple Watch is paired with this iPhone.")
        }
        guard WCSession.default.isWatchAppInstalled else {
            throw APIError.message("Install TapClaim on your watch first: open the Watch app on your iPhone → scroll to Available Apps → TapClaim → Install.")
        }
        let watchSession = try await SupabaseAPI.shared.signInForAnotherDevice(phone: phone, password: password)
        let data = try JSONEncoder().encode(watchSession)
        try WCSession.default.updateApplicationContext(["session": data,
                                                        "sentAt": Date().timeIntervalSince1970])
        setLinked(true)
    }

    /// Log the watch out too (called when the iPhone logs out).
    func unlink() {
        guard isLinked else { return }
        if WCSession.isSupported(), WCSession.default.activationState == .activated {
            try? WCSession.default.updateApplicationContext(["logout": true,
                                                            "sentAt": Date().timeIntervalSince1970])
        }
        setLinked(false)
    }

    private func setLinked(_ value: Bool) {
        isLinked = value
        UserDefaults.standard.set(value, forKey: "tapclaim.watchLinked")
    }

    private func refreshState(paired: Bool, installed: Bool) {
        isPaired = paired
        isAppInstalled = installed
    }

    // MARK: WCSessionDelegate

    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        Task { @MainActor in self.refreshState(paired: paired, installed: installed) }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        Task { @MainActor in self.refreshState(paired: paired, installed: installed) }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
}
