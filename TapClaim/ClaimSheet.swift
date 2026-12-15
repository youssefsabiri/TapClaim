//
//  ClaimSheet.swift
//  Tagging. Opens in VOICE mode: "Say the food and when it expires".
//  → confirmation card (food + date) → Claim.
//  Falls back to the TYPE form whenever voice doesn't work (no permission,
//  nothing heard, no food understood) or when the user prefers typing.
//

import SwiftUI

struct ClaimSheet: View {
    let minor: Int

    @EnvironmentObject private var claims: ClaimStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var listener = SpeechListener()

    private enum Mode { case voice, form }

    @State private var mode: Mode = .voice
    @State private var foodName = ""
    @State private var expiry: Date?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    switch mode {
                    case .voice: voiceContent
                    case .form: formContent
                    }
                    ErrorText(message: error)
                }
                .padding(24)
            }
            .plumBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        listener.cancel()
                        dismiss()
                    }
                }
            }
            .task { await listener.start() }
            .onChange(of: listener.state) { _, state in
                if state == .finished { applyTranscript() }
            }
            .onDisappear { listener.cancel() }
        }
        .tint(Color.tsinghua)
    }

    private var header: some View {
        HStack(spacing: 14) {
            TagBadge(minor: minor, size: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text("Claim Tag \(minor)")
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .foregroundStyle(Color.tsinghuaDeep)
                Text(mode == .voice ? "Just say what it is and when it expires." : "Type the food and pick a date.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
            }
        }
    }

    // MARK: Voice mode

    @ViewBuilder
    private var voiceContent: some View {
        switch listener.state {
        case .idle, .listening:
            listeningCard
        case .finished:
            confirmationCard
        case .failed(let reason):
            failedCard(reason)
        }
    }

    private var listeningCard: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(Color.tsinghua.opacity(0.12))
                    .frame(width: 150, height: 150)
                    .scaleEffect(1 + listener.level * 0.35)
                    .animation(.easeOut(duration: 0.15), value: listener.level)
                Circle()
                    .fill(LinearGradient.tsinghua)
                    .frame(width: 96, height: 96)
                Image(systemName: "mic.fill")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            .padding(.top, 6)

            Text(listener.transcript.isEmpty ? "Listening…" : "“\(listener.transcript)”")
                .font(listener.transcript.isEmpty ? .headline : .title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(listener.transcript.isEmpty ? Color.secondary : Color.primary)

            if listener.transcript.isEmpty {
                Text("For example: “Greek yogurt, expires Friday”\nor “Leftover rice, in 3 days”")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.secondary)
            }

            HStack(spacing: 10) {
                Button("Type instead") { switchToForm() }
                    .buttonStyle(SecondaryButtonStyle())
                if !listener.transcript.isEmpty {
                    Button("Done") { listener.finishNow() }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
        .frame(maxWidth: .infinity)
        .card(padding: 20)
    }

    private var confirmationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("“\(listener.transcript)”")
                .font(.footnote)
                .foregroundStyle(Color.secondary)

            if foodName.isEmpty {
                Label("I didn't catch the food name.", systemImage: "questionmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(Color.orange)
            } else {
                Text(foodName)
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .foregroundStyle(Color.tsinghuaDeep)
            }

            if let expiry {
                Label("Expires \(expiry.formatted(.dateTime.weekday(.wide).day().month(.wide)))",
                      systemImage: "calendar")
                    .font(.headline)
                    .foregroundStyle(Color.tsinghua)
            } else if !foodName.isEmpty {
                Text("When does it expire?").font(.headline).foregroundStyle(Color.tsinghuaDeep)
            }

            QuickDatePicker(selection: $expiry)

            if foodName.isEmpty {
                HStack(spacing: 10) {
                    Button("Try again") { Task { await listener.start() } }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("Type instead") { switchToForm() }
                        .buttonStyle(SecondaryButtonStyle())
                }
            } else {
                Button {
                    Task { await claim() }
                } label: {
                    if busy { ProgressView().tint(Color.white) } else { Text("Claim Tag \(minor)") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(expiry == nil || busy)

                HStack(spacing: 10) {
                    Button { Task { await listener.start() } } label: {
                        Label("Say again", systemImage: "mic")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button { switchToForm() } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
        .card(padding: 20)
    }

    private func failedCard(_ reason: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "mic.slash.fill")
                .font(.system(size: 36))
                .foregroundStyle(Color.orange)
            Text(reason)
                .font(.headline)
                .multilineTextAlignment(.center)
            Button("Try again") { Task { await listener.start() } }
                .buttonStyle(PrimaryButtonStyle())
            Button("Type instead") { switchToForm() }
                .buttonStyle(SecondaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .card(padding: 20)
    }

    // MARK: Form mode (typing)

    private var formContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("What's the food?").font(.headline).foregroundStyle(Color.tsinghuaDeep)
                TextField("e.g. Greek yogurt", text: $foodName)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .fieldStyle()
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("When does it expire?").font(.headline).foregroundStyle(Color.tsinghuaDeep)
                QuickDatePicker(selection: $expiry)
                DatePicker("Expiry date",
                           selection: Binding(get: { expiry ?? defaultExpiry }, set: { expiry = $0 }),
                           in: Calendar.current.startOfDay(for: Date())...,
                           displayedComponents: .date)
                    .card(padding: 14)
            }
            Button {
                Task { await claim() }
            } label: {
                if busy { ProgressView().tint(Color.white) } else { Text("Claim Tag \(minor)") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(trimmed.isEmpty || busy)

            Button { switchToVoice() } label: {
                Label("Use voice instead", systemImage: "mic.fill")
                    .frame(maxWidth: .infinity)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.tsinghua)
        }
    }

    // MARK: Actions

    private var defaultExpiry: Date {
        Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    }

    private var trimmed: String { foodName.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func applyTranscript() {
        let result = ClaimParser.parse(listener.transcript)
        foodName = result.food ?? ""
        expiry = result.date
    }

    private func switchToForm() {
        listener.cancel()
        withAnimation(.snappy) { mode = .form }
    }

    private func switchToVoice() {
        withAnimation(.snappy) { mode = .voice }
        Task { await listener.start() }
    }

    private func claim() async {
        guard !trimmed.isEmpty else { return }
        busy = true
        error = nil
        do {
            try await claims.claim(minor: minor, foodName: trimmed, expiry: expiry ?? defaultExpiry)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}

/// Today / Tomorrow / 3 days / 1 week chips.
struct QuickDatePicker: View {
    @Binding var selection: Date?

    private struct Pick: Hashable { let title: String; let days: Int }
    private let picks = [Pick(title: "Today", days: 0), Pick(title: "Tomorrow", days: 1),
                         Pick(title: "3 days", days: 3), Pick(title: "1 week", days: 7)]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(picks, id: \.self) { pick in
                let selected = isSelected(pick.days)
                Button(pick.title) {
                    selection = Calendar.current.date(byAdding: .day, value: pick.days,
                                                      to: Calendar.current.startOfDay(for: Date()))
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(selected ? AnyShapeStyle(LinearGradient.tsinghua) : AnyShapeStyle(Color.plumSoft),
                            in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.tsinghua)
                .buttonStyle(.plain)
            }
        }
    }

    private func isSelected(_ days: Int) -> Bool {
        guard let selection,
              let target = Calendar.current.date(byAdding: .day, value: days, to: Date()) else { return false }
        return Calendar.current.isDate(target, inSameDayAs: selection)
    }
}
