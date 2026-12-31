// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import WakebookCore

let usage = """
wakebook status            show the current state
wakebook check             check whether this Mac stays reachable remotely
wakebook report [days]     summarize the history (default: 3 days)
wakebook awake on|open|off keep awake: also with the lid closed, only while it is open, or not at all
wakebook hold 50           hold the battery at 50%
wakebook cycle 40 60       let the battery move between 40 and 60%
wakebook full              charge fully once, then return to the hold level
wakebook charge-off        remove the charge limit
wakebook heat 43|off       pause charging from this battery temperature (°C)
wakebook battery 30 20     without power: stay awake up to 30 minutes and above 20%
wakebook display on|off    keep the display on, which also prevents locking
wakebook wifi on|off       restart Wi-Fi after an outage
wakebook defaults          restore the default settings
wakebook diagnose          print a report for bug reports, without personal data
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func requireRoot() { if geteuid() != 0 { fail("Please run this with sudo.") } }

/// Settings need root. install.sh allows exactly these commands without a password.
func rerunWithSudo() -> Never {
    let argv = ["sudo", "/Library/PrivilegedHelperTools/wakebook"] + CommandLine.arguments.dropFirst()
    var c = argv.map { strdup($0) } + [nil]
    execv("/usr/bin/sudo", &c)
    fail("Could not start sudo")
}

func change(_ body: (inout Config) -> Void) {
    if geteuid() != 0 { rerunWithSudo() }
    var c = FileManager.default.contents(atPath: Paths.config).flatMap(Config.decode) ?? Config()
    body(&c)
    if let p = c.problem { fail(p) }
    do { try writeJSON(c, to: Paths.config) } catch { fail("\(error)") }
    print("Saved.")
}

func status() {
    func yes(_ b: Bool?) -> String { b.map { $0 ? "yes" : "no" } ?? "unknown" }
    let s = Snapshot.read()
    print("Service running:   \(yes(s.alive))")
    print("Sleep blocked:     \(yes(s.sleepDisabled))")
    print("Power adapter:     \(yes(s.external))")
    print("Lid closed:        \(yes(s.lidClosed))")
    print("Battery:           \(s.soc.map { "\($0)%" } ?? "unknown") (\(s.milliamps ?? 0) mA)")
    print("Temperature:       \(Temperature.battery.map { "\(Int($0.rounded())) °C" } ?? "unknown")")
    if s.canLimitCharge {
        print("Active limit:      \(s.limits.isEmpty ? "none" : Set(s.limits).sorted().map { "\($0)%" }.joined(separator: ", "))")
    } else {
        print("Active limit:      not supported on this macOS version")
    }
    if let c = s.config {
        let mode = switch c.chargeMode {
        case .off: "no limit"
        case .hold: "hold at \(c.hold)%"
        case .cycle: "cycle between \(c.low)% and \(c.high)%"
        }
        print("Settings:          \(mode), keep awake: \(["closed": "also with the lid closed", "open": "only with the lid open", "off": "off"][c.awakeMode.rawValue]!)\(s.fullChargeRunning ? ", full charge running" : "")")
    }
    if let t = s.state {
        print("Sleep corrections: \(t.sleepCorrections)\(t.lastCorrection.map { ", last \($0.formatted(.iso8601))" } ?? "")")
        if let e = t.chargeError { print("Charge error:      \(e)") }
    }
}

func report(days: Int) {
    let entries = History().read(since: Date().addingTimeInterval(-Double(days) * 86400))
    guard let first = entries.first else { print("Nothing recorded yet."); return }
    let socs = entries.compactMap(\.soc), temps = entries.compactMap(\.celsius)
    print("Since:       \(first.date.formatted()) (\(entries.count) entries)")
    if let lo = socs.min(), let hi = socs.max() { print("Battery:     \(lo)–\(hi)%") }
    if let hi = temps.max() { print("Highest:     \(Int(hi.rounded())) °C") }
    let events = entries.filter { $0.event != nil }
    print("Warnings:    \(events.filter { $0.event!.isWarning }.count)\n")
    for e in events.suffix(40) { print("\(e.date.formatted(date: .numeric, time: .shortened))  \(e.event!.isWarning ? "!" : " ") \(e.event!.text)") }
}

// Commands and logs stay English, so scripts and bug reports work everywhere.
Strings.language = "en"
let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "daemon" where args.count == 1:
    requireRoot()
    Daemon().run()
case "status" where args.count == 1:
    status()
case "hold" where args.count == 2:
    guard let v = Int(args[1]) else { fail(usage) }
    change { $0.chargeMode = .hold; $0.hold = v; $0.fullCharge = nil }
case "cycle" where args.count == 3:
    guard let l = Int(args[1]), let h = Int(args[2]) else { fail(usage) }
    change { $0.chargeMode = .cycle; $0.low = l; $0.high = h; $0.fullCharge = nil }
case "charge-off" where args.count == 1:
    change { $0.chargeMode = .off; $0.fullCharge = nil }
case "full" where args.count == 1:
    change { $0.fullCharge = Date() }
case "heat" where args.count == 2:
    guard let v = args[1] == "off" ? 0 : Int(args[1]) else { fail(usage) }
    change { $0.heatLimit = v }
case "battery" where args.count == 3:
    guard let m = Int(args[1]), let p = Int(args[2]) else { fail(usage) }
    change { $0.batteryGraceMinutes = m; $0.batteryFloor = p }
case "display" where args.count == 2 && ["on", "off"].contains(args[1]):
    change { $0.keepDisplayOn = args[1] == "on" }
case "wifi" where args.count == 2 && ["on", "off"].contains(args[1]):
    change { $0.wifiRecovery = args[1] == "on" }
case "diagnose" where args.count == 1:
    print(diagnostics(), terminator: "")
case "check" where args.count == 1:
    for c in readiness(.read()) { print("\(["OK   ", "NOTE ", "FAIL "][c.level.rawValue])  \(c.title): \(c.detail)") }
case "report" where args.count <= 2:
    report(days: args.count == 2 ? max(1, Int(args[1]) ?? 3) : 3)
case "awake" where args.count == 2 && ["on", "open", "off"].contains(args[1]):
    change { $0.awakeMode = ["on": .closed, "open": .open, "off": .off][args[1]]! }
case "defaults" where args.count == 1:
    change { $0 = $0.restored }
case "release" where args.count == 1: // used by uninstall.sh
    requireRoot()
    guard Power.canLimitCharge else { exit(0) }
    do { _ = try ChargeLimit().apply(nil) } catch { fail("\(error)") }
default:
    fail(usage)
}
