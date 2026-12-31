// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import IOKit

public enum Paths {
    public static let dir = "/Library/Application Support/Wakebook"
    public static let config = dir + "/config.json"
    public static let state = dir + "/state.json"
}

/// Runs a system command. A command that hangs is killed, so callers never block for good.
@discardableResult
public func run(_ path: String, _ args: [String], timeout: Double = 10) -> (status: Int32, output: String) {
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = pipe
    p.standardError = pipe
    do { try p.run() } catch { return (-1, "\(error)") }
    let pid = p.processIdentifier
    let killer = DispatchWorkItem { kill(pid, SIGKILL) }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    killer.cancel()
    return (p.terminationStatus, String(decoding: data, as: UTF8.self))
}

private func registryValue(_ service: String, _ key: String) -> Any? {
    let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(service))
    guard s != 0 else { return nil }
    defer { IOObjectRelease(s) }
    return IORegistryEntryCreateCFProperty(s, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
}

public struct Power {
    /// The charge limit uses a private interface that is only verified on macOS 27.
    public static let canLimitCharge = ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27
    // Adapter state comes from the battery registry: while macOS drains the battery
    // toward a limit, the power source may read "Battery" although the adapter is plugged in.
    public static var external: Bool? { registryValue("AppleSmartBattery", "ExternalConnected") as? Bool }
    public static var soc: Int? { registryValue("AppleSmartBattery", "CurrentCapacity") as? Int }
    public static var milliamps: Int? { (registryValue("AppleSmartBattery", "Amperage") as? NSNumber).map { Int($0.int64Value) } }
    public static var lidClosed: Bool? { registryValue("IOPMrootDomain", "AppleClamshellState") as? Bool }
    /// Limits macOS currently enforces.
    public static var limits: [Int] { registeredLimits(run("/usr/bin/pmset", ["-g", "battlimit"]).output) }
    public static var sleepDisabled: Bool? { registryValue("IOPMrootDomain", "SleepDisabled") as? Bool }
}

public struct State: Codable {
    public var phase = Phase.charging
    public var updated = Date()
    public var sleepCorrections = 0
    public var lastCorrection: Date?
    public var chargeError: String?
    // Optional, so files written by older versions stay readable.
    public var chargeUpdated: Date?
    public var temperature: Double?
    public var heat: Heat?
    public var reachedFull: Bool?
    public var fullDone: Date?

    public init() {}

    public static func load() -> State? {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return FileManager.default.contents(atPath: Paths.state).flatMap { try? d.decode(State.self, from: $0) }
    }
}

/// Everything the menu shows, read without special rights.
public struct Snapshot {
    public var soc: Int?
    public var milliamps: Int?
    public var external: Bool?
    public var lidClosed: Bool?
    public var sleepDisabled: Bool?
    public var limits: [Int] = []
    public var config: Config?
    public var state: State?
    public var canLimitCharge = Power.canLimitCharge
    public var now = Date()

    public init() {}

    public static func read() -> Snapshot {
        var s = Snapshot()
        s.soc = Power.soc
        s.milliamps = Power.milliamps
        s.external = Power.external
        s.lidClosed = Power.lidClosed
        s.sleepDisabled = Power.sleepDisabled
        s.limits = Power.limits
        s.config = FileManager.default.contents(atPath: Paths.config).flatMap(Config.decode)
        s.state = State.load()
        return s
    }

    public var alive: Bool { state.map { now.timeIntervalSince($0.updated) < 60 } ?? false }

    public var fullChargeRunning: Bool {
        guard let config else { return false }
        return fullChargeActive(config: config, done: state?.fullDone, reachedFull: state?.reachedFull ?? false,
                                external: external, now: now)
    }

    public var targetLimit: Int? {
        guard canLimitCharge, let config, let soc else { return nil }
        return chargeTarget(soc: soc, phase: state?.phase ?? .charging, config: config,
                            full: fullChargeRunning, heat: state?.heat ?? .normal).limit
    }

    /// macOS takes over a new limit with a delay while charging.
    public var limitPending: Bool {
        guard let targetLimit else { return !limits.isEmpty }
        return limits.isEmpty || limits.contains { $0 != targetLimit }
    }

    /// The most important fault, or nil.
    public var problem: Problem? {
        if !alive { return .serviceStopped }
        if config == nil { return .settingsUnreadable }
        if config?.awakeMode == .closed, external == true, sleepDisabled == false { return .mayFallAsleep }
        if let t = state?.chargeUpdated, now.timeIntervalSince(t) > 180 { return .chargeStuck }
        if state?.heat == .critical { return .veryWarm }
        if state?.chargeError != nil { return .chargeError }
        if config.map({ $0.awakeMode != .off }) == true, external == false { return .noAdapter }
        return nil
    }
}

public enum Problem: String, CaseIterable {
    case serviceStopped = "The Wakebook service is not running."
    case settingsUnreadable = "The settings cannot be read."
    case mayFallAsleep = "The Mac may fall asleep when the lid closes."
    case chargeStuck = "Battery control is not responding."
    case veryWarm = "The battery is very warm. Open the Mac and let it cool down."
    case chargeError = "Battery control reports an error."
    case noAdapter = "No power adapter: the Mac stays awake only for a limited time."

    public var text: String { tr(rawValue) }
}
