// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Foundation

/// Turns the built-in display's backlight off while the lid is closed. The display stays
/// on for macOS, so the Mac does not lock and remote desktops keep showing a picture.
@MainActor
final class Backlight {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Put = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private let get: Get?, put: Put?
    // Kept on disk: after a crash the next start restores the brightness.
    private let key = "savedBrightness"

    init() {
        let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
        get = dlsym(lib, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: Get.self) }
        put = dlsym(lib, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: Put.self) }
    }

    private var builtIn: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    private var saved: Float? { UserDefaults.standard.object(forKey: key) as? Float }

    func update(lidClosed: Bool?, enabled: Bool) {
        guard let get, let put, let id = builtIn else { return }
        if enabled && lidClosed == true {
            var now: Float = 0
            guard get(id, &now) == 0, now > 0 else { return }
            if saved == nil { UserDefaults.standard.set(max(now, 0.1), forKey: key) }
            _ = put(id, 0)
        } else if let saved, put(id, saved) == 0 {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    func restore() { update(lidClosed: false, enabled: false) }
}
