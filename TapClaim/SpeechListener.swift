//
//  SpeechListener.swift  (iPhone)
//  Listens to one short sentence in English ("Greek yogurt, expires Friday").
//  • Uses on-device recognition when the iPhone supports it (works offline, good in China).
//  • Stops by itself after ~1.5 s of silence, or after 15 s at most.
//  • Reports clear failures so the UI can offer "Try again" or "Type instead".
//

import Foundation
import Speech
import AVFoundation

@MainActor
final class SpeechListener: ObservableObject {
    enum State: Equatable {
        case idle
        case listening
        case finished                 // got some words
        case failed(String)           // nothing usable – show the reason
    }

    @Published private(set) var transcript = ""
    @Published private(set) var state: State = .idle
    /// 0...1, for a little "voice level" animation.
    @Published private(set) var level: Double = 0

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var watchdog: Task<Void, Never>?
    private var startedAt = Date()
    private var lastHeard = Date()

    private let silenceToFinish: TimeInterval = 1.6
    private let nothingHeardTimeout: TimeInterval = 7
    private let maxDuration: TimeInterval = 15

    func start() async {
        stopAudio()
        transcript = ""
        level = 0

        guard await Self.speechPermission() else {
            state = .failed("Speech recognition is off for TapClaim. You can type instead, or allow it in Settings.")
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            state = .failed("TapClaim can't use the microphone. You can type instead, or allow it in Settings.")
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            state = .failed("Voice input isn't available right now. Please type instead.")
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
            request.contextualStrings = ["expires", "tomorrow", "yogurt", "leftovers", "best before"]
            self.request = request

            Self.installTap(on: engine.inputNode, request: request, owner: self)
            engine.prepare()
            try engine.start()

            state = .listening
            startedAt = Date()
            lastHeard = Date()
            task = recognizer.recognitionTask(with: request, resultHandler: Self.resultHandler(owner: self))
            startWatchdog()
        } catch {
            stopAudio()
            state = .failed("Couldn't start the microphone. Please type instead.")
        }
    }

    /// User tapped "Done" while speaking.
    func finishNow() {
        guard state == .listening else { return }
        finish()
    }

    func cancel() {
        stopAudio()
        state = .idle
    }

    // MARK: Internals

    private func handle(text: String?, isFinal: Bool, hadError: Bool) {
        guard state == .listening else { return }
        if let text, !text.isEmpty, text != transcript {
            transcript = text
            lastHeard = Date()
        }
        if isFinal {
            finish()
        } else if hadError {
            if transcript.isEmpty {
                stopAudio()
                state = .failed("Sorry, I didn't catch that.")
            } else {
                finish()
            }
        }
    }

    private func updateLevel(_ value: Double) {
        level = value
    }

    private func finish() {
        stopAudio()
        state = transcript.trimmingCharacters(in: .whitespaces).isEmpty
            ? .failed("Sorry, I didn't catch that.")
            : .finished
    }

    private func startWatchdog() {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, self.state == .listening else { return }
                let now = Date()
                if self.transcript.isEmpty, now.timeIntervalSince(self.startedAt) > self.nothingHeardTimeout {
                    self.stopAudio()
                    self.state = .failed("Sorry, I didn't hear anything.")
                    return
                }
                if !self.transcript.isEmpty, now.timeIntervalSince(self.lastHeard) > self.silenceToFinish {
                    self.finish()
                    return
                }
                if now.timeIntervalSince(self.startedAt) > self.maxDuration {
                    self.finish()
                    return
                }
            }
        }
    }

    private func stopAudio() {
        watchdog?.cancel()
        watchdog = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // These run on audio / speech threads, so they are kept outside the main actor.

    nonisolated private static func speechPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    nonisolated private static func installTap(on input: AVAudioInputNode,
                                               request: SFSpeechAudioBufferRecognitionRequest,
                                               owner: SpeechListener) {
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak owner] buffer, _ in
            request.append(buffer)
            // Rough loudness for the animation.
            guard let channel = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            guard count > 0 else { return }
            var sum: Float = 0
            for i in stride(from: 0, to: count, by: 8) { sum += abs(channel[i]) }
            let value = min(1, Double(sum / Float(max(1, count / 8))) * 12)
            Task { @MainActor in owner?.updateLevel(value) }
        }
    }

    nonisolated private static func resultHandler(owner: SpeechListener)
        -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { [weak owner] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let hadError = error != nil
            Task { @MainActor in owner?.handle(text: text, isFinal: isFinal, hadError: hadError) }
        }
    }
}
