//
//  TheftGuard.swift
//  Ownership check: if your phone is very close to a tag (strong signal) that belongs
//  to someone else, show "Warning: This item belongs to someone else!".
//
//  To avoid spamming you, each tag warns once per "approach": it re-arms only after
//  the signal has dropped back below the threshold (you put the item down / walked away).
//

import Foundation
import UIKit

struct TheftWarning: Identifiable {
    let id = UUID()
    let minor: Int
    let owner: String
    let foodName: String
    let rssi: Int
}

@MainActor
final class TheftGuard: ObservableObject {
    @Published var activeWarning: TheftWarning?

    /// Tags that already warned and must move away before they can warn again.
    private var disarmed: Set<Int> = []
    /// How far (in dB) the signal must fall below the threshold before a tag re-arms.
    private let rearmMargin = 5

    func evaluate(beacons: [DetectedBeacon],
                  store: ClaimStore,
                  currentUser: String,
                  threshold: Int,
                  enabled: Bool) {
        guard enabled else { return }

        for beacon in beacons {
            let signal = Int(beacon.smoothedRSSI.rounded())

            // Re-arm tags that have moved away again.
            if beacon.isStale || signal < threshold - rearmMargin {
                disarmed.remove(beacon.minor)
                continue
            }

            guard activeWarning == nil,                       // one popup at a time
                  signal > threshold,                         // e.g. -62 > -70 → very close
                  !disarmed.contains(beacon.minor),
                  let item = store.item(for: beacon.minor),   // the tag is claimed...
                  !item.isOwned(by: currentUser)              // ...by someone else
            else { continue }

            disarmed.insert(beacon.minor)
            activeWarning = TheftWarning(minor: beacon.minor,
                                         owner: item.owner,
                                         foodName: item.foodName,
                                         rssi: beacon.rssi)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)  // buzz
        }
    }

    /// Forget everything (e.g. after switching user).
    func reset() {
        disarmed = []
        activeWarning = nil
    }
}
