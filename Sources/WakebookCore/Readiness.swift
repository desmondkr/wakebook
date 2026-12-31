// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Network

public enum Level: Int { case ok, hint, fail }

public struct Check: Equatable {
    public var level: Level
    public var title: String
    public var detail: String
}

/// Facts that decide whether the Mac stays reachable from elsewhere.
public struct RemoteFacts {
    public var alive = false
    public var sleepBlocked: Bool?
    public var external: Bool?
    public var online = true
    public var fileVault: Bool?
    public var ssh = false
    public var tools: [String] = []
    public var autoUpdates: Bool?
    public init() {}

    public static func read(_ s: Snapshot = .read()) -> RemoteFacts {
        var f = RemoteFacts()
        f.alive = s.alive
        f.sleepBlocked = s.sleepDisabled
        f.external = s.external
        f.online = Net.online
        let fv = run("/usr/bin/fdesetup", ["status"]).output
        f.fileVault = fv.contains("FileVault is On") ? true : fv.contains("FileVault is Off") ? false : nil
        f.ssh = Net.listening(22)
        if f.ssh { f.tools.append("SSH") }
        if Net.listening(5900) { f.tools.append("Screen Sharing") }
        let processes = run("/bin/ps", ["-axo", "comm="]).output
        for (name, needle) in [("Chrome Remote Desktop", "remoting_me2me_host"), ("Tailscale", "ailscale"),
                               ("TeamViewer", "TeamViewer"), ("AnyDesk", "AnyDesk"), ("RustDesk", "RustDesk")]
        where processes.contains(needle) { f.tools.append(name) }
        f.autoUpdates = CFPreferencesCopyValue("AutomaticallyInstallMacOSUpdates" as CFString,
            "/Library/Preferences/com.apple.SoftwareUpdate" as CFString, kCFPreferencesAnyUser, kCFPreferencesCurrentHost) as? Bool
            ?? (NSDictionary(contentsOfFile: "/Library/Preferences/com.apple.SoftwareUpdate.plist")?["AutomaticallyInstallMacOSUpdates"] as? Bool)
        return f
    }
}

public func readiness(_ f: RemoteFacts) -> [Check] {
    var c: [Check] = []
    func add(_ level: Level, _ title: String, _ detail: String) { c.append(Check(level: level, title: title, detail: detail)) }

    if !f.alive {
        add(.fail, tr("Service"), Problem.serviceStopped.text)
    } else if f.sleepBlocked == false {
        add(.fail, tr("Sleep"), tr("Sleep is allowed. The Mac cannot be reached with the lid closed."))
    } else {
        add(.ok, tr("Sleep"), tr("Stays awake with the lid closed"))
    }
    if f.external == false {
        add(.fail, tr("Power adapter"), Problem.noAdapter.text)
    } else {
        add(.ok, tr("Power adapter"), EventKind.adapterOn.text)
    }
    add(f.online ? .ok : .fail, tr("Network"), (f.online ? EventKind.online : .offline).text)
    if f.tools.isEmpty {
        add(.hint, tr("Remote access"), tr("No known remote access app found."))
    } else {
        add(.ok, tr("Remote access"), f.tools.map { tr($0) }.joined(separator: ", "))
    }
    switch (f.fileVault, f.ssh) {
    case (true?, false):
        add(.hint, tr("Restart"), tr("After a restart, someone must enter the password on the Mac. With Remote Login turned on, this also works over SSH."))
    case (true?, true):
        add(.hint, tr("Restart"), tr("After a restart, unlock the Mac over SSH with your password. Test this at home first."))
    case (false?, _):
        add(.hint, tr("Restart"), tr("Apps only start after someone logs in on the Mac."))
    case (nil, _):
        add(.hint, tr("Restart"), "FileVault: " + tr("unknown"))
    }
    if f.autoUpdates == true {
        add(.hint, tr("Updates"), tr("macOS may restart by itself to update. Turn this off before longer trips."))
    } else if f.autoUpdates == false {
        add(.ok, tr("Updates"), tr("No automatic restarts for macOS updates."))
    }
    return c
}

public enum Net {
    private static let monitor: NWPathMonitor = {
        let m = NWPathMonitor()
        let first = DispatchSemaphore(value: 0)
        m.pathUpdateHandler = { _ in first.signal() }
        m.start(queue: DispatchQueue(label: "net"))
        _ = first.wait(timeout: .now() + 2)
        return m
    }()

    /// Local network state only; nothing is sent to other hosts.
    public static var online: Bool { monitor.currentPath.status == .satisfied }

    public static func listening(_ port: UInt16) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var a = sockaddr_in()
        a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        a.sin_family = sa_family_t(AF_INET)
        a.sin_port = port.bigEndian
        a.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        } == 0
    }
}
