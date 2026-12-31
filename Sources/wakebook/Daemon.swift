// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import IOKit.pwr_mgt
import WakebookCore

func writeJSON<T: Encodable>(_ value: T, to path: String) throws {
    let e = JSONEncoder()
    e.dateEncodingStrategy = .iso8601
    e.outputFormatting = [.prettyPrinted, .sortedKeys]
    try e.encode(value).write(to: URL(fileURLWithPath: path), options: .atomic)
    chmod(path, 0o644)
}

final class Daemon {
    private let lock = NSLock()
    private var state = State.load() ?? State()
    private var config = Config()
    private var configOK = true
    private var chargeBeat = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
    private let history = History()
    private let watcher = Watcher(directories: ["/Library/Preferences", Paths.dir])
    private var restartingWifi = false
    private let chargeSignal = DispatchSemaphore(value: 0)

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body()
    }

    private func record(_ event: EventKind?) {
        history.append(Entry(date: Date(), soc: Power.soc, celsius: locked { state.temperature }, event: event))
        if let event { log(event.text) }
    }

    /// An unreadable file keeps the last valid settings.
    private func currentConfig() -> Config {
        locked {
            let loaded = FileManager.default.contents(atPath: Paths.config).flatMap(Config.decode)
            if let loaded { config = loaded }
            if (loaded != nil) != configOK {
                configOK = loaded != nil
                log(configOK ? "Settings readable again" : "Settings unreadable, keeping the last valid values")
            }
            return config
        }
    }

    /// Runs beside the main loop, which must not wait for the network tools.
    private func restartWifi() {
        locked { restartingWifi = true }
        Thread.detachNewThread { [self] in
            if Wifi.restart() { record(.wifiRestarted) } else { log("Wi-Fi was not restarted (off or not available)") }
            locked { restartingWifi = false }
        }
    }

    /// The Mac is online again, perhaps by cable or because the user switched Wi-Fi on.
    /// Finishes an attempt that left Wi-Fi off and forgets it otherwise.
    private func finishWifiRestart() {
        locked { restartingWifi = true }
        Thread.detachNewThread { [self] in
            if Wifi.repair() { log("Finished an earlier Wi-Fi restart") }
            locked { restartingWifi = false }
        }
    }

    // Changes arrive as events. The two second check stays as a safety net: closing the
    // lid takes about five seconds to reach sleep, so it is still in time.
    private func awakeLoop() {
        let display = IdleAssertion(kIOPMAssertionTypePreventUserIdleDisplaySleep)
        let system = IdleAssertion(kIOPMAssertionTypePreventUserIdleSystemSleep)
        var onBatterySince: UInt64?
        var wanted: Bool?
        var offlineSince: UInt64?, wifiAttempts = 0
        var last: (config: Config, external: Bool?, lid: Bool?, online: Bool, soc: Int?)?
        var clocks = (total: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), awake: clock_gettime_nsec_np(CLOCK_UPTIME_RAW))
        var lastSave = Date.distantPast, lastSample = Date(), lastTrim = Date.distantPast
        while true {
            autoreleasepool {
                let config = currentConfig()
                let external = Power.external, lid = Power.lidClosed, soc = Power.soc, online = Net.online
                let now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), awake = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)

                // Only the first clock runs during sleep.
                let slept = Double(now - clocks.total) / 1e9 - Double(awake - clocks.awake) / 1e9
                clocks = (now, awake)
                if slept > 5 { record(.slept) }

                if external == false { onBatterySince = onBatterySince ?? now } else { onBatterySince = nil }
                let seconds = onBatterySince.map { Double(now - $0) / 1e9 } ?? 0
                let stay = shouldStayAwake(external: external, soc: soc, secondsOnBattery: seconds, config: config,
                                           heat: locked { state.heat ?? .normal })
                // Set before the switch is released, so there is no gap between the two.
                system.set(stay && config.awakeMode == .open)
                let block = stay && config.awakeMode == .closed
                if let actual = Power.sleepDisabled, actual != block {
                    let foreign = wanted == block
                    if !setSleepDisabled(block) {
                        log("Could not set the sleep switch")
                    } else if foreign && block {
                        locked { state.sleepCorrections += 1; state.lastCorrection = Date() }
                        record(.sleepCorrected)
                    } else {
                        log(foreign ? "Sleep switch was changed by another program, sleep allowed again" : "Sleep with the lid closed \(block ? "blocked" : "allowed")")
                    }
                }
                wanted = block
                display.set(stay && config.keepDisplayOn && external != false)

                if let last {
                    if external != last.external, let external { record(external ? .adapterOn : .adapterOff) }
                    if lid != last.lid, let lid { record(lid ? .lidClosed : .lidOpened) }
                    if online != last.online { record(online ? .online : .offline) }
                    if online, !last.online, !locked({ restartingWifi }) { finishWifiRestart() }
                    if config != last.config || external != last.external { chargeSignal.signal() }
                    if soc != last.soc || Date().timeIntervalSince(lastSample) > 1800 {
                        record(nil)
                        lastSample = Date()
                    }
                }
                if online { offlineSince = nil; wifiAttempts = 0 } else { offlineSince = offlineSince ?? now }
                if let since = offlineSince, stay, external != false, config.wifiRecovery, !locked({ restartingWifi }),
                   wifiRestartDue(secondsOffline: Double(now - since) / 1e9, attempts: wifiAttempts) {
                    wifiAttempts += 1
                    restartWifi()
                }
                last = (config, external, lid, online, soc)

                if Date().timeIntervalSince(lastSave) > 15 {
                    let snapshot = locked { state.updated = Date(); return state }
                    try? writeJSON(snapshot, to: Paths.state)
                    lastSave = Date()
                }
                if Date().timeIntervalSince(lastTrim) > 86400 {
                    // launchd keeps the log open, so it is emptied in place.
                    var info = stat()
                    if fstat(STDOUT_FILENO, &info) == 0, info.st_size > 5_000_000 { ftruncate(STDOUT_FILENO, 0) }
                    history.trim(before: Date().addingTimeInterval(-30 * 86400))
                    lastTrim = Date()
                }
                // A hung system call cannot be cancelled. launchd restarts the process,
                // and the sleep block stays in place meanwhile.
                if Double(awake - min(awake, locked { chargeBeat })) / 1e9 > 600 {
                    log("Battery control hangs, restarting the service")
                    exit(1)
                }
            }
            watcher.wait(2)
        }
    }

    private func chargeLoop() {
        var client: ChargeLimit?
        var wasFull = false
        while true {
            autoreleasepool {
                let config = currentConfig()
                let celsius = Temperature.battery
                let (phase, before, done, reached) = locked { (state.phase, state.heat ?? .normal, state.fullDone, state.reachedFull ?? false) }
                let now = heat(celsius, previous: before, config: config)
                let soc = Power.soc, external = Power.external
                var reachedFull = config.fullCharge != nil && config.fullCharge != done && (reached || (soc ?? 0) >= 100)
                let full = fullChargeActive(config: config, done: done, reachedFull: reachedFull, external: external, now: Date())
                let finished = !full && config.fullCharge != nil && config.fullCharge != done
                if finished { reachedFull = false }
                locked {
                    state.temperature = celsius; state.heat = now; state.reachedFull = reachedFull
                    if finished { state.fullDone = config.fullCharge }
                }
                if before == .normal && now != .normal { record(.heatPause) }
                if before != .normal && now == .normal { record(.heatEnd) }
                if full && !wasFull { record(.fullStarted) }
                if finished { record(.fullEnded) }
                wasFull = full

                var problem: String?
                do {
                    if client == nil, Power.canLimitCharge { client = try ChargeLimit() }
                    if let client, let soc, !ChargeLimit.fullChargeOverride {
                        let target = chargeTarget(soc: soc, phase: phase, config: config, full: full, heat: now)
                        if try client.apply(target.limit) {
                            log("Charge limit set to \(target.limit.map { "\($0)%" } ?? "off") (battery \(soc)%)")
                        }
                        locked { state.phase = target.phase }
                    }
                } catch {
                    problem = "\(error)"
                }
                let isNew = locked { () -> Bool in
                    defer { state.chargeError = problem; state.chargeUpdated = Date(); chargeBeat = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) }
                    return problem != nil && problem != state.chargeError
                }
                if isNew, let problem { log("Charge control: \(problem)"); record(.chargeError) }
            }
            _ = chargeSignal.wait(timeout: .now() + 15)
        }
    }

    func run() -> Never {
        record(.started)
        _ = Wifi.repair()
        Thread.detachNewThread { self.chargeLoop() }
        awakeLoop()
        fatalError("unreachable")
    }
}
