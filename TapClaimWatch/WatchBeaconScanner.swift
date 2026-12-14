//
//  WatchBeaconScanner.swift  (Apple Watch)
//  watchOS has no iBeacon support, so the watch listens with CoreBluetooth for the
//  tags' Eddystone-UID signal (Slot 3). Its Namespace marks a TapClaim tag and its
//  Instance ID is the tag number.
//

import Foundation
import CoreBluetooth

@MainActor
final class WatchBeaconScanner: NSObject, ObservableObject, CBCentralManagerDelegate {

    @Published private(set) var beacons: [DetectedBeacon] = []
    @Published private(set) var problem: String?

    private var central: CBCentralManager?
    private var wantsToScan = false
    private var seen: [Int: DetectedBeacon] = [:]
    private var tickTask: Task<Void, Never>?

    private let staleAfter: TimeInterval = 6
    private let removeAfter: TimeInterval = 30
    nonisolated private static let eddystoneService = CBUUID(string: "FEAA")

    func start() {
        wantsToScan = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: nil)   // asks for Bluetooth permission
        } else if central?.state == .poweredOn {
            scan()
        }
        if tickTask == nil {
            tickTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    self?.tick()
                }
            }
        }
    }

    func stop() {
        wantsToScan = false
        central?.stopScan()
        tickTask?.cancel()
        tickTask = nil
    }

    private func scan() {
        central?.scanForPeripherals(withServices: [Self.eddystoneService],
                                    options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    private func handle(state: CBManagerState) {
        switch state {
        case .poweredOn:
            problem = nil
            if wantsToScan { scan() }
        case .poweredOff:
            problem = "Turn on Bluetooth"
        case .unauthorized:
            problem = "Allow Bluetooth for TapClaim in Settings"
        case .unsupported:
            problem = "This watch can't scan for tags"
        default:
            break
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

    private func ingest(minor: Int, rssi: Int) {
        let now = Date()
        if var beacon = seen[minor] {
            beacon.rssi = rssi
            beacon.smoothedRSSI = beacon.isStale ? Double(rssi) : beacon.smoothedRSSI * 0.6 + Double(rssi) * 0.4
            beacon.lastSeen = now
            beacon.isStale = false
            seen[minor] = beacon
        } else {
            seen[minor] = DetectedBeacon(minor: minor, rssi: rssi, smoothedRSSI: Double(rssi), lastSeen: now)
        }
        publish()
    }

    private func publish() {
        let sorted = seen.values.sorted { $0.minor < $1.minor }
        if sorted != beacons { beacons = sorted }
    }

    /// Eddystone-UID frame: [0x00, txPower, namespace(10 bytes), instance(6 bytes), reserved(2)]
    nonisolated static func tagNumber(fromEddystone data: Data) -> Int? {
        let bytes = [UInt8](data)
        guard bytes.count >= 18, bytes[0] == 0x00 else { return nil }
        guard Array(bytes[2..<12]) == AppConfig.eddystoneNamespace else { return nil }
        var value = 0
        for byte in bytes[12..<18] { value = (value << 8) | Int(byte) }
        return (1...65535).contains(value) ? value : nil
    }

    // MARK: CBCentralManagerDelegate

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor in self.handle(state: state) }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any],
                                    rssi RSSI: NSNumber) {
        guard let serviceData = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data],
              let frame = serviceData[Self.eddystoneService],
              let minor = Self.tagNumber(fromEddystone: frame) else { return }
        let rssi = RSSI.intValue
        guard rssi < 0, rssi > -120 else { return }
        Task { @MainActor in self.ingest(minor: minor, rssi: rssi) }
    }
}
