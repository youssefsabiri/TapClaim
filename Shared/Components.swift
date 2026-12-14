//
//  Components.swift
//  Small reusable UI pieces.
//

import SwiftUI

/// Round purple badge with the tag number written on the physical tag.
struct TagBadge: View {
    let minor: Int
    var size: CGFloat = 46
    var dimmed = false

    var body: some View {
        ZStack {
            Circle().fill(dimmed ? AnyShapeStyle(Color.gray.opacity(0.35)) : AnyShapeStyle(LinearGradient.tsinghua))
            Circle().stroke(Color.white.opacity(0.6), lineWidth: 2).padding(4)
            VStack(spacing: -2) {
                Text("TAG").font(.system(size: size * 0.17, weight: .bold, design: .rounded))
                    .opacity(0.8)
                Text("\(minor)").font(.system(size: size * 0.4, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(Color.white)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Tag \(minor)")
    }
}

/// Phone-style signal bars: green (strong), orange (medium), red (weak).
struct SignalBars: View {
    let bars: Int   // 0...4

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(0..<4, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(index < bars ? color : Color.gray.opacity(0.25))
                    .frame(width: 5, height: CGFloat(6 + index * 4))
            }
        }
        .accessibilityLabel("Signal \(bars) of 4")
    }

    private var color: Color {
        switch bars {
        case 3...: return .green
        case 2: return .orange
        default: return .red
        }
    }
}

/// Coloured pill: "2 days left", "Expires tomorrow", "Expired".
struct ExpiryPill: View {
    let claim: Claim
    var muted = false

    var body: some View {
        Text(claim.expiryText)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background((muted ? Color.gray : claim.expiryColor).opacity(0.15), in: Capsule())
            .foregroundStyle(muted ? Color.gray : claim.expiryColor)
    }
}

/// Small rounded label, e.g. NEAREST or Yours.
struct Pill: View {
    let text: String
    var color: Color = .tsinghua
    var filled = true

    var body: some View {
        Text(text)
            .font(.caption2.weight(.heavy))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(filled ? color : color.opacity(0.12), in: Capsule())
            .foregroundStyle(filled ? Color.white : color)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.title3.bold())
            .foregroundStyle(Color.tsinghuaDeep)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}

/// App logo drawn in code (matches the app icon).
struct LogoMark: View {
    var size: CGFloat = 96
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(LinearGradient.tsinghua)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: size, height: size)
        .shadow(color: Color.tsinghua.opacity(0.35), radius: 14, y: 8)
    }
}

/// Shows an error message in red under a form.
struct ErrorText: View {
    let message: String?
    var body: some View {
        if let message {
            Label(message, systemImage: "exclamationmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(Color.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
