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
            return
        }
        let pack = Self.validSigned(snapshot.batteryPowerWatts)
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
                 systemWatts: Double?) {
        self.mode = mode
        self.adapterWatts = adapterWatts
        self.batteryWatts = batteryWatts
        self.systemWatts = systemWatts
    }

    // A not-yet-confirmed battery flow must not create a zero-watt node
    // or retain the previous direction. Keep the current measured values;
    // never reinterpret all adapter input as system load during a pulse.
    fileprivate var adapterOnlyWhileConfirming: Self {
        guard externalConnected == true, mode != .adapter else { return self }
        return Self(mode: .adapter, adapterWatts: adapterWatts, batteryWatts: nil,
                    systemWatts: systemWatts)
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

// Display-only asymmetric hysteresis. A zero/near-zero battery measurement
// exits the battery branch immediately (0.3 W model threshold). Re-entry
// within an AC session requires two spaced samples at or above 0.6 W.
// Never draw a stale charging node on top of an opposite or zero current.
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
        // Actual disconnect and unknown connection must not be delayed.
        guard sample.externalConnected == true else {
            confirmed = sample.mode
            resetCandidate()
            return sample
        }

        // This includes a valid zero measurement even if macOS still reports
        // IsCharging. Never retain a battery branch or its old watts here.
        if sample.mode == .adapter {
            confirmed = .adapter
            resetCandidate()
            return sample
        }

        // A consistent existing flow keeps the lower exit threshold.
        if !immediate, confirmed == sample.mode {
            resetCandidate()
            return sample
        }

        // A direction reversal removes the previous branch immediately.
        // A marginal pulse cannot establish a new branch, even on an
        // immediate registry update or initial connection observation.
        let strongEnough = abs(sample.batteryWatts ?? 0) >= Self.entryWatts
        guard strongEnough else {
            confirmed = .adapter
            resetCandidate()
            return sample.adapterOnlyWhileConfirming
        }

        // Initial/explicit physical-source updates remain immediate, but
        // ordinary live samples within the same AC session must confirm.
        if immediate || confirmed == nil || confirmed == .battery || confirmed == .unavailable {
            confirmed = sample.mode
            resetCandidate()
            return sample
        }

        confirmed = .adapter
        if sample.mode != candidate {
            candidate = sample.mode
            candidateSince = uptime
        } else if let since = candidateSince,
                  uptime - since >= Self.minimumConfirmationInterval {
            confirmed = sample.mode
            resetCandidate()
            return sample
        }
        return sample.adapterOnlyWhileConfirming
    }
}
