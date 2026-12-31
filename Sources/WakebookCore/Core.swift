// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum ChargeMode: String, Codable { case off, hold, cycle }
/// `open` keeps the Mac awake but lets it sleep normally when the lid closes.
public enum AwakeMode: String, Codable, CaseIterable { case off, open, closed }
public enum Phase: String, Codable { case charging, draining }

public struct Config: Codable, Equatable {
    public var awakeMode = AwakeMode.closed
    /// Off by default, because a display that never sleeps also never locks the Mac.
    public var keepDisplayOn = false
    public var batteryFloor = 20
    public var batteryGraceMinutes = 30
    public var chargeMode = ChargeMode.hold
    public var hold = 50
    public var low = 40
    public var high = 60
    /// Battery temperature in °C at which charging pauses; 0 switches the protection off.
    /// A closed M1 Air reaches 42 °C under load, so a lower value would pause too often.
    public var heatLimit = 43
    /// Switches Wi-Fi off and on again when the Mac has been offline for a while.
    public var wifiRecovery = true
    /// Set when a single full charge is requested. The date identifies the request.
    public var fullCharge: Date?

    public init() {}

    /// Before 0.2.0 there was only on or off.
    private enum OldKeys: String, CodingKey { case awake }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Config()
        let old = try decoder.container(keyedBy: OldKeys.self).decodeIfPresent(Bool.self, forKey: .awake)
        awakeMode = try c.decodeIfPresent(AwakeMode.self, forKey: .awakeMode) ?? old.map { $0 ? .closed : .off } ?? d.awakeMode
        keepDisplayOn = try c.decodeIfPresent(Bool.self, forKey: .keepDisplayOn) ?? d.keepDisplayOn
        batteryFloor = try c.decodeIfPresent(Int.self, forKey: .batteryFloor) ?? d.batteryFloor
        batteryGraceMinutes = try c.decodeIfPresent(Int.self, forKey: .batteryGraceMinutes) ?? d.batteryGraceMinutes
        chargeMode = try c.decodeIfPresent(ChargeMode.self, forKey: .chargeMode) ?? d.chargeMode
        hold = try c.decodeIfPresent(Int.self, forKey: .hold) ?? d.hold
        low = try c.decodeIfPresent(Int.self, forKey: .low) ?? d.low
        high = try c.decodeIfPresent(Int.self, forKey: .high) ?? d.high
        heatLimit = try c.decodeIfPresent(Int.self, forKey: .heatLimit) ?? d.heatLimit
        wifiRecovery = try c.decodeIfPresent(Bool.self, forKey: .wifiRecovery) ?? d.wifiRecovery
        fullCharge = try c.decodeIfPresent(Date.self, forKey: .fullCharge)
    }

    /// Everything back to the defaults, except whether the Mac stays awake: that could cut off remote access.
    public var restored: Config {
        var c = Config()
        c.awakeMode = awakeMode
        return c
    }

    /// Reason the values are unusable, or nil.
    public var problem: String? {
        if !(20...95).contains(hold) { return "The hold level must be between 20 and 95" }
        if low < 20 || high > 95 || high - low < 5 {
            return "The range must lie between 20 and 95 and span at least 5 points"
        }
        if !(5...95).contains(batteryFloor) || !(0...1440).contains(batteryGraceMinutes) {
            return "Invalid battery protection values"
        }
        if heatLimit != 0 && !(35...50).contains(heatLimit) { return "The heat limit must be 0 or between 35 and 50 °C" }
        return nil
    }

    public static func decode(_ data: Data) -> Config? {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let c = try? d.decode(Config.self, from: data), c.problem == nil else { return nil }
        return c
    }
}

/// An unreadable power source counts as wall power, so a read error never cuts remote access.
/// Heat only allows sleep on battery (a closed Mac in a bag); at home on power, access wins.
public func shouldStayAwake(external: Bool?, soc: Int?, secondsOnBattery: Double, config: Config, heat: Heat = .normal) -> Bool {
    guard config.awakeMode != .off else { return false }
    if external ?? true { return true }
    if heat == .critical { return false }
    return secondsOnBattery < Double(config.batteryGraceMinutes) * 60 && (soc ?? 100) >= config.batteryFloor
}

public enum Heat: String, Codable { case normal, hot, critical }

/// Charging pauses at the limit and resumes 3 °C below it, so it does not flap.
public func heat(_ celsius: Double?, previous: Heat, config: Config) -> Heat {
    guard config.heatLimit > 0, let celsius else { return .normal }
    let limit = Double(config.heatLimit)
    let margin = 3.0
    if celsius >= limit + 5 || (previous == .critical && celsius > limit + 5 - margin) { return .critical }
    if celsius >= limit || (previous != .normal && celsius > limit - margin) { return .hot }
    return .normal
}

/// A single full charge stays in effect until the Mac is unplugged, at most 24 hours.
/// Ending it right at 100 % would drain the battery again before the user leaves.
public func fullChargeActive(config: Config, done: Date?, reachedFull: Bool, external: Bool?, now: Date) -> Bool {
    guard let start = config.fullCharge, start != done else { return false }
    if now.timeIntervalSince(start) > 24 * 3600 { return false }
    return !(reachedFull && external == false)
}

public struct ChargeTarget: Equatable {
    public var limit: Int?
    public var phase: Phase
    public init(limit: Int?, phase: Phase) { self.limit = limit; self.phase = phase }
}

public func chargeTarget(soc: Int, phase: Phase, config: Config, full: Bool = false, heat: Heat = .normal) -> ChargeTarget {
    var target: ChargeTarget
    switch config.chargeMode {
    case _ where full: target = ChargeTarget(limit: nil, phase: phase)
    case .off: target = ChargeTarget(limit: nil, phase: phase)
    case .hold: target = ChargeTarget(limit: config.hold, phase: phase)
    case .cycle:
        var next = phase
        if soc >= config.high - 1 { next = .draining }
        if soc <= config.low + 1 { next = .charging }
        target = ChargeTarget(limit: next == .draining ? config.low : config.high, phase: next)
    }
    // A limit at the present level stops charging without draining.
    if heat != .normal, soc >= 20, soc < target.limit ?? 100 { target.limit = soc }
    return target
}

/// Active manual limits in the output of `pmset -g battlimit`.
public func registeredLimits(_ text: String) -> [Int] {
    text.components(separatedBy: "}").compactMap { row in
        guard row.contains("chargeSocLimitReason = manualChargeLimit;"), row.contains("Terminated = 0;"),
              let r = row.range(of: "chargeSocLimitSoc = ") else { return nil }
        return Int(row[r.upperBound...].prefix { $0.isNumber })
    }
}
