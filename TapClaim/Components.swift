//
//  Components.swift
//  Small reusable pieces of UI.
//

import SwiftUI

/// A little drawing of the tag: black for Holyiot (1–3), white for Radioland (4–9).
struct TagIcon: View {
    let minor: Int
    var size: CGFloat = 40

    var body: some View {
        let black = TagInfo(minor: minor).isBlack
        ZStack {
            Circle()
                .fill(black ? Color(white: 0.18) : Color.white)
            Circle()
                .stroke(Color.gray.opacity(0.5), lineWidth: 1)
            Circle()
                .stroke(black ? Color(white: 0.35) : Color(white: 0.85), lineWidth: 2)
                .padding(size * 0.22)
            Text("\(minor)")
                .font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                .foregroundStyle(black ? Color.white : Color.black)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(TagInfo(minor: minor).name)
    }
}

/// Signal bars driven by RSSI.
struct SignalBars: View {
    let level: Double   // 0...1

    var body: some View {
        Image(systemName: "cellularbars", variableValue: level)
            .foregroundStyle(level > 0.6 ? Color.green : (level > 0.3 ? Color.orange : Color.red))
    }
}

/// Coloured pill: "2 days left", "Expires tomorrow", "Expired".
struct ExpiryBadge: View {
    let item: ClaimedItem

    var body: some View {
        Text(item.expiryText)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(item.expiryColor.opacity(0.18), in: Capsule())
            .foregroundStyle(item.expiryColor)
    }
}
