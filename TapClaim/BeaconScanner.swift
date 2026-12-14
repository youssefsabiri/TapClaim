//
//  BeaconScanner.swift
//  Finds the fridge's tags with CoreLocation iBeacon ranging (about once per second).
//

import Foundation
import CoreLocation

/// (minor, rssi) copied out of a CLBeacon so it can move safely to the main thread.
typealias BeaconReading = (minor: Int, rssi: Int)

@MainActor
final class BeaconScanner: NSObject, ObservableObject, CLLocationManagerDelegate {

    /// Tags heard recently, sorted by tag number.
    @Published private(set) var beacons: [DetectedBeacon] = []
    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined
    @Published private(set) var problem: String?

    private let manager = CLLocationManager()
    private let constraint = CLBeaconIdentityConstraint(uuid: AppConfig.beaconUUID, major: AppConfig.fridgeMajor)
    private var isRanging = false
    private var waitingForPermission = false
    private var seen: [Int: DetectedBeacon] = [:]
    private var tickTask: Task<Void, Never>?

    /// Not heard for this long → "Out of range"; after `removeAfter` it disappears.
    private let staleAfter: TimeInterval = 6
    private let removeAfter: TimeInterval = 30

    override init() {
        super.init()
        manager.delegate = self
        authorization = manager.authorizationStatus
    }

    var permissionDenied: Bool { authorization == .denied || authorization == .restricted }

    func start() {
        guard !isRanging else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            waitingForPermission = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            beginRanging()
        default:
            problem = "TapClaim needs Location access to find the tags on your food."
        }
    }

    func stop() {
        if isRanging { manager.stopRangingBeacons(satisfying: constraint) }
        isRanging = false
        tickTask?.cancel()
        tickTask = nil
    }

    private func beginRanging() {
        guard CLLocationManager.isRangingAvailable() else {
            problem = "This device can't detect TapClaim tags."
            return
        }
        problem = manager.accuracyAuthorization == .reducedAccuracy
            ? "Turn on Precise Location for TapClaim in Settings so it can find tags."
            : nil
        manager.startRangingBeacons(satisfying: constraint)
        isRanging = true
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                self?.tick()
            }
        }
    }

    private func tick() {
        let now = Date()
        for (minor, var beacon) in seen {
            let age = now.timeIntervalSince(beacon.lastSeen)
            if age > removeAfter {
                seen[minor] = nil
            } else {
                beacon.isStale = age > staleAfter
                seen[minor] = beacon
            }
        }
        publish()
    }

    private func ingest(_ readings: [BeaconReading]) {
        let now = Date()
        for r in readings where r.rssi != 0 {   // 0 = not measured this round
            if var beacon = seen[r.minor] {
                beacon.rssi = r.rssi
                // Smooth: 60% old value + 40% new reading, so numbers don't jump around.
                beacon.smoothedRSSI = beacon.isStale ? Double(r.rssi) : beacon.smoothedRSSI * 0.6 + Double(r.rssi) * 0.4
                beacon.lastSeen = now
                beacon.isStale = false
                seen[r.minor] = beacon
            } else {
                seen[r.minor] = DetectedBeacon(minor: r.minor, rssi: r.rssi,
                                               smoothedRSSI: Double(r.rssi), lastSeen: now)
            }
        }
        publish()
    }

    private func publish() {
        let sorted = seen.values.sorted { $0.minor < $1.minor }
        if sorted != beacons { beacons = sorted }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                if self.waitingForPermission {
                    self.waitingForPermission = false
                    self.beginRanging()
                }
            case .denied, .restricted:
                self.problem = "TapClaim needs Location access to find the tags on your food."
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didRange beacons: [CLBeacon],
                                     satisfying beaconConstraint: CLBeaconIdentityConstraint) {
        let readings: [BeaconReading] = beacons.map { (minor: $0.minor.intValue, rssi: $0.rssi) }
        Task { @MainActor in self.ingest(readings) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didFailRangingFor beaconConstraint: CLBeaconIdentityConstraint,
                                     error: Error) {
        Task { @MainActor in
            self.problem = "Couldn't scan for tags. Make sure Bluetooth is on."
        }
    }
}
