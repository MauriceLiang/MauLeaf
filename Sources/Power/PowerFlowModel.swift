import Foundation

/// Read-only diagram data. Values are measured/derived from one system
/// battery snapshot, never inferred from adapter nameplate wattage.
struct MauLeafPowerFlow: Equatable {
    enum Mode: Equatable {
        case battery, adapter, charging, assisted, unavailable
    }

    let mode: Mode
    let adapterWatts: Double?
    /// Positive = into battery; negative = battery delivering power.
    let batteryWatts: Double?
    let systemWatts: Double?
    // Preserve the signed measurement even when the visible topology has
    // no battery node. This is display-only, never an SMC write condition.
    private let measuredBatteryWatts: Double?

    var externalConnected: Bool? {
        switch mode {
        case .battery: return false
        case .adapter, .charging, .assisted: return true
        case .unavailable: return nil
        }
    }

    init(snapshot: MauLeafBatterySnapshot?) {
        guard let snapshot, let connected = snapshot.isACConnected else {
            mode = .unavailable
            adapterWatts = nil
            batteryWatts = nil
            systemWatts = nil
            measuredBatteryWatts = nil
            return
        }
        let pack = Self.validSigned(snapshot.batteryPowerWatts)
        measuredBatteryWatts = pack
        let input = connected ? Self.valid(snapshot.adapterInputWatts) : nil
        // The telemetry dictionary can be stale after a plug/unplug.
        // Do not mix unrelated samples into a false, balanced flow.
        if !connected {
            mode = .battery
            adapterWatts = nil
            batteryWatts = pack.flatMap { $0 < -0.3 ? $0 : nil }
            systemWatts = batteryWatts.map { -$0 }
        } else if let pack, pack < -0.3 {
            mode = .assisted
            adapterWatts = input
            batteryWatts = pack
            systemWatts = input.map { $0 - pack }
        } else if snapshot.isCharging, let pack, pack > 0.3 {
            mode = .charging
            adapterWatts = input
            batteryWatts = pack
            systemWatts = input.flatMap { $0 >= pack ? $0 - pack : nil }
        } else {
            mode = .adapter
            adapterWatts = input
            batteryWatts = nil
            systemWatts = input ?? Self.valid(snapshot.systemLoadWatts)
        }
    }

    private init(mode: Mode, adapterWatts: Double?, batteryWatts: Double?,
                 systemWatts: Double?, measuredBatteryWatts: Double?) {
        self.mode = mode
        self.adapterWatts = adapterWatts
        self.batteryWatts = batteryWatts
        self.systemWatts = systemWatts
        self.measuredBatteryWatts = measuredBatteryWatts
    }

    // Keep the confirmed topology during a transient sample, but never
    // carry forward old watts or manufacture a battery-flow measurement.
    fileprivate func displaying(_ confirmed: Mode) -> Self {
        guard confirmed != mode, externalConnected == true else { return self }
        let pack: Double?
        switch confirmed {
        case .charging: pack = measuredBatteryWatts.flatMap { $0 >= 0 ? $0 : nil }
        case .assisted: pack = measuredBatteryWatts.flatMap { $0 <= 0 ? $0 : nil }
        default: pack = nil
        }
        // A contradictory direction cannot supply a valid balanced total.
        let load: Double?
        if confirmed == .adapter {
            load = systemWatts
        } else if let input = adapterWatts, let pack, input - pack >= 0 {
            load = Self.valid(input - pack)
        } else {
            load = nil
        }
        return Self(mode: confirmed, adapterWatts: adapterWatts, batteryWatts: pack,
                    systemWatts: load, measuredBatteryWatts: measuredBatteryWatts)
    }

    private static func valid(_ value: Double?) -> Double? {
        guard let value, value.isFinite, (0...250).contains(value) else { return nil }
        return value
    }

    private static func validSigned(_ value: Double?) -> Double? {
        guard let value, value.isFinite, (-250...250).contains(value) else { return nil }
        return value
    }

    static func display(_ watts: Double?) -> String {
        guard let watts, watts.isFinite, (0...250).contains(watts) else { return "—" }
        return String(format: "%.1f W", watts)
    }

    var hasPowerReading: Bool {
        adapterWatts != nil || batteryWatts != nil || systemWatts != nil
    }
}

// Display topology is deliberately independent of firmware policy. A genuine
// physical connection change is immediate; within one AC session, require
// two spaced observations before inserting/removing a battery branch.
// Existing active flow has the original 0.3 W exit threshold; entering a
// different flow from the resting topology requires at least 0.6 W.
struct MauLeafPowerFlowStabilizer {
    private(set) var confirmed: MauLeafPowerFlow.Mode?
    private var candidate: MauLeafPowerFlow.Mode?
    private var candidateSince: TimeInterval?
    private static let entryWatts = 0.6
    private static let minimumConfirmationInterval: TimeInterval = 0.75

    mutating func resetCandidate() {
        candidate = nil
        candidateSince = nil
    }

    mutating func accept(_ sample: MauLeafPowerFlow, at uptime: TimeInterval,
                         immediate: Bool = false) -> MauLeafPowerFlow {
        guard let previous = confirmed, !immediate,
              sample.externalConnected == true,
              previous == .adapter || previous == .charging || previous == .assisted else {
            confirmed = sample.mode
            resetCandidate()
            return sample
        }

        var proposed = sample.mode
        if proposed != previous, (proposed == .charging || proposed == .assisted),
           abs(sample.batteryWatts ?? 0) < Self.entryWatts {
            proposed = .adapter
        }
        if proposed == previous {
            resetCandidate()
        } else if proposed != candidate {
            candidate = proposed
            candidateSince = uptime
        } else if let since = candidateSince,
                  uptime - since >= Self.minimumConfirmationInterval {
            confirmed = proposed
            resetCandidate()
        }
        return sample.displaying(confirmed ?? sample.mode)
    }
}
