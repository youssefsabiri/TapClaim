//
//  SessionStore.swift
//  Who is logged in, and which screen the app should show.
//

import Foundation

@MainActor
final class SessionStore: ObservableObject {
    enum Phase: Equatable {
        case launching        // checking the saved login
        case signedOut        // welcome / sign up / log in
        case needsReminders   // last sign-up step: choose reminder timing
        case ready            // main app
    }

    @Published private(set) var phase: Phase = .launching
    @Published private(set) var profile: Profile?
    @Published private(set) var launchError: String?

    private let api = SupabaseAPI.shared

    init() {
        api.onSessionEnded = { [weak self] in
            self?.profile = nil
            self?.phase = .signedOut
        }
    }

    var userId: UUID? { api.userId }

    /// Called once when the app opens.
    func start() async {
        launchError = nil
        guard api.session != nil else {
            phase = .signedOut
            return
        }
        await loadProfile()
    }

    private func loadProfile() async {
        do {
            let loaded = try await api.fetchOrCreateProfile()
            profile = loaded
            phase = loaded.remindersSet ? .ready : .needsReminders
        } catch APIError.signedOut {
            phase = .signedOut
        } catch {
            launchError = error.localizedDescription
            phase = .launching
        }
    }

    func signUp(fullName: String, phone: String, password: String) async throws {
        try await api.signUp(phone: phone, password: password, fullName: fullName)
        await linkWatchIfPossible(phone: phone, password: password)
        await loadProfile()
        if let launchError { throw APIError.message(launchError) }
    }

    func logIn(phone: String, password: String) async throws {
        try await api.signIn(phone: phone, password: password)
        await linkWatchIfPossible(phone: phone, password: password)
        await loadProfile()
        if let launchError { throw APIError.message(launchError) }
    }

    func saveReminders(daysBefore: Int, minutes: Int) async throws {
        profile = try await api.saveReminderSettings(daysBefore: daysBefore, minutes: minutes)
        phase = .ready
        _ = await Reminders.requestPermission()
    }

    /// If an Apple Watch with TapClaim is paired, log it in too (silently skipped otherwise).
    private func linkWatchIfPossible(phone: String, password: String) async {
        let link = WatchLink.shared
        guard link.canLink, !link.isLinked else { return }  // a watch that is still signed in keeps its account
        try? await link.link(phone: phone, password: password)
    }

    /// `keepWatch`: leave the Apple Watch signed in (handy for testing with a second
    /// account on the iPhone while the watch stays as the first resident).
    func signOut(keepWatch: Bool = false) async {
        if !keepWatch { WatchLink.shared.unlink() }
        await api.signOut()
        Reminders.removeAll()
        profile = nil
        phase = .signedOut
    }
}
