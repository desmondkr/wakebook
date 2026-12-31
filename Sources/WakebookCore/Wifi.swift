// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Attempts after 3, 10 and 30 minutes offline, then once an hour.
public func wifiRestartDue(secondsOffline: Double, attempts: Int) -> Bool {
    let first = [180.0, 600, 1800]
    let next = attempts < first.count ? first[attempts] : 1800 + Double(attempts - first.count + 1) * 3600
    return secondsOffline >= next
}

/// Switches Wi-Fi off and on again. The marker file exists while Wakebook itself has switched
/// it off, so a crash or a failed attempt can be repaired without overruling the user.
struct WifiSwitch {
    let marker: String
    let isOn: () -> Bool
    let set: (Bool) -> Void
    var pause: (UInt32) -> Void = { sleep($0) }

    private var marked: Bool { FileManager.default.fileExists(atPath: marker) }

    private func turnOn() -> Bool {
        for _ in 0..<5 {
            set(true)
            if isOn() { try? FileManager.default.removeItem(atPath: marker); return true }
            pause(2)
        }
        return false
    }

    /// Does nothing if the user switched Wi-Fi off. Returns true if Wi-Fi was restarted.
    func restart() -> Bool {
        guard isOn() else { return repair() }
        guard FileManager.default.createFile(atPath: marker, contents: nil) else { return false }
        set(false)
        pause(3)
        return turnOn()
    }

    /// Switches Wi-Fi back on if Wakebook left it off. Returns true if it was needed and worked.
    func repair() -> Bool {
        marked && turnOn()
    }
}

public enum Wifi {
    private static let tool = "/usr/sbin/networksetup"

    /// Device name such as en0 in the output of `networksetup -listallhardwareports`.
    public static func device(in list: String) -> String? {
        let lines = list.components(separatedBy: "\n")
        guard let i = lines.firstIndex(of: "Hardware Port: Wi-Fi"), i + 1 < lines.count,
              lines[i + 1].hasPrefix("Device: ") else { return nil }
        return String(lines[i + 1].dropFirst("Device: ".count))
    }

    private static var wifi: WifiSwitch? {
        device(in: run(tool, ["-listallhardwareports"]).output).map { device in
            WifiSwitch(marker: Paths.dir + "/wifi-off",
                       isOn: { run(tool, ["-getairportpower", device]).output.hasSuffix(": On\n") },
                       set: { run(tool, ["-setairportpower", device, $0 ? "on" : "off"]) })
        }
    }

    public static func restart() -> Bool { wifi?.restart() ?? false }
    public static func repair() -> Bool { wifi?.repair() ?? false }
}
