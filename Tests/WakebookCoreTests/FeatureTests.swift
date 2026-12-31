// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import WakebookCore

@Test func heatPausesWithHysteresis() {
    var c = Config(); c.heatLimit = 40
    #expect(heat(39.9, previous: .normal, config: c) == .normal)
    #expect(heat(40, previous: .normal, config: c) == .hot)
    #expect(heat(38, previous: .hot, config: c) == .hot)
    #expect(heat(37, previous: .hot, config: c) == .normal)
    #expect(heat(45, previous: .hot, config: c) == .critical)
    #expect(heat(43, previous: .critical, config: c) == .critical)
    #expect(heat(42, previous: .critical, config: c) == .hot)
}

@Test func missingSensorOrSwitchedOffIsNormal() {
    #expect(heat(nil, previous: .hot, config: Config()) == .normal)
    var c = Config(); c.heatLimit = 0
    #expect(heat(60, previous: .hot, config: c) == .normal)
}

@Test func heatStopsChargingButNeverRaisesTheLimit() {
    #expect(chargeTarget(soc: 45, phase: .charging, config: Config(), heat: .hot).limit == 45)
    #expect(chargeTarget(soc: 70, phase: .charging, config: Config(), heat: .hot).limit == 50)
    #expect(chargeTarget(soc: 80, phase: .charging, config: Config(), full: true, heat: .hot).limit == 80)
    #expect(chargeTarget(soc: 12, phase: .charging, config: Config(), heat: .hot).limit == 50)
}

@Test func criticalHeatAllowsSleepOnlyOnBattery() {
    #expect(shouldStayAwake(external: true, soc: 50, secondsOnBattery: 0, config: Config(), heat: .critical))
    #expect(!shouldStayAwake(external: false, soc: 50, secondsOnBattery: 1, config: Config(), heat: .critical))
}

@Test func fullChargeLastsUntilUnplugged() {
    let start = Date(); var c = Config(); c.fullCharge = start
    func active(_ full: Bool, _ ext: Bool?, _ hours: Double = 1, done: Date? = nil) -> Bool {
        fullChargeActive(config: c, done: done, reachedFull: full, external: ext, now: start.addingTimeInterval(hours * 3600))
    }
    #expect(active(false, true))
    #expect(active(true, true))
    #expect(!active(true, false))
    #expect(active(false, false))
    #expect(!active(false, true, 25))
    #expect(!active(false, true, done: start))
    #expect(chargeTarget(soc: 50, phase: .charging, config: c, full: true).limit == nil)
}

@Test func fullChargeDateSurvivesTheFile() throws {
    var c = Config(); c.fullCharge = Date(timeIntervalSince1970: 1_800_000_000)
    let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
    #expect(Config.decode(try e.encode(c)) == c)
}

@Test func historySkipsDamagedLinesAndTrims() throws {
    let path = NSTemporaryDirectory() + UUID().uuidString
    defer { try? FileManager.default.removeItem(atPath: path) }
    let h = History(path: path), t = Date(timeIntervalSince1970: 1_800_000_000)
    h.append(Entry(date: t, soc: 50, celsius: 30, event: nil))
    let f = FileHandle(forWritingAtPath: path)!; f.seekToEndOfFile(); f.write(Data("{\"da\n".utf8)); f.closeFile()
    h.append(Entry(date: t.addingTimeInterval(60), soc: 49, celsius: nil, event: .adapterOff))
    #expect(h.read().map(\.soc) == [50, 49])
    h.trim(before: t.addingTimeInterval(1))
    #expect(h.read().map(\.event) == [.adapterOff])
}

@Test func readinessFindsTheGaps() {
    Strings.language = "en"
    var f = RemoteFacts()
    f.alive = true; f.sleepBlocked = true; f.external = true; f.fileVault = false; f.tools = ["SSH"]; f.autoUpdates = false
    #expect(!readiness(f).contains { $0.level == .fail })
    f.fileVault = true
    #expect(readiness(f).first { $0.title == "Restart" }?.detail.contains("on the Mac") == true)
    f.ssh = true
    #expect(readiness(f).first { $0.title == "Restart" }?.detail.contains("unlock the Mac over SSH") == true)
    f.external = false; f.online = false; f.alive = false
    #expect(readiness(f).filter { $0.level == .fail }.count == 3)
}

@Test func hangingCommandIsStopped() {
    let start = Date()
    #expect(run("/bin/sleep", ["20"], timeout: 0.5).status != 0)
    #expect(Date().timeIntervalSince(start) < 5)
}

@Test func reportsStuckChargeControl() {
    var s = Snapshot(); s.config = Config(); s.external = true; s.sleepDisabled = true
    s.state = State(); s.state?.chargeUpdated = Date().addingTimeInterval(-200)
    #expect(s.problem == .chargeStuck)
}
