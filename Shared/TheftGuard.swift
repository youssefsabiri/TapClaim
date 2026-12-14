//
//  TheftGuard.swift
//  Theft warning: if this phone stays within ~2 m (signal ≥ -68 dBm) of SOMEONE ELSE's
//  tag for 10 seconds without interruption, show "This food belongs to someone else".
//  It never reveals the owner's name. Each tag warns once per approach: it re-arms
//  after the phone has moved away.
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

    /// When the phone first came close to each tag (continuous streak).
    private var closeSince: [Int: Date] = [:]
    /// Last moment each tag was close.
    private var lastClose: [Int: Date] = [:]
    /// Tags that already warned during the current approach.
    private var warned: Set<Int> = []
    /// Short dips in signal (shorter than this) don't break the 10-second streak.
    private let allowedGap: TimeInterval = 2.5

    /// Run once per second.
    func evaluate(beacons: [DetectedBeacon], claims: [Int: Claim], me: UUID?) {
        guard let me else { return }
        let now = Date()

        for beacon in beacons {
            let m = beacon.minor
            guard let claim = claims[m], claim.ownerId != me else {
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
