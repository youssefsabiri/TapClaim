//
//  AuthViews.swift
//  Welcome, Create account (name + phone + password) and Log in (phone + password).
//  No SMS and no email: the phone number and password are the login.
//

import SwiftUI

struct WelcomeView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Spacer()
                LogoMark(size: 110)
                Text("TapClaim")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.tsinghuaDeep)
                    .padding(.top, 22)
                Text("Tag your food. Keep it yours.\nGet reminded before it goes off.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.secondary)
                    .padding(.top, 8)

                VStack(alignment: .leading, spacing: 14) {
                    feature("tag.fill", "Clip a tag on your box and claim it in seconds")
                    feature("bell.badge.fill", "Reminders before your food expires")
                    feature("hand.raised.fill", "Your housemates see it's taken")
                }
                .padding(.top, 34)

                Spacer()

                if !AppConfig.isConfigured {
                    Text("Server not set up yet – add the Supabase URL and key in Config.swift.")
                        .font(.footnote).foregroundStyle(Color.red)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 10)
                }

                NavigationLink { SignUpView() } label: { Text("Create account") }
                    .buttonStyle(PrimaryButtonStyle())
                NavigationLink { LoginView() } label: { Text("I already have an account") }
                    .buttonStyle(SecondaryButtonStyle())
                    .padding(.top, 10)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .plumBackground()
        }
        .tint(Color.tsinghua)
    }

    private func feature(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.tsinghua)
                .frame(width: 38, height: 38)
                .background(Color.plumSoft, in: Circle())
            Text(text).font(.subheadline).foregroundStyle(Color.primary)
        }
    }
}

// MARK: - Create account

struct SignUpView: View {
    @EnvironmentObject private var session: SessionStore

    @State private var fullName = ""
    @State private var countryCode = "+86"
    @State private var phoneNumber = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var showPassword = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header("Create your account", "Just three things and you're in.")

                field("Full name") {
                    TextField("e.g. Youssef Sabiri", text: $fullName)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .fieldStyle()
                }
                field("Phone number") {
                    PhoneField(countryCode: $countryCode, number: $phoneNumber)
                }
                field("Password") {
                    PasswordField(placeholder: "At least 6 characters", text: $password, show: $showPassword)
                }
                field("Confirm password") {
                    PasswordField(placeholder: "Type it again", text: $confirm, show: $showPassword)
                }

                ErrorText(message: error ?? hint)

                Button {
                    Task { await submit() }
                } label: {
                    if busy { ProgressView().tint(Color.white) } else { Text("Create account") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!isValid || busy)
                .padding(.top, 4)
            }
            .padding(24)
        }
        .plumBackground()
        .navigationBarTitleDisplayMode(.inline)
    }

    private var e164: String { PhoneFormat.e164(code: countryCode, number: phoneNumber) }

    private var hint: String? {
        if !confirm.isEmpty && confirm != password { return "Passwords don't match." }
        return nil
    }

    private var isValid: Bool {
        fullName.trimmingCharacters(in: .whitespaces).count >= 2
            && phoneNumber.filter(\.isNumber).count >= 6
            && password.count >= 6
            && password == confirm
    }

    private func submit() async {
        busy = true
        error = nil
        do {
            try await session.signUp(fullName: fullName.trimmingCharacters(in: .whitespaces),
                                     phone: e164, password: password)
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}

// MARK: - Log in

struct LoginView: View {
    @EnvironmentObject private var session: SessionStore

    @State private var countryCode = "+86"
    @State private var phoneNumber = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header("Welcome back", "Log in with your phone number and password.")

                field("Phone number") {
                    PhoneField(countryCode: $countryCode, number: $phoneNumber)
                }
                field("Password") {
                    PasswordField(placeholder: "Your password", text: $password, show: $showPassword)
                }

                ErrorText(message: error)

                Button {
                    Task { await submit() }
                } label: {
                    if busy { ProgressView().tint(Color.white) } else { Text("Log in") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(phoneNumber.filter(\.isNumber).count < 6 || password.isEmpty || busy)
                .padding(.top, 4)
            }
            .padding(24)
        }
        .plumBackground()
        .navigationBarTitleDisplayMode(.inline)
    }

    private func submit() async {
        busy = true
        error = nil
        do {
            try await session.logIn(phone: PhoneFormat.e164(code: countryCode, number: phoneNumber),
                                    password: password)
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}

// MARK: - Shared form pieces

private func header(_ title: String, _ subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Text(title)
            .font(.system(.largeTitle, design: .rounded).weight(.heavy))
            .foregroundStyle(Color.tsinghuaDeep)
        Text(subtitle).foregroundStyle(Color.secondary)
    }
    .padding(.bottom, 6)
}

private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(Color.tsinghuaDeep)
        content()
    }
}

enum PhoneFormat {
    struct Country: Hashable {
        let flag: String
        let code: String
    }

    private static let raw: [(String, String)] = [
        ("🇨🇳", "+86"), ("🇭🇰", "+852"), ("🇲🇦", "+212"), ("🇺🇸", "+1"), ("🇬🇧", "+44"),
        ("🇫🇷", "+33"), ("🇩🇪", "+49"), ("🇮🇹", "+39"), ("🇪🇸", "+34"), ("🇹🇷", "+90"),
        ("🇷🇺", "+7"), ("🇮🇳", "+91"), ("🇯🇵", "+81"), ("🇰🇷", "+82"), ("🇸🇬", "+65"),
        ("🇦🇪", "+971"), ("🇸🇦", "+966"), ("🇪🇬", "+20"), ("🇹🇳", "+216"), ("🇩🇿", "+213")
    ]

    static let codes: [Country] = raw.map { Country(flag: $0.0, code: $0.1) }

    /// "+86" + "138 1234 5678" → "+8613812345678" (a leading 0 is dropped).
    static func e164(code: String, number: String) -> String {
        var digits = number.filter(\.isNumber)
        while digits.hasPrefix("0") { digits.removeFirst() }
        return code + digits
    }
}

struct PhoneField: View {
    @Binding var countryCode: String
    @Binding var number: String

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(PhoneFormat.codes, id: \.code) { item in
                    Button("\(item.flag)  \(item.code)") { countryCode = item.code }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(flag + " " + countryCode).foregroundStyle(Color.primary)
                    Image(systemName: "chevron.down").font(.caption2).foregroundStyle(Color.secondary)
                }
                .fieldStyle()
            }
            TextField("Phone number", text: $number)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
                .fieldStyle()
        }
    }

    private var flag: String {
        PhoneFormat.codes.first { $0.code == countryCode }?.flag ?? "🌐"
    }
}

struct PasswordField: View {
    let placeholder: String
    @Binding var text: String
    @Binding var show: Bool

    var body: some View {
        HStack {
            Group {
                if show {
                    TextField(placeholder, text: $text)
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            Button { show.toggle() } label: {
                Image(systemName: show ? "eye.slash" : "eye").foregroundStyle(Color.secondary)
            }
        }
        .fieldStyle()
    }
}
