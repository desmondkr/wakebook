// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

/// Reports power, lid and settings changes as they happen. It only wakes the caller,
/// which then reads the real state, so a missed or extra event does no harm.
public final class Watcher {
    private let signal = DispatchSemaphore(value: 0)
    private var sources: [DispatchSourceFileSystemObject] = []
    private let onChange: (() -> Void)?

    public init(directories: [String] = [], onChange: (() -> Void)? = nil) {
        self.onChange = onChange
        for dir in directories {
            let fd = open(dir, O_EVTONLY)
            guard fd >= 0 else { continue }
            let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .global())
            s.setEventHandler { [weak self] in self?.fire() }
            s.setCancelHandler { close(fd) }
            s.resume()
            sources.append(s)
        }
        Thread.detachNewThread { [self] in
            let me = Unmanaged.passUnretained(self).toOpaque()
            let port = IONotificationPortCreate(kIOMainPortDefault)
            let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
            var note: io_object_t = 0
            IOServiceAddInterestNotification(port, root, kIOGeneralInterest, { ctx, _, _, _ in
                Unmanaged<Watcher>.fromOpaque(ctx!).takeUnretainedValue().fire()
            }, me, &note)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .defaultMode)
            if let ps = IOPSNotificationCreateRunLoopSource({ ctx in
                Unmanaged<Watcher>.fromOpaque(ctx!).takeUnretainedValue().fire()
            }, me)?.takeRetainedValue() {
                CFRunLoopAddSource(CFRunLoopGetCurrent(), ps, .defaultMode)
            }
            CFRunLoopRun()
        }
    }

    public func fire() { signal.signal(); onChange?() }

    /// Returns on the next change or after the timeout. Bursts count as one change.
    public func wait(_ seconds: Double) {
        if signal.wait(timeout: .now() + seconds) == .success { usleep(20_000) }
        while signal.wait(timeout: .now()) == .success {}
    }
}
