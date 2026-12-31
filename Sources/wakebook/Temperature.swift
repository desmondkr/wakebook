// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Battery temperature. macOS 27 no longer lists it in the battery registry entry,
/// so it is read from the hardware sensors. Returns nil if the interface is missing.
enum Temperature {
    private typealias Object = Unmanaged<AnyObject>
    private static let lib = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    private static func symbol<T>(_ name: String, _ type: T.Type) -> T? {
        dlsym(lib, name).map { unsafeBitCast($0, to: type) }
    }
    private static let sensors: [AnyObject] = {
        guard let create = symbol("IOHIDEventSystemClientCreate", (@convention(c) (CFAllocator?) -> Object?).self),
              let match = symbol("IOHIDEventSystemClientSetMatching", (@convention(c) (AnyObject, CFDictionary) -> Int32).self),
              let list = symbol("IOHIDEventSystemClientCopyServices", (@convention(c) (AnyObject) -> Unmanaged<CFArray>?).self),
              let property = symbol("IOHIDServiceClientCopyProperty", (@convention(c) (AnyObject, CFString) -> Object?).self),
              let c = create(nil)?.takeRetainedValue() else { return [] }
        client = c
        _ = match(c, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        let all = list(c)?.takeRetainedValue() as? [AnyObject] ?? []
        return all.filter { (property($0, "Product" as CFString)?.takeRetainedValue() as? String) == "gas gauge battery" }
    }()
    private static var client: AnyObject?

    static var battery: Double? {
        guard let copy = symbol("IOHIDServiceClientCopyEvent", (@convention(c) (AnyObject, Int64, Int32, Int64) -> Object?).self),
              let value = symbol("IOHIDEventGetFloatValue", (@convention(c) (AnyObject, Int32) -> Double).self) else { return nil }
        let kind: Int64 = 15 // kIOHIDEventTypeTemperature
        return sensors.compactMap { copy($0, kind, 0, 0)?.takeRetainedValue() }
            .map { value($0, Int32(kind << 16)) }.filter { (-20...100).contains($0) }.max()
    }
}
