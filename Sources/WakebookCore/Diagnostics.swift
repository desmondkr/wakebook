// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public let version = "0.2.1"

private func sysctl(_ name: String) -> String {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "unknown" }
    var buffer = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "unknown" }
    return String(cString: buffer)
}

/// Text for bug reports, always in English. It must not contain names, addresses, serial numbers or paths.
public func diagnostics(_ s: Snapshot = .read(), facts: RemoteFacts? = nil, entries: [Entry]? = nil) -> String {
    let f = facts ?? .read(s)
    let events = (entries ?? History().read(since: Date().addingTimeInterval(-3 * 86400))).filter { $0.event != nil }
    func show<T>(_ v: T?) -> String { v.map { "\($0)" } ?? "unknown" }
    let os = ProcessInfo.processInfo.operatingSystemVersion
    var out = [
        "Wakebook \(version)",
        "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) (\(sysctl("kern.osversion"))), \(sysctl("hw.model")), \(sysctl("machdep.cpu.brand_string"))",
        "",
        "Service running: \(s.alive)",
        "Sleep blocked: \(show(s.sleepDisabled)), lid closed: \(show(s.lidClosed)), power adapter: \(show(s.external))",
        "Battery: \(show(s.soc))%, \(show(s.milliamps)) mA, \(show(s.state?.temperature.map { Int($0.rounded()) })) °C, heat: \(show(s.state?.heat?.rawValue))",
        "Charge limit: supported \(s.canLimitCharge), wanted \(s.targetLimit.map(String.init) ?? "none"), active \(s.limits)",
        "Problem: \(s.problem?.rawValue ?? "none")",
        "Charge error: \(s.state?.chargeError ?? "none")",
        "Sleep corrections: \(s.state?.sleepCorrections ?? 0)",
        "Online: \(f.online), FileVault: \(show(f.fileVault)), SSH: \(f.ssh), automatic updates: \(show(f.autoUpdates))",
        "Remote access: \(f.tools.isEmpty ? "none found" : f.tools.joined(separator: ", "))",
    ]
    if let c = s.config {
        out.append("Settings: awake \(c.awakeMode.rawValue), display on \(c.keepDisplayOn), mode \(c.chargeMode.rawValue), hold \(c.hold), range \(c.low)-\(c.high), "
            + "heat \(c.heatLimit), on battery \(c.batteryGraceMinutes) min / \(c.batteryFloor)%, Wi-Fi recovery \(c.wifiRecovery)")
    }
    out += ["", "Last events:"]
    out += events.isEmpty ? ["none"] : events.suffix(30).map { "\($0.date.formatted(.iso8601)) \($0.event!.rawValue) \(show($0.soc))%" }
    return out.joined(separator: "\n") + "\n"
}
