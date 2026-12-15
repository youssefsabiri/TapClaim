//
//  SupabaseAPI.swift
//  Talks to the Supabase database over plain HTTPS (no extra libraries).
//
//  • Accounts use Supabase Auth with "phone number + password".
//    Supabase Auth needs an email-shaped login name, so we build one from the phone
//    number (e.g. +8613812345678 → p8613812345678@tapclaim.app). Users never see it,
//    no email is ever sent, and passwords are stored as secure hashes by Supabase.
//  • Data uses Supabase's REST API on two tables: `profiles` and `claims`.
//

import Foundation
import Security

struct AuthSession: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var userId: UUID
}

enum APIError: LocalizedError {
    case notConfigured
    case signedOut
    case offline
    case message(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "The TapClaim server isn't set up yet (Supabase URL and key missing)."
        case .signedOut: return "Please log in again."
        case .offline: return "Can't reach the TapClaim server. Check your internet connection and try again."
        case .message(let text): return text
        }
    }
}

@MainActor
final class SupabaseAPI {
    static let shared = SupabaseAPI()

    private(set) var session: AuthSession?
    /// Called when the login expires and can't be renewed.
    var onSessionEnded: (() -> Void)?

    private var refreshTask: Task<Void, Error>?

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()

    private init() {
        session = SessionKeychain.load()
    }

    var userId: UUID? { session?.userId }

    static func loginName(forPhone phone: String) -> String {
        "p\(phone.filter(\.isNumber))@tapclaim.app"
    }

    // MARK: - Accounts

    func signUp(phone: String, password: String, fullName: String) async throws {
        struct Body: Encodable {
            let email: String
            let password: String
            let data: [String: String]
        }
        let body = Body(email: Self.loginName(forPhone: phone),
                        password: password,
                        data: ["full_name": fullName, "phone": phone])
        let data = try await request("POST", "auth/v1/signup", body: try encoder.encode(body), authorized: false)
        let response = try decoder.decode(TokenResponse.self, from: data)
        guard let newSession = response.session else {
            throw APIError.message("Account created, but Supabase still has \"Confirm email\" switched on. Turn it off (Authentication → Sign In / Providers → Email), then log in.")
        }
        setSession(newSession)
    }

    func signIn(phone: String, password: String) async throws {
        struct Body: Encodable { let email: String; let password: String }
        let body = Body(email: Self.loginName(forPhone: phone), password: password)
        let data = try await request("POST", "auth/v1/token",
                                     query: [URLQueryItem(name: "grant_type", value: "password")],
                                     body: try encoder.encode(body), authorized: false)
        guard let newSession = try decoder.decode(TokenResponse.self, from: data).session else {
            throw APIError.message("Login failed. Please try again.")
        }
        setSession(newSession)
    }

    /// Logs in a SECOND, independent session for another device (the Apple Watch),
    /// without touching this device's own login. Each device then renews its own token.
    func signInForAnotherDevice(phone: String, password: String) async throws -> AuthSession {
        struct Body: Encodable { let email: String; let password: String }
        let body = Body(email: Self.loginName(forPhone: phone), password: password)
        let data = try await request("POST", "auth/v1/token",
                                     query: [URLQueryItem(name: "grant_type", value: "password")],
                                     body: try encoder.encode(body), authorized: false)
        guard let newSession = try decoder.decode(TokenResponse.self, from: data).session else {
            throw APIError.message("Login failed. Please try again.")
        }
        return newSession
    }

    /// Used by the watch: take over a session that the iPhone created for it.
    func adopt(_ newSession: AuthSession) {
        setSession(newSession)
    }

    /// Forget the login on this device only (no server call).
    func forgetSession() {
        setSession(nil)
    }

    func signOut() async {
        if session != nil {
            _ = try? await request("POST", "auth/v1/logout", allowRefresh: false)
        }
        setSession(nil)
    }

    private func setSession(_ newSession: AuthSession?) {
        session = newSession
        SessionKeychain.save(newSession)
    }

    private func refreshIfNeeded() async throws {
        guard let session else { throw APIError.signedOut }
        if session.expiresAt < Date() { try await refresh() }
    }

    private func refresh() async throws {
        if let running = refreshTask { return try await running.value }
        let task = Task { try await self.performRefresh() }
        refreshTask = task
        defer { refreshTask = nil }
        try await task.value
    }

    private func performRefresh() async throws {
        guard let token = session?.refreshToken else { throw APIError.signedOut }
        struct Body: Encodable { let refreshToken: String }
        do {
            let data = try await request("POST", "auth/v1/token",
                                         query: [URLQueryItem(name: "grant_type", value: "refresh_token")],
                                         body: try encoder.encode(Body(refreshToken: token)),
                                         authorized: false)
            guard let newSession = try decoder.decode(TokenResponse.self, from: data).session else {
                throw APIError.signedOut
            }
            setSession(newSession)
        } catch let error as APIError {
            if case .message = error {
                // The refresh token was rejected → the user must log in again.
                setSession(nil)
                onSessionEnded?()
                throw APIError.signedOut
            }
            throw error
        }
    }

    // MARK: - Profiles

    func fetchOrCreateProfile() async throws -> Profile {
        guard let uid = userId else { throw APIError.signedOut }
        let data = try await request("GET", "rest/v1/profiles",
                                     query: [URLQueryItem(name: "id", value: "eq.\(uid.uuidString)"),
                                             URLQueryItem(name: "select", value: "*")])
        if let existing = try decoder.decode([Profile].self, from: data).first {
            return existing
        }
        // Normally a database trigger creates the profile at sign-up; this is a fallback.
        struct NewProfile: Encodable { let id: UUID }
        let created = try await request("POST", "rest/v1/profiles",
                                        body: try encoder.encode(NewProfile(id: uid)),
                                        prefer: "return=representation")
        guard let profile = try decoder.decode([Profile].self, from: created).first else {
            throw APIError.message("Couldn't create your profile.")
        }
        return profile
    }

    func saveReminderSettings(daysBefore: Int, minutes: Int) async throws -> Profile {
        guard let uid = userId else { throw APIError.signedOut }
        struct Body: Encodable {
            let remindDaysBefore: Int
            let remindMinutes: Int
            let remindersSet: Bool
        }
        let data = try await request("PATCH", "rest/v1/profiles",
                                     query: [URLQueryItem(name: "id", value: "eq.\(uid.uuidString)")],
                                     body: try encoder.encode(Body(remindDaysBefore: daysBefore,
                                                                   remindMinutes: minutes,
                                                                   remindersSet: true)),
                                     prefer: "return=representation")
        guard let profile = try decoder.decode([Profile].self, from: data).first else {
            throw APIError.message("Couldn't save your reminder settings.")
        }
        return profile
    }

    // MARK: - Claims

    func fetchClaims() async throws -> [Claim] {
        let data = try await request("GET", "rest/v1/claims",
                                     query: [URLQueryItem(name: "select", value: "tag_minor,owner_id,food_name,expiry_date,claimed_at,is_free"),
                                             URLQueryItem(name: "order", value: "tag_minor")])
        return try decoder.decode([Claim].self, from: data)
    }

    func insertClaim(minor: Int, foodName: String, expiry: Date) async throws -> Claim {
        guard let uid = userId else { throw APIError.signedOut }
        struct Body: Encodable {
            let tagMinor: Int
            let ownerId: UUID
            let foodName: String
            let expiryDate: String
        }
        let body = Body(tagMinor: minor, ownerId: uid, foodName: foodName, expiryDate: DayFormat.string(from: expiry))
        do {
            let data = try await request("POST", "rest/v1/claims",
                                         body: try encoder.encode(body),
                                         prefer: "return=representation")
            guard let claim = try decoder.decode([Claim].self, from: data).first else {
                throw APIError.message("Couldn't claim this tag.")
            }
            return claim
        } catch APIError.message(let text) where text.contains("duplicate") || text.contains("23505") {
            throw APIError.message("Someone just claimed this tag. Pick another one.")
        }
    }

    func deleteClaim(minor: Int) async throws {
        guard let uid = userId else { throw APIError.signedOut }
        _ = uid   // the database only lets the owner or a co-owner delete (row-level security)
        _ = try await request("DELETE", "rest/v1/claims",
                              query: [URLQueryItem(name: "tag_minor", value: "eq.\(minor)")])
    }

    // MARK: - Pickup alerts

    /// Tell the owner (privately) that this phone/watch held their item.
    func reportPickup(of claim: Claim) async throws {
        struct Body: Encodable { let tagMinor: Int; let ownerId: UUID; let foodName: String }
        _ = try await request("POST", "rest/v1/claim_alerts",
                              body: try encoder.encode(Body(tagMinor: claim.tagMinor,
                                                            ownerId: claim.ownerId,
                                                            foodName: claim.foodName)),
                              prefer: "return=minimal")
    }

    func fetchUnseenAlerts() async throws -> [ClaimAlert] {
        guard let uid = userId else { throw APIError.signedOut }
        let data = try await request("GET", "rest/v1/claim_alerts",
                                     query: [URLQueryItem(name: "owner_id", value: "eq.\(uid.uuidString)"),
                                             URLQueryItem(name: "seen", value: "eq.false"),
                                             URLQueryItem(name: "select", value: "id,tag_minor,food_name,created_at,kind"),
                                             URLQueryItem(name: "order", value: "created_at.desc"),
                                             URLQueryItem(name: "limit", value: "20")])
        return try decoder.decode([ClaimAlert].self, from: data)
    }

    func markAlertsSeen(ids: [Int]) async throws {
        guard !ids.isEmpty else { return }
        struct Body: Encodable { let seen: Bool }
        let list = ids.map(String.init).joined(separator: ",")
        _ = try await request("PATCH", "rest/v1/claim_alerts",
                              query: [URLQueryItem(name: "id", value: "in.(\(list))")],
                              body: try encoder.encode(Body(seen: true)),
                              prefer: "return=minimal")
    }

    // MARK: - Shared items

    /// Co-owner rows the database lets this user see: items shared with me + people I shared with.
    func fetchShares() async throws -> [ClaimShare] {
        let data = try await request("GET", "rest/v1/claim_shares",
                                     query: [URLQueryItem(name: "select", value: "tag_minor,user_id,display_name")])
        return try decoder.decode([ClaimShare].self, from: data)
    }

    /// Owner shares a tag with a housemate by phone number. Returns the housemate's name.
    func shareClaim(minor: Int, phone: String) async throws -> String {
        struct Body: Encodable { let pTag: Int; let pPhone: String }
        let data = try await request("POST", "rest/v1/rpc/share_claim",
                                     body: try encoder.encode(Body(pTag: minor, pPhone: phone)))
        return (try? decoder.decode(String.self, from: data)) ?? "your housemate"
    }

    // MARK: - Free to take

    func setFree(minor: Int, free: Bool) async throws {
        struct Body: Encodable { let isFree: Bool }
        _ = try await request("PATCH", "rest/v1/claims",
                              query: [URLQueryItem(name: "tag_minor", value: "eq.\(minor)")],
                              body: try encoder.encode(Body(isFree: free)),
                              prefer: "return=minimal")
    }

    /// Take food someone offered. Returns the food name.
    func takeFree(minor: Int) async throws -> String {
        struct Body: Encodable { let pTag: Int }
        let data = try await request("POST", "rest/v1/rpc/take_free_item",
                                     body: try encoder.encode(Body(pTag: minor)))
        return (try? decoder.decode(String.self, from: data)) ?? "the food"
    }

    // MARK: - Food log (private weekly summary)

    func logFood(name: String, outcome: FoodOutcome, expiry: String?) async throws {
        struct Body: Encodable { let foodName: String; let outcome: FoodOutcome; let expiryDate: String? }
        _ = try await request("POST", "rest/v1/food_log",
                              body: try encoder.encode(Body(foodName: name, outcome: outcome, expiryDate: expiry)),
                              prefer: "return=minimal")
    }

    func fetchFoodLog(since: Date) async throws -> [FoodLogEntry] {
        let iso = ISO8601DateFormatter().string(from: since)
        let data = try await request("GET", "rest/v1/food_log",
                                     query: [URLQueryItem(name: "select", value: "id,food_name,outcome,logged_at"),
                                             URLQueryItem(name: "logged_at", value: "gte.\(iso)"),
                                             URLQueryItem(name: "order", value: "logged_at.desc")])
        return try decoder.decode([FoodLogEntry].self, from: data)
    }

    // MARK: - HTTP

    private func request(_ method: String,
                         _ path: String,
                         query: [URLQueryItem] = [],
                         body: Data? = nil,
                         authorized: Bool = true,
                         prefer: String? = nil,
                         allowRefresh: Bool = true) async throws -> Data {
        guard AppConfig.isConfigured else { throw APIError.notConfigured }

        var components = URLComponents(url: AppConfig.supabaseURL.appendingPathComponent(path),
                                       resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw APIError.message("Bad server address.") }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue(AppConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if authorized {
            if allowRefresh { try await refreshIfNeeded() }
            guard let token = session?.accessToken else { throw APIError.signedOut }
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError.offline
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 && authorized && allowRefresh {
            try await refresh()
            return try await request(method, path, query: query, body: body,
                                     authorized: authorized, prefer: prefer, allowRefresh: false)
        }
        guard (200..<300).contains(status) else {
            throw APIError.message(Self.friendlyMessage(from: data, status: status))
        }
        return data
    }

    private static func friendlyMessage(from data: Data, status: Int) -> String {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let raw = (json["msg"] ?? json["error_description"] ?? json["message"] ?? json["error"]) as? String ?? ""
        let code = (json["error_code"] ?? json["code"]).map { "\($0)" } ?? ""
        let lower = raw.lowercased()

        if lower.contains("invalid login credentials") { return "Wrong phone number or password." }
        if lower.contains("already registered") || code == "user_already_exists" {
            return "This phone number already has an account. Log in instead."
        }
        if lower.contains("password should be") || code == "weak_password" {
            return "Password is too short – use at least 6 characters."
        }
        if code == "23505" || lower.contains("duplicate key") { return "duplicate (23505)" }
        if lower.contains("email") && lower.contains("confirm") {
            return "Supabase still requires email confirmation. Turn off \"Confirm email\" in the Supabase dashboard."
        }
        if raw.isEmpty { return "Server error (\(status)). Please try again." }
        return raw
    }
}

/// Shape of Supabase Auth's login / sign-up answer.
private struct TokenResponse: Decodable {
    struct User: Decodable { let id: UUID }
    let accessToken: String?
    let refreshToken: String?
    let expiresIn: Double?
    let user: User?

    var session: AuthSession? {
        guard let accessToken, let refreshToken, let user else { return nil }
        return AuthSession(accessToken: accessToken,
                           refreshToken: refreshToken,
                           expiresAt: Date().addingTimeInterval((expiresIn ?? 3600) - 60),
                           userId: user.id)
    }
}

/// Keeps the login safely in the iPhone Keychain so users stay logged in.
enum SessionKeychain {
    private static let account = "tapclaim.session"

    static func save(_ session: AuthSession?) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard let session, let data = try? JSONEncoder().encode(session) else { return }
        var item = base
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }

    static func load() -> AuthSession? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: account,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(AuthSession.self, from: data)
    }
}
