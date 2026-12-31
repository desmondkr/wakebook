// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import WakebookCore

@Test func wifiRestartsBackOff() {
    #expect(!wifiRestartDue(secondsOffline: 179, attempts: 0))
    #expect(wifiRestartDue(secondsOffline: 180, attempts: 0))
    #expect(!wifiRestartDue(secondsOffline: 200, attempts: 1))
    #expect(wifiRestartDue(secondsOffline: 1800, attempts: 2))
    #expect(!wifiRestartDue(secondsOffline: 5000, attempts: 3))
    #expect(wifiRestartDue(secondsOffline: 5400, attempts: 3))
    #expect(wifiRestartDue(secondsOffline: 9000, attempts: 4))
}

@Test func findsTheWifiDevice() {
    let list = "\nHardware Port: Ethernet\nDevice: en5\nEthernet Address: x\n\nHardware Port: Wi-Fi\nDevice: en0\nEthernet Address: y\n"
    #expect(Wifi.device(in: list) == "en0")
    #expect(Wifi.device(in: "Hardware Port: Ethernet\nDevice: en5\n") == nil)
}

/// A simulated Wi-Fi that can refuse to come back on.
private final class FakeWifi {
    var on = true, refuses = false, commands: [Bool] = []
    let marker = NSTemporaryDirectory() + "wakebook-test-" + UUID().uuidString
    var marked: Bool { FileManager.default.fileExists(atPath: marker) }
    var wifi: WifiSwitch {
        WifiSwitch(marker: marker, isOn: { self.on }, set: { self.commands.append($0); if !($0 && self.refuses) { self.on = $0 } }, pause: { _ in })
    }
    deinit { try? FileManager.default.removeItem(atPath: marker) }
}

@Test func wifiRestartSwitchesOffAndOn() {
    let fake = FakeWifi()
    #expect(fake.wifi.restart())
    #expect(fake.commands == [false, true])
    #expect(!fake.marked)
}

@Test func wifiThatStayedOffIsSwitchedOnByTheNextAttempt() {
    let fake = FakeWifi()
    fake.refuses = true
    #expect(!fake.wifi.restart())
    #expect(!fake.on && fake.marked)
    fake.refuses = false
    #expect(fake.wifi.restart())
    #expect(fake.on && !fake.marked)
}

@Test func wifiSwitchedOffByTheUserStaysOff() {
    let fake = FakeWifi()
    fake.on = false
    #expect(!fake.wifi.restart())
    #expect(!fake.wifi.repair())
    #expect(fake.commands.isEmpty)
}

/// The user switched it back on and later off again: the old marker must not count anymore.
@Test func wifiMarkerIsForgottenOnceWifiIsOn() {
    let fake = FakeWifi()
    fake.refuses = true
    _ = fake.wifi.restart()
    fake.on = true
    _ = fake.wifi.repair()
    fake.on = false; fake.commands = []
    #expect(!fake.wifi.restart())
    #expect(fake.commands.isEmpty)
}

@Test func oldSettingsFilesKeepWorking() {
    #expect(Config.decode(Data(#"{"hold": 55}"#.utf8))?.wifiRecovery == true)
}

@Test func diagnosticsHoldFactsButNoPersonalData() {
    var s = Snapshot(); s.soc = 50; s.config = Config(); s.state = State()
    let e = Entry(date: Date(), soc: 50, celsius: nil, event: .adapterOff)
    let text = diagnostics(s, facts: RemoteFacts(), entries: [e])
    #expect(text.contains("Wakebook \(version)"))
    #expect(text.contains("adapterOff 50%"))
    #expect(!text.localizedCaseInsensitiveContains(NSUserName()))
    #expect(!text.contains(NSHomeDirectory()))
    #expect(!text.contains(ProcessInfo.processInfo.hostName))
}

@Test func appAndCodeShareTheVersion() throws {
    let plist = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../app/Info.plist").standardized
    #expect(NSDictionary(contentsOf: plist)?["CFBundleShortVersionString"] as? String == version)
}

/// Files from older versions only know on and off and must keep every value.
@Test func oldAwakeSettingIsTakenOver() {
    let on = Config.decode(Data(#"{"awake": true, "hold": 50, "keepDisplayOn": true}"#.utf8))
    #expect(on?.awakeMode == .closed)
    #expect(on?.hold == 50)
    #expect(on?.keepDisplayOn == true)
    #expect(Config.decode(Data(#"{"awake": false}"#.utf8))?.awakeMode == .off)
    #expect(Config.decode(Data(#"{"awake": true, "awakeMode": "open"}"#.utf8))?.awakeMode == .open)
}

@Test func lidOpenModeFollowsTheBatteryLimits() {
    var c = Config(); c.awakeMode = .open
    #expect(shouldStayAwake(external: true, soc: 50, secondsOnBattery: 0, config: c))
    #expect(!shouldStayAwake(external: false, soc: 10, secondsOnBattery: 0, config: c))
}

@Test func restoringDefaultsKeepsTheMacReachable() {
    var c = Config(); c.awakeMode = .open; c.hold = 70; c.wifiRecovery = false
    #expect(c.restored.awakeMode == .open)
    #expect(c.restored.hold == 50)
    #expect(c.restored.wifiRecovery)
}

@Test func installedDefaultsMatchTheCode() throws {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../scripts/config.default.json").standardized
    #expect(Config.decode(try Data(contentsOf: file)) == Config())
}
