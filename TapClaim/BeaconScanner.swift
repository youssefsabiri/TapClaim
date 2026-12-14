//
//  BeaconScanner.swift
//  Finds nearby TapClaim tags using CoreLocation iBeacon *ranging*.
//
//  How it works:
//   1. We tell iOS "look for iBeacons with this UUID (and Major = fridge number)".
//   2. About once per second iOS calls us back with every matching tag it can hear,
//      including its Minor (tag number) and RSSI (signal strength).
//   3. We smooth the signal, remember when we last heard each tag, and publish a list
//      that the screens show.
//
//  Note: iBeacon ranging does NOT work in the iOS Simulator. Turn on
//  "Demo mode" (Profile tab) to get fake tags when testing without an iPhone.
//

import Foundation
import CoreLocation

/// One raw reading copied out of a CLBeacon: (major, minor, rssi, accuracy, proximity).
/// A plain tuple is used so it can safely move from the CoreLocation callback to the main thread.
typealias BeaconReading = (major: Int, minor: Int, rssi: Int, accuracy: Double, proximity: Int)

@MainActor
final class BeaconScanner: NSObject, ObservableObject, CLLocationManagerDelegate {

    // MARK: Published state (the UI watches these)

    /// Tags heard recently, sorted by tag number.
    @Published private(set) var beacons: [DetectedBeacon] = []
    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined
    @Published private(set) var isScanning = false
    @Published private(set) var isDemo = false
    @Published private(set) var lastError: String?

    // MARK: Private

    private let manager = CLLocationManager()
    private var constraint: CLBeaconIdentityConstraint?
    private var waitingForPermission = false
    private var seen: [Int: DetectedBeacon] = [:]
    private var tickTask: Task<Void, Never>?
    private var demoTargets: [Int: Double] = [:]

    /// A tag not heard for this many seconds is shown as "out of range".
    private let staleAfter: TimeInterval = 6
    /// ...and removed from the list after this many seconds.
    private let removeAfter: TimeInterval = 30

    override init() {
        super.init()
        manager.delegate = self
        authorization = manager.authorizationStatus
    }

    // MARK: Start / stop

    /// Start looking for tags. Call again whenever the settings change.
    /// - Parameters:
    ///   - uuidString: the iBeacon UUID of your tags
    ///   - major: fridge number to filter on, or nil for "any fridge"
    ///   - demo: true = fake tags (for Simulator / no hardware)
    func start(uuidString: String, major: Int?, demo: Bool) {
        stop()
        lastError = nil
        isDemo = demo

        if demo {
            isScanning = true
            startTicking()
            return
        }

        let cleaned = uuidString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let uuid = UUID(uuidString: cleaned) else {
            lastError = "The beacon UUID in Profile → Beacon settings is not valid."
            return
        }

        if let major {
            constraint = CLBeaconIdentityConstraint(uuid: uuid, major: CLBeaconMajorValue(major))
        } else {
            constraint = CLBeaconIdentityConstraint(uuid: uuid)
        }

        switch manager.authorizationStatus {
        case .notDetermined:
            // First launch: iOS shows the "Allow location?" popup. We continue in
            // locationManagerDidChangeAuthorization once the user answers.
            waitingForPermission = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            beginRanging()
        default:
            lastError = "Location access is off. TapClaim needs it to detect tags."
        }
    }

    func stop() {
        if let constraint {
            manager.stopRangingBeacons(satisfying: constraint)
        }
        constraint = nil
        waitingForPermission = false
        tickTask?.cancel()
        tickTask = nil
        isScanning = false
        seen = [:]
        demoTargets = [:]
        publish()
    }

    private func beginRanging() {
        guard let constraint else { return }
        guard CLLocationManager.isRangingAvailable() else {
            lastError = "This device can't detect iBeacons (the Simulator can't – use Demo mode)."
            return
        }
        if manager.accuracyAuthorization == .reducedAccuracy {
            lastError = "Turn ON 'Precise Location' for TapClaim in iPhone Settings, or tags won't be found."
        }
        manager.startRangingBeacons(satisfying: constraint)
        isScanning = true
        startTicking()
    }

    /// Runs once per second: marks old tags as out of range, and drives Demo mode.
    private func startTicking() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                self?.tick()
            }
        }
    }

    private func tick() {
        if isDemo { simulateDemoTags() }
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

    // MARK: Handling readings

    private func ingest(_ readings: [BeaconReading]) {
        let now = Date()
        for r in readings where r.rssi != 0 {   // rssi 0 = iOS couldn't measure it this round
            if var beacon = seen[r.minor] {
                beacon.rssi = r.rssi
                // Exponential moving average: 60% old value + 40% new value.
                beacon.smoothedRSSI = beacon.smoothedRSSI * 0.6 + Double(r.rssi) * 0.4
                beacon.accuracy = r.accuracy
                beacon.proximity = Self.proximityName(r.proximity)
                beacon.lastSeen = now
                beacon.isStale = false
                seen[r.minor] = beacon
            } else {
                seen[r.minor] = DetectedBeacon(major: r.major,
                                               minor: r.minor,
                                               rssi: r.rssi,
                                               smoothedRSSI: Double(r.rssi),
                                               accuracy: r.accuracy,
                                               proximity: Self.proximityName(r.proximity),
                                               lastSeen: now)
            }
        }
        publish()
    }

    private func publish() {
        let sorted = seen.values.sorted { $0.minor < $1.minor }
        if sorted != beacons { beacons = sorted }
    }

    private static func proximityName(_ raw: Int) -> String {
        switch CLProximity(rawValue: raw) {
        case .immediate: return "Immediate"
        case .near: return "Near"
        case .far: return "Far"
        default: return "Unknown"
        }
    }

    // MARK: Demo mode (fake tags 1–5 whose signal drifts up and down)

    private func simulateDemoTags() {
        var readings: [BeaconReading] = []
        for minor in 1...5 {
            if demoTargets[minor] == nil || Int.random(in: 0..<7) == 0 {
                demoTargets[minor] = Double.random(in: -92 ... -50)
            }
            let target = demoTargets[minor] ?? -80
            let current = Double(seen[minor]?.rssi ?? -85)
            let next = current + (target - current) * 0.35 + Double.random(in: -3...3)
            let rssi = Int(next.rounded())
            let metres = pow(10, (Double(TapClaimDefaults.rssiAtOneMetre) - next) / 20)   // path-loss estimate
            let proximity = rssi > -55 ? 1 : (rssi > -75 ? 2 : 3)
            readings.append((major: 1, minor: minor, rssi: rssi, accuracy: metres, proximity: proximity))
        }
        ingest(readings)
    }

    // MARK: CLLocationManagerDelegate
    // iOS calls these. They are `nonisolated`, so we copy the values we need and
    // hop to the main thread before touching any @Published property.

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
                if !self.isDemo {
                    self.lastError = "Location access is off. TapClaim needs it to detect tags."
                }
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didRange beacons: [CLBeacon],
                                     satisfying beaconConstraint: CLBeaconIdentityConstraint) {
        let readings: [BeaconReading] = beacons.map {
            (major: $0.major.intValue,
             minor: $0.minor.intValue,
             rssi: $0.rssi,
             accuracy: $0.accuracy,
             proximity: $0.proximity.rawValue)
        }
        Task { @MainActor in
            self.ingest(readings)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didFailRangingFor beaconConstraint: CLBeaconIdentityConstraint,
                                     error: Error) {
        let message = error.localizedDescription
        Task { @MainActor in
            self.lastError = "Scanning failed: \(message)"
        }
    }
}
