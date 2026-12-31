// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import WakebookCore

private func awake(_ external: Bool?, _ soc: Int?, _ minutes: Double, _ c: Config = Config()) -> Bool {
    shouldStayAwake(external: external, soc: soc, secondsOnBattery: minutes * 60, config: c)
}

@Test func staysAwakeOnWallPowerAtAnyCharge() {
    #expect(awake(true, 5, 0))
    #expect(awake(true, nil, 0))
}

@Test func batteryIsLimitedByTimeAndCharge() {
    #expect(awake(false, 50, 29))
    #expect(!awake(false, 50, 30))
    #expect(awake(false, 20, 1))
    #expect(!awake(false, 19, 1))
}

@Test func unreadablePowerSourceKeepsRemoteAccess() {
    #expect(awake(nil, nil, 0))
}

@Test func awakeCanBeSwitchedOff() {
    var c = Config(); c.awakeMode = .off
    #expect(!awake(true, 50, 0, c))
}

@Test func holdUsesFixedLimit() {
    for soc in [10, 50, 98] {
        #expect(chargeTarget(soc: soc, phase: .charging, config: Config()).limit == 50)
    }
}

@Test func offHasNoLimit() {
    var c = Config(); c.chargeMode = .off
    #expect(chargeTarget(soc: 50, phase: .charging, config: c).limit == nil)
}

@Test func cycleSwitchesOnlyAtTheEnds() {
    var c = Config(); c.chargeMode = .cycle
    #expect(chargeTarget(soc: 98, phase: .charging, config: c) == ChargeTarget(limit: 40, phase: .draining))
    #expect(chargeTarget(soc: 50, phase: .draining, config: c) == ChargeTarget(limit: 40, phase: .draining))
    #expect(chargeTarget(soc: 50, phase: .charging, config: c) == ChargeTarget(limit: 60, phase: .charging))
    #expect(chargeTarget(soc: 30, phase: .draining, config: c) == ChargeTarget(limit: 60, phase: .charging))
}

// macOS may settle one percent short of its limit; the cycle must not stall there.
@Test func cycleToleratesOnePercent() {
    var c = Config(); c.chargeMode = .cycle
    #expect(chargeTarget(soc: 41, phase: .draining, config: c).phase == .charging)
    #expect(chargeTarget(soc: 59, phase: .charging, config: c).phase == .draining)
}

@Test func configRejectsUnsafeValues() {
    var c = Config(); #expect(c.problem == nil)
    c.hold = 10; #expect(c.problem != nil)
    c = Config(); c.low = 60; c.high = 40; #expect(c.problem != nil)
    c = Config(); c.high = 100; #expect(c.problem != nil)
}

@Test func damagedConfigFallsBackToSafeDefaults() {
    #expect(Config.decode(Data("{kaputt".utf8)) == nil)
    #expect(Config.decode(Data(#"{"hold": 5}"#.utf8)) == nil)
    #expect(Config.decode(Data(#"{"hold": 55}"#.utf8))?.hold == 55)
    #expect(Config.decode(Data(#"{"hold": 55}"#.utf8))?.awakeMode == .closed)
}

@Test func parsesRegisteredLimits() {
    let text = """
    Battery level limits:
    ({
        Terminated = 0;
        chargeSocLimitReason = manualChargeLimit;
        chargeSocLimitSoc = 98;
    }, {
        Terminated = 1;
        chargeSocLimitReason = manualChargeLimit;
        chargeSocLimitSoc = 50;
    }, {
        Terminated = 0;
        chargeSocLimitReason = other;
        chargeSocLimitSoc = 70;
    })
    """
    #expect(registeredLimits(text) == [98])
    #expect(registeredLimits("No battery level limits set") == [])
}
