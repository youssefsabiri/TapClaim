//
//  Theme.swift
//  TapClaim's look: Tsinghua purple, white, light plum.
//

import SwiftUI

extension Color {
    /// Tsinghua purple #660874
    static let tsinghua = Color(red: 102 / 255, green: 8 / 255, blue: 116 / 255)
    /// Darker purple for gradients #3F0548
    static let tsinghuaDeep = Color(red: 63 / 255, green: 5 / 255, blue: 72 / 255)
    /// Light plum background #F5EDF7
    static let plum = Color(red: 245 / 255, green: 237 / 255, blue: 247 / 255)
    /// Plum for chips and soft fills #E9D8EE
    static let plumSoft = Color(red: 233 / 255, green: 216 / 255, blue: 238 / 255)
    /// Lighter purple that stays readable on the watch's black background #C79BD1
    static let tsinghuaLight = Color(red: 199 / 255, green: 155 / 255, blue: 209 / 255)
    /// "Yours" blue
    static let mine = Color(red: 0.16, green: 0.42, blue: 0.93)
    static let fresh = Color(red: 0.13, green: 0.62, blue: 0.36)
}

extension LinearGradient {
    static let tsinghua = LinearGradient(colors: [.tsinghua, .tsinghuaDeep],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// White rounded card with a soft purple shadow.
struct CardStyle: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color.tsinghua.opacity(0.08), radius: 12, x: 0, y: 5)
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardStyle(padding: padding)) }

    /// Plum page background behind a scroll view.
    func plumBackground() -> some View {
        background(Color.plum.ignoresSafeArea())
    }
}

/// Big purple button.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryButton(configuration: configuration)
    }

    private struct PrimaryButton: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.headline)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient.tsinghua)
                        .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)
                }
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
        }
    }
}

/// White button with purple outline.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.tsinghua)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Color.white.opacity(configuration.isPressed ? 0.7 : 1),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.tsinghua.opacity(0.35), lineWidth: 1.5))
    }
}

/// Text field look used on the sign-up and login screens.
struct FieldBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.tsinghua.opacity(0.15), lineWidth: 1))
    }
}

extension View {
    func fieldStyle() -> some View { modifier(FieldBackground()) }
}
