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
        print("PowerFlowModelTests: PASS (battery, adapter, charge, assist, unknown, stale/missing data, mode hysteresis and confirmation)")
    }

    private static func testStableTopology() {
        func sample(_ watts: Double?, input: Double = 12, connected: Bool? = true) -> MauLeafPowerFlow {
            MauLeafPowerFlow(snapshot: .init(
                percent: 80, isCharging: true, isFullyCharged: false,
                isACConnected: connected, batteryPowerWatts: watts,
                adapterInputWatts: input
            ))
        }
        var stable = MauLeafPowerFlowStabilizer()
        check(stable.accept(sample(8), at: 0).mode == .charging, "initial real charging is visible")
        let firstRest = stable.accept(sample(0.1, input: 9), at: 2)
        check(firstRest.mode == .charging && firstRest.batteryWatts == 0.1
              && firstRest.adapterWatts == 9, "topology stays but watts remain fresh")
        check(stable.accept(sample(8), at: 4).mode == .charging, "alternating sample cancels transition")
        check(stable.accept(sample(0), at: 6).mode == .charging, "single resting sample is insufficient")
        check(stable.accept(sample(0), at: 6.1).mode == .charging, "burst samples cannot confirm prematurely")
        check(stable.accept(sample(0), at: 8).mode == .adapter, "sustained rest removes charging branch")
        check(stable.accept(sample(0.4), at: 10).mode == .adapter
              && stable.accept(sample(0.5), at: 12).mode == .adapter, "entry hysteresis rejects near-zero chatter")
        check(stable.accept(sample(5), at: 14).mode == .adapter, "isolated charge pulse cannot insert branch")
        check(stable.accept(sample(0), at: 16).mode == .adapter, "rest clears charge candidate")
        check(stable.accept(sample(6), at: 18).mode == .adapter, "new charge candidate")
        stable.resetCandidate()
        check(stable.accept(sample(6), at: 20).mode == .adapter, "firmware operation invalidates prior candidate")
        check(stable.accept(sample(6), at: 22).mode == .charging, "real sustained charging still appears")
        let opposite = stable.accept(sample(-3), at: 24)
        check(opposite.mode == .charging && opposite.batteryWatts == nil && opposite.systemWatts == nil,
              "opposite current direction never appears as fictional charging watts")
        check(stable.accept(sample(-3), at: 26).mode == .assisted, "sustained battery assist still appears")
        check(stable.accept(sample(-5, connected: false), at: 26.1).mode == .battery,
              "physical unplug is immediate")
        check(stable.accept(sample(0, connected: true), at: 26.2).mode == .adapter,
              "physical reconnect is immediate")
        check(stable.accept(sample(nil, connected: nil), at: 26.3).mode == .unavailable,
              "unknown physical state does not retain fictional flow")
    }

    private static func check(_ ok: @autoclosure () -> Bool, _ reason: String) {
        if !ok() { fputs("FAIL: \(reason)\n", stderr); exit(1) }
    }
}
