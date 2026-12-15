//
//  TheftGuard.swift
//  "Picked up" check: if this phone/watch stays within ~30–40 cm (signal ≥ -46 dBm) of
//  SOMEONE ELSE's tag for 3 seconds, it's probably in their hand. Then:
//   • this device gives a gentle nudge ("this belongs to another resident"),
//   • the owner is told privately that their item was picked up (no names either way).
//  Standing near the fridge no longer counts. Each tag nudges once per approach.
//
import Foundation
#if os(watchOS)
import WatchKit
#else
import UIKit
#endif

struct TheftWarning: Identifiable {
    let id = UUID()
    let minor: Int
    let foodName: String
}

@MainActor
final class TheftGuard: ObservableObject {
    @Published var warning: TheftWarning?
    /// Called once per pickup so the owner can be told (privately).
    var onPickup: ((Claim) -> Void)?

    /// When the phone first came close to each tag (continuous streak).
    private var closeSince: [Int: Date] = [:]
    /// Last moment each tag was close.
    private var lastClose: [Int: Date] = [:]
    /// Tags that already warned during the current approach.
    private var warned: Set<Int> = []
    /// Short dips in signal (shorter than this) don't break the 10-second streak.
    private let allowedGap: TimeInterval = 2.5

    /// Run once per second.
    func evaluate(beacons: [DetectedBeacon], claims: [Int: Claim], me: UUID?, sharedWithMe: Set<Int> = []) {
        guard let me else { return }
        let now = Date()

        for beacon in beacons {
            let m = beacon.minor
            // Mine, shared with me, or offered free → never a nudge.
            guard let claim = claims[m], claim.ownerId != me, !sharedWithMe.contains(m), !claim.isFree else {
                forget(m)
                continue
            }

            let isClose = !beacon.isStale && beacon.smoothedRSSI >= AppConfig.theftRSSI
            let gapTooLong = lastClose[m].map { now.timeIntervalSince($0) > allowedGap } ?? true

            if isClose {
                if gapTooLong {           // a new approach starts
                    closeSince[m] = now
                    warned.remove(m)
                }
                lastClose[m] = now
            } else if gapTooLong {        // moved away
                closeSince[m] = nil
                warned.remove(m)
            }

            if let since = closeSince[m],
               now.timeIntervalSince(since) >= AppConfig.theftSeconds,
               !warned.contains(m),
               warning == nil {
                warned.insert(m)
                warning = TheftWarning(minor: m, foodName: claim.foodName)
                onPickup?(claim)
                #if os(watchOS)
                WKInterfaceDevice.current().play(.notification)
                #else
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                #endif
            }
        }
    }

    private func forget(_ minor: Int) {
        closeSince[minor] = nil
        lastClose[minor] = nil
        warned.remove(minor)
    }

    func reset() {
        closeSince = [:]
        lastClose = [:]
        warned = []
        warning = nil
    }
}
