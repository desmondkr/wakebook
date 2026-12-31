// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import WakebookCore

private func healthy() -> Snapshot {
    var s = Snapshot()
    s.soc = 50; s.external = true; s.sleepDisabled = true; s.limits = [50, 50]
    s.config = Config(); s.state = State(); s.canLimitCharge = true
    return s
}

@Test func healthyHasNoProblem() {
    #expect(healthy().problem == nil)
    #expect(!healthy().limitPending)
}

@Test func reportsStoppedDaemon() {
    var s = healthy(); s.now = Date().addingTimeInterval(120)
    #expect(s.problem == .serviceStopped)
    s = healthy(); s.state = nil
    #expect(s.problem == .serviceStopped)
}

@Test func reportsMissingSleepBlockOnlyWhenWanted() {
    var s = healthy(); s.sleepDisabled = false
    #expect(s.problem == .mayFallAsleep)
    s.config?.awakeMode = .open
    #expect(s.problem == nil)
    s.config?.awakeMode = .off
    #expect(s.problem == nil)
}

@Test func reportsMissingPowerAdapter() {
    var s = healthy(); s.external = false
    #expect(s.problem == .noAdapter)
}

@Test func hidesTheLimitWhereItIsUnsupported() {
    var s = healthy(); s.canLimitCharge = false; s.limits = []
    #expect(s.targetLimit == nil)
    #expect(!s.limitPending)
    #expect(s.problem == nil)
}

@Test func showsPendingLimit() {
    var s = healthy(); s.limits = [60, 60]
    #expect(s.limitPending)
    s.config?.chargeMode = .off
    #expect(s.limitPending)
    s.limits = []
    #expect(!s.limitPending)
}
