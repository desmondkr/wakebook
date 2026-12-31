// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum EventKind: String, Codable, CaseIterable {
    case started, sleepCorrected, slept, adapterOff, adapterOn, lidClosed, lidOpened
    case heatPause, heatEnd, offline, online, wifiRestarted, chargeError, fullStarted, fullEnded

    public var text: String {
        switch self {
        case .started: tr("Service started")
        case .sleepCorrected: tr("Another app tried to allow sleep; corrected")
        case .slept: tr("The Mac was asleep")
        case .adapterOff: tr("Power adapter disconnected")
        case .adapterOn: tr("Power adapter connected")
        case .lidClosed: tr("Lid closed")
        case .lidOpened: tr("Lid opened")
        case .heatPause: tr("Charging paused because of heat")
        case .heatEnd: tr("Battery cooled down")
        case .offline: tr("Network disconnected")
        case .online: tr("Network connected")
        case .wifiRestarted: tr("Wi-Fi restarted after an outage")
        case .chargeError: Problem.chargeError.text
        case .fullStarted: tr("Full charge started")
        case .fullEnded: tr("Full charge ended")
        }
    }

    /// Could have interrupted remote access.
    public var isWarning: Bool {
        [.sleepCorrected, .slept, .adapterOff, .heatPause, .offline, .chargeError].contains(self)
    }
}

public struct Entry: Codable, Equatable {
    public var date: Date
    public var soc: Int?
    public var celsius: Double?
    public var event: EventKind?
    public init(date: Date, soc: Int?, celsius: Double?, event: EventKind?) {
        self.date = date; self.soc = soc; self.celsius = celsius; self.event = event
    }
}

/// One JSON object per line. A line cut off by a power loss is skipped when reading.
public struct History {
    public let path: String
    // Two threads write; without this, trimming could drop a new entry.
    private static let lock = NSLock()
    public init(path: String = Paths.dir + "/history.jsonl") { self.path = path }

    public func append(_ entry: Entry) {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        guard var data = try? e.encode(entry) else { return }
        data.append(10)
        Self.lock.lock(); defer { Self.lock.unlock() }
        let fd = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard fd >= 0 else { return }
        defer { close(fd) }
        _ = data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    }

    public func read(since: Date = .distantPast) -> [Entry] {
        guard let data = FileManager.default.contents(atPath: path) else { return [] }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return data.split(separator: 10).compactMap { try? d.decode(Entry.self, from: $0) }.filter { $0.date >= since }
    }

    public func trim(before: Date) {
        Self.lock.lock(); defer { Self.lock.unlock() }
        let kept = read(since: before)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        var out = Data()
        for entry in kept { if let d = try? e.encode(entry) { out.append(d); out.append(10) } }
        try? out.write(to: URL(fileURLWithPath: path), options: .atomic)
        chmod(path, 0o644)
    }
}
