// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import WakebookCore
import IOKit
import IOKit.pwr_mgt
import notify

func log(_ message: String) {
    let f = ISO8601DateFormatter()
    f.timeZone = .current
    print("\(f.string(from: Date())) \(message)")
    fflush(stdout)
}

func setSleepDisabled(_ on: Bool) -> Bool {
    run("/usr/bin/pmset", ["-a", "disablesleep", on ? "1" : "0"]).status == 0
}

/// Asks macOS not to let the display or the system sleep when idle. Neither affects closing the lid.
final class IdleAssertion {
    private let type: String
    init(_ type: String) { self.type = type }
    private var id = IOPMAssertionID(0)

    func set(_ on: Bool) {
        if on {
            if id != 0, let p = IOPMAssertionCopyProperties(id) { p.release(); return }
            var new = IOPMAssertionID(0)
            let r = IOPMAssertionCreateWithName(
                type as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn), "Wakebook" as CFString, &new)
            id = r == kIOReturnSuccess ? new : 0
        } else if id != 0 {
            IOPMAssertionRelease(id)
            id = 0
        }
    }
}

struct ChargeError: Error, CustomStringConvertible { let description: String }

/// macOS 27 charge limit. The slider API refuses values below 80, so the target is
/// written to root's PowerUIAgent preferences and the agent is told to reload them.
final class ChargeLimit {
    private static let domain = "com.apple.smartcharging.topoffprotection" as CFString
    private typealias Err = AutoreleasingUnsafeMutablePointer<NSError?>?
    private typealias ByteCall = @convention(c) (AnyObject, Selector, Err) -> UInt8
    private typealias WordCall = @convention(c) (AnyObject, Selector, Err) -> UInt64
    private typealias BoolCall = @convention(c) (AnyObject, Selector, Err) -> Bool
    private let client: NSObject

    init() throws {
        guard Power.canLimitCharge else {
            throw ChargeError(description: "Charge control is only verified on macOS 27")
        }
        guard Bundle(path: "/System/Library/PrivateFrameworks/PowerUI.framework")?.load() == true,
              let cls = NSClassFromString("PowerUISmartChargeClient") as? NSObject.Type,
              let raw = (cls as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() as? NSObject,
              let c = raw.perform(NSSelectorFromString("initWithClientName:"), with: "wakebook")?
                .takeUnretainedValue() as? NSObject,
              ["getMCLLimitWithError:", "isMCLCurrentlyEnabled:", "enableMCL:", "disableMCL:"]
                .allSatisfy({ c.responds(to: NSSelectorFromString($0)) })
        else { throw ChargeError(description: "The macOS charge limit is not available") }
        client = c
    }

    private func call<F, R>(_ name: String, _ type: F.Type, _ body: (F, Selector, Err) -> R) throws -> R {
        let sel = NSSelectorFromString(name)
        guard let imp = client.method(for: sel) else { throw ChargeError(description: "\(name) is missing") }
        var error: NSError?
        let result = body(unsafeBitCast(imp, to: type), sel, &error)
        if let error { throw ChargeError(description: "\(name) \(error.localizedDescription)") }
        return result
    }

    private func agentLimit() throws -> Int? {
        let on = try call("isMCLCurrentlyEnabled:", WordCall.self) { $0(client, $1, $2) }
        guard on != 0 else { return nil }
        return Int(try call("getMCLLimitWithError:", ByteCall.self) { $0(client, $1, $2) })
    }

    private func savedLimit() -> Int? {
        CFPreferencesSynchronize(Self.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        func value(_ key: String) -> Int? {
            CFPreferencesCopyValue(key as CFString, Self.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Int
        }
        return value("MCLFeatureState") == 1 ? value("mclLimitValue") : nil
    }

    /// macOS occasionally charges to 100 % for calibration; leave that alone.
    static var fullChargeOverride: Bool {
        var token: Int32 = 0, state: UInt64 = 0
        guard notify_register_check("com.apple.system.powersources.chargingtofulloverride", &token) == 0 else { return false }
        defer { notify_cancel(token) }
        return notify_get_state(token, &state) == 0 && state != 0
    }

    /// Returns true if something had to be changed.
    func apply(_ limit: Int?) throws -> Bool {
        guard let limit else {
            guard try agentLimit() != nil else { return false }
            guard try call("disableMCL:", BoolCall.self, { $0(client, $1, $2) }) else {
                throw ChargeError(description: "Could not remove the limit")
            }
            return true
        }
        let agent = try agentLimit()
        if agent == limit && savedLimit() == limit { return false }
        if agent == nil, try !call("enableMCL:", BoolCall.self, { $0(client, $1, $2) }) {
            throw ChargeError(description: "Could not turn on the limit")
        }
        for (key, value) in [("MCLFeatureState", 1), ("mclLimitValue", limit)] {
            CFPreferencesSetValue(key as CFString, value as CFNumber, Self.domain,
                                  kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        }
        guard CFPreferencesSynchronize(Self.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost),
              notify_post("com.apple.smartcharging.defaultschanged") == 0
        else { throw ChargeError(description: "Could not save the limit") }
        return true
    }
}
