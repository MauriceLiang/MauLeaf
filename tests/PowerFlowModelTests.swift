import Foundation

@main
enum PowerFlowModelTests {
    static func main() {
        let battery = MauLeafPowerFlow(snapshot: .init(
            percent: 85, isCharging: false, isFullyCharged: false,
            isACConnected: false, batteryPowerWatts: -8.41,
            adapterInputWatts: 27, systemLoadWatts: 11
        ))
        check(battery.mode == .battery && battery.adapterWatts == nil,
              "battery mode ignores stale adapter telemetry after unplug")
        check(battery.systemWatts == 8.41 && battery.batteryWatts == -8.41,
              "battery discharge is the system power source")

        let charging = MauLeafPowerFlow(snapshot: .init(
            percent: 70, isCharging: true, isFullyCharged: false,
            isACConnected: true, batteryPowerWatts: 8.41,
            adapterInputWatts: 27, systemLoadWatts: nil
        ))
        check(charging.mode == .charging && charging.adapterWatts == 27,
              "measured adapter input is the source when charging")
        check(abs((charging.systemWatts ?? 0) - 18.59) < 0.001,
              "system draw is derived from same-sample adapter and battery energy budget")

        let resting = MauLeafPowerFlow(snapshot: .init(
            percent: 85, isCharging: false, isFullyCharged: true,
            isACConnected: true, batteryPowerWatts: 0.05,
            adapterInputWatts: 7.1, systemLoadWatts: nil
        ))
        check(resting.mode == .adapter && resting.systemWatts == 7.1,
              "adapter-only branch contains no fake battery charge node")

        let assist = MauLeafPowerFlow(snapshot: .init(
            percent: 95, isCharging: false, isFullyCharged: false,
            isACConnected: true, batteryPowerWatts: -9.9,
            adapterInputWatts: 0.5, systemLoadWatts: nil
        ))
        check(assist.mode == .assisted && abs((assist.systemWatts ?? 0) - 10.4) < 0.001,
              "plugged in but battery still draining shows both power sources")

        let partial = MauLeafPowerFlow(snapshot: .init(
            percent: 90, isCharging: true, isFullyCharged: false,
            isACConnected: true, batteryPowerWatts: 8.41,
            adapterInputWatts: nil, systemLoadWatts: nil
        ))
        check(partial.mode == .charging && partial.systemWatts == nil,
              "no adapter input means system watts are unknown, not invented")

        let inconsistent = MauLeafPowerFlow(snapshot: .init(
            percent: 90, isCharging: true, isFullyCharged: false,
            isACConnected: true, batteryPowerWatts: 15,
            adapterInputWatts: 2, systemLoadWatts: 9
        ))
        check(inconsistent.systemWatts == nil,
              "contradictory watt readings must not produce negative system load")

        let unknown = MauLeafPowerFlow(snapshot: .init(
            percent: nil, isCharging: false, isFullyCharged: false,
            isACConnected: nil, batteryPowerWatts: -5,
            adapterInputWatts: 10
        ))
        check(unknown.mode == .unavailable && unknown.systemWatts == nil,
              "unknown physical power state must not create a fictional flow")
        check(MauLeafPowerFlow.display(nil) == "—"
              && MauLeafPowerFlow.display(.infinity) == "—"
              && MauLeafPowerFlow.display(8.41) == "8.4 W",
              "unknown watts are displayed as dashes, measured watts are compact")
        testStableTopology()
        print("PowerFlowModelTests: PASS (battery, adapter, charge, assist, unknown, stale/missing data, asymmetric hysteresis, zero-watt exit and pulse rejection)")
    }

    private static func testStableTopology() {
        func sample(_ watts: Double?, input: Double = 12, connected: Bool? = true,
                    charging: Bool = true) -> MauLeafPowerFlow {
            MauLeafPowerFlow(snapshot: .init(
                percent: 83, isCharging: charging, isFullyCharged: false,
                isACConnected: connected, batteryPowerWatts: watts,
                adapterInputWatts: input
            ))
        }
        var stable = MauLeafPowerFlowStabilizer()
        check(stable.accept(sample(8), at: 0).mode == .charging, "initial real charging is visible")
        // Reproduce the exact fix3 screenshot: OS still reports charging,
        // adapter input equals system watts, and the pack is at zero.
        let stopped = stable.accept(sample(0, input: 5.6), at: 2)
        check(stopped.mode == .adapter && stopped.batteryWatts == nil
              && stopped.adapterWatts == 5.6 && stopped.systemWatts == 5.6,
              "zero watts immediately removes the battery node and charging badge")

        // Alternating zero/positive pulses must not reinsert the node.
        for index in 0..<10 {
            let time = 4.0 + Double(index) * 4
            let pulse = stable.accept(sample(3, input: 9), at: time)
            check(pulse.mode == .adapter && pulse.batteryWatts == nil
                  && pulse.adapterWatts == 9 && pulse.systemWatts == 6,
                  "single pulse is hidden without inventing system watts")
            check(stable.accept(sample(0), at: time + 2).mode == .adapter,
                  "rest resets the candidate; no branch flicker")
        }
        check(stable.accept(sample(0.4), at: 44).mode == .adapter
              && stable.accept(sample(0.5), at: 46).mode == .adapter,
              "entry hysteresis rejects near-zero chatter")
        check(stable.accept(sample(6), at: 48).mode == .adapter, "new charge candidate")
        check(stable.accept(sample(6), at: 48.1).mode == .adapter,
              "burst observations cannot confirm prematurely")
        stable.resetCandidate()
        check(stable.accept(sample(6), at: 50).mode == .adapter,
              "firmware operation invalidates prior candidate")
        check(stable.accept(sample(6), at: 52).mode == .charging,
              "real sustained charging still appears")
        check(stable.accept(sample(0.4), at: 54).mode == .charging,
              "confirmed charging keeps lower exit threshold")
        let rest = stable.accept(sample(0.3), at: 56)
        check(rest.mode == .adapter && rest.batteryWatts == nil,
              "near-zero exit threshold is immediate")
        check(stable.accept(sample(6), at: 58).mode == .adapter
              && stable.accept(sample(6), at: 60).mode == .charging,
              "real charging resumes after spaced confirmation")
        let opposite = stable.accept(sample(-3), at: 62)
        check(opposite.mode == .adapter && opposite.batteryWatts == nil,
              "direction reversal cannot retain a stale charging branch")
        check(stable.accept(sample(-3), at: 64).mode == .assisted,
              "sustained battery assist still appears")
        check(stable.accept(sample(-0.4), at: 66).mode == .assisted,
              "confirmed assist keeps lower exit threshold")
        check(stable.accept(sample(0), at: 68).mode == .adapter,
              "zero battery assist exits immediately")
        check(stable.accept(sample(6), at: 70).mode == .adapter
              && stable.accept(sample(nil), at: 72).mode == .adapter
              && stable.accept(sample(6), at: 74).mode == .adapter,
              "missing telemetry cancels candidate instead of faking power")
        check(stable.accept(sample(-5, connected: false), at: 74.1).mode == .battery,
              "physical unplug is immediate")
        check(stable.accept(sample(0, connected: true), at: 74.2, immediate: true).mode == .adapter,
              "physical reconnect is immediate")
        check(stable.accept(sample(0.4), at: 74.3, immediate: true).mode == .adapter,
              "immediate registry update cannot create a marginal branch")
        check(stable.accept(sample(nil, connected: nil), at: 74.4).mode == .unavailable,
              "unknown physical state does not retain fictional flow")
    }

    private static func check(_ ok: @autoclosure () -> Bool, _ reason: String) {
        if !ok() { fputs("FAIL: \(reason)\n", stderr); exit(1) }
    }
}
