// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Charts
import WakebookCore
import ServiceManagement
import SwiftUI
import UserNotifications

@MainActor
final class Model: ObservableObject {
    @Published var snapshot = Snapshot.read()
    @Published var error: String?
    @Published var autostart = SMAppService.mainApp.status == .enabled
    // Not @State: that macro needs full Xcode, the command line tools lack it.
    @Published var page = Page.overview
    @Published var checks: [Check] = []
    @Published var entries: [Entry] = []
    @Published var darkDisplay = UserDefaults.standard.object(forKey: "darkDisplay") as? Bool ?? true {
        didSet { UserDefaults.standard.set(darkDisplay, forKey: "darkDisplay"); updateBacklight() }
    }
    private let live: Bool
    private var timer: Timer?
    private var watcher: Watcher?
    private var backlight: Backlight?
    private var announced: Problem?

    /// Previews only read; the running app also reacts to changes.
    init(live: Bool = true) {
        self.live = live
        guard live else { return }
        backlight = Backlight()
        updateBacklight()
        watcher = Watcher { [weak self] in Task { @MainActor in self?.updateBacklight() } }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.backlight?.restore() }
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        guard live else { return }
        Task {
            snapshot = await Task.detached { Snapshot.read() }.value
            updateBacklight()
            announce()
        }
    }

    private func updateBacklight() { backlight?.update(lidClosed: Power.lidClosed, enabled: darkDisplay) }

    private func announce() {
        let problem = snapshot.problem
        defer { announced = problem }
        guard let problem, problem != announced else { return }
        let note = UNMutableNotificationContent()
        note.title = "Wakebook"
        note.body = problem.text
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "problem", content: note, trigger: nil))
    }

    func loadChecks() { if live { Task { checks = await Task.detached { readiness(.read()) }.value } } }

    func loadHistory() {
        guard live else { return }
        Task {
            entries = await Task.detached { History().read(since: Date().addingTimeInterval(-3 * 86400)) }.value
        }
    }

    @Published var copied = false

    func copyDiagnostics() {
        Task {
            let text = await Task.detached { diagnostics() }.value
            NSPasteboard.general.clearContents()
            copied = NSPasteboard.general.setString(text, forType: .string)
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    /// Slider positions that are not saved yet.
    @Published private(set) var drafts: [String: Int] = [:]
    private var unsent: (key: String, command: (Config) -> [String])?
    private var delay: Task<Void, Never>?
    private var queue: Task<Void, Never>?

    /// Waits until the slider rests, so dragging it causes one change instead of many.
    func adjust(_ key: String, to value: Int, _ command: @escaping (Int, Config) -> [String]) {
        if unsent?.key != key { flush() }
        drafts[key] = value
        unsent = (key, { command(value, $0) })
        delay?.cancel()
        delay = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { flush() }
        }
    }

    private func flush() {
        guard let (key, command) = unsent else { return }
        delay?.cancel()
        unsent = nil
        enqueue(command) { [self] in if unsent?.key != key { drafts[key] = nil } }
    }

    func send(_ args: [String]) { send { _ in args } }

    func send(_ command: @escaping (Config) -> [String]) {
        flush()
        enqueue(command)
    }

    /// Changes run one after another through the installed command; sudo allows exactly these without a password.
    private func enqueue(_ command: @escaping (Config) -> [String], done: @escaping () -> Void = {}) {
        let previous = queue
        queue = Task {
            await previous?.value
            let args = command(snapshot.config ?? Config())
            let r = await Task.detached {
                run("/usr/bin/sudo", ["-n", "/Library/PrivilegedHelperTools/wakebook"] + args)
            }.value
            error = r.status == 0 ? nil : tr("The change was not applied.")
            snapshot = await Task.detached { Snapshot.read() }.value
            done()
        }
    }

    private func confirm(_ title: String, _ text: String, keep: String, proceed: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.addButton(withTitle: keep)
        alert.addButton(withTitle: proceed)
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    func setAwake(_ mode: AwakeMode) {
        if mode != .closed, snapshot.lidClosed == true,
           !confirm(tr("Allow the Mac to sleep?"),
                    tr("The lid is closed. The Mac will fall asleep right away and can no longer be reached remotely."),
                    keep: tr("Keep awake"), proceed: tr("Allow sleep")) {
            objectWillChange.send()
            return
        }
        send(["awake", ["closed": "on", "open": "open", "off": "off"][mode.rawValue]!])
    }

    func restoreDefaults() {
        if confirm(tr("Restore the default settings?"),
                   tr("Your choices for keep awake, dimming the display and opening at login stay as they are."),
                   keep: tr("Cancel"), proceed: tr("Restore defaults")) { send(["defaults"]) }
    }

    func setAutostart(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            self.error = tr("The change was not applied.")
        }
        autostart = SMAppService.mainApp.status == .enabled
    }
}

enum Page: String, CaseIterable { case overview = "Overview", remote = "Remote access", history = "History", settings = "Advanced settings" }

struct Panel: View {
    @ObservedObject var model: Model
    private var s: Snapshot { model.snapshot }

    private var activity: String {
        guard let mA = s.milliamps else { return tr("unknown") }
        if mA > 0 { return tr("charging") }
        if mA < 0 { return s.external == true ? tr("draining to the set level") : tr("on battery power") }
        return s.external == true ? tr("idle, running on the power adapter") : tr("on battery power")
    }

    private var limitText: String {
        if s.state?.heat ?? .normal != .normal, s.targetLimit == s.soc { return tr("paused, battery is warm") }
        if s.config?.chargeMode == .off || s.fullChargeRunning { return s.limitPending ? tr("applying…") : tr("none") }
        guard let t = s.targetLimit else { return tr("unknown") }
        return s.limitPending ? percent(t) + " · " + tr("applying…") : percent(t)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.page != .settings {
                Picker("Wakebook", selection: $model.page) {
                    ForEach([Page.overview, .remote, .history], id: \.self) { Text(tr($0.rawValue)) }
                }
                .pickerStyle(.segmented).labelsHidden().fullWidth()
            }
            switch model.page {
            case .overview: overview
            case .remote: remote
            case .history: history
            case .settings:
                // The window cannot be taller than the screen, so small screens scroll.
                if let height = NSScreen.main?.visibleFrame.height, height < 760 {
                    ScrollView { VStack(alignment: .leading, spacing: 14) { settings } }.frame(height: height - 120)
                } else {
                    settings
                }
            }
            Divider()
            HStack {
                let inSettings = model.page == .settings
                Button { model.page = inSettings ? .overview : .settings } label: {
                    Label(inSettings ? tr("Overview") : tr("Advanced settings"), systemImage: inSettings ? "chevron.backward" : "gearshape")
                }
                Spacer()
                Button(tr("Quit")) { NSApp.terminate(nil) }
                    .buttonStyle(.borderless).foregroundStyle(.secondary)
                    .help(tr("Only closes this icon. Wakebook keeps running."))
            }
        }
        .padding(16)
        .frame(width: 350)
        .environment(\.layoutDirection, Strings.isRightToLeft ? .rightToLeft : .leftToRight)
        .environment(\.locale, Strings.locale)
        .onAppear { model.refresh(); model.loadChecks(); model.loadHistory() }
    }

    @ViewBuilder private var overview: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(s.soc.map(percent) ?? "–").font(.system(size: 34, weight: .semibold)).monospacedDigit()
            Text(activity).foregroundStyle(.secondary)
        }
        // Only the symbol is colored: green and orange text is hard to read on a light background.
        if let p = model.error ?? s.problem?.text {
            status(p, "exclamationmark.triangle.fill", .orange)
            if s.problem == .serviceStopped {
                Text(tr("To install or repair it, open Terminal in the Wakebook folder and run: %@", "\nsudo ./scripts/install.sh"))
                    .foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            switch s.config?.awakeMode ?? .off {
            case .closed: status(tr("Stays awake with the lid closed"), "checkmark.circle.fill", .green)
            case .open: status(tr("Stays awake while the lid is open"), "checkmark.circle.fill", .green)
            case .off: status(tr("Keep awake is off"), "moon.fill", .secondary)
            }
        }
        if s.alive {
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                if s.canLimitCharge { row(tr("Charge limit"), limitText) }
                row(tr("Power adapter"), s.external.map { $0 ? tr("connected") : tr("disconnected") } ?? tr("unknown"))
                row(tr("Lid"), s.lidClosed.map { $0 ? tr("closed") : tr("open") } ?? tr("unknown"))
                if let t = s.state?.temperature { row(tr("Battery"), temperature(t)) }
            }
        }
        Divider()
        if let c = s.config {
            VStack(alignment: .leading, spacing: 10) {
                if !s.canLimitCharge {
                    Text(tr("Charge control is not available on this macOS version."))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else if c.chargeMode == .off || s.fullChargeRunning {
                    let cycle = c.chargeMode == .cycle
                    Button { model.send(cycle ? ["cycle", "\(c.low)", "\(c.high)"] : ["hold", "\(c.hold)"]) } label: {
                        Text(cycle ? tr("Battery between %@ and %@", percent(c.low), percent(c.high)) : tr("Back to %@", percent(c.hold))).frame(maxWidth: .infinity)
                    }
                } else if c.chargeMode == .cycle {
                    Text(tr("Battery between %@ and %@", percent(c.low), percent(c.high)))
                    fullButton
                } else {
                    fullButton
                }
                Text(tr("Keep awake")).fontWeight(.medium)
                Picker(tr("Keep awake"), selection: Binding(get: { c.awakeMode }, set: { model.setAwake($0) })) {
                    Text(tr("Also with the lid closed")).tag(AwakeMode.closed)
                    Text(tr("Only with the lid open")).tag(AwakeMode.open)
                    Text(tr("Off")).tag(AwakeMode.off)
                }
                .pickerStyle(.radioGroup).labelsHidden()
            }
            .controlSize(.large)
        }
        if !model.autostart { autostart }
    }

    private var autostart: some View {
        Toggle(tr("Open at login"), isOn: Binding(get: { model.autostart }, set: { model.setAutostart($0) }))
            .toggleStyle(.checkbox)
    }

    private func status(_ text: String, _ symbol: String, _ color: Color) -> some View {
        Label { Text(text).fontWeight(.medium).fixedSize(horizontal: false, vertical: true) } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
    }

    private var fullButton: some View {
        Button { model.send(["full"]) } label: {
            Text(tr("Charge fully once")).frame(maxWidth: .infinity)
        }
        .help(tr("Charges to full, then returns to the set level after unplugging."))
    }

    /// `title` contains the value, for example "Hold battery at 50%".
    private func slider(_ key: String, _ title: (Int) -> String, _ saved: Int, _ range: ClosedRange<Int>, step: Int = 5,
                        _ command: @escaping (Int, Config) -> [String]) -> some View {
        let value = model.drafts[key] ?? saved
        return VStack(alignment: .leading, spacing: 2) {
            Text(title(value)).monospacedDigit().accessibilityHidden(true)
            Slider(value: Binding(get: { Double(value) }, set: {
                let new = Int($0.rounded())
                if new != value { model.adjust(key, to: new, command) }
            }), in: Double(range.lowerBound)...Double(range.upperBound), step: Double(step)) { Text(title(value)) }
                .labelsHidden()
                .accessibilityValue(title(value))
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).fontWeight(.medium).accessibilityAddTraits(.isHeader)
            GroupBox {
                VStack(alignment: .leading, spacing: 10, content: content)
                    .padding(6).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func toggle(_ title: String, _ value: Bool, _ command: @escaping (Bool) -> [String]) -> some View {
        Toggle(title, isOn: Binding(get: { value }, set: { model.send(command($0)) }))
    }

    @ViewBuilder private var settings: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("Advanced settings")).font(.headline).accessibilityAddTraits(.isHeader)
            Text(tr("The defaults suit most people. Only change something here if you need to."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        if let e = model.error { status(e, "exclamationmark.triangle.fill", .orange) }
        if let c = s.config {
            if s.canLimitCharge {
                section(tr("Battery")) {
                    Picker(tr("Charge limit"), selection: Binding(get: { c.chargeMode }, set: { mode in
                        model.send { now in
                            switch mode {
                            case .hold: ["hold", "\(now.hold)"]
                            case .cycle: ["cycle", "\(now.low)", "\(now.high)"]
                            case .off: ["charge-off"]
                            }
                        }
                    })) {
                        Text(tr("Hold one level")).tag(ChargeMode.hold)
                        Text(tr("Move between two levels")).tag(ChargeMode.cycle)
                        Text(tr("No limit")).tag(ChargeMode.off)
                    }
                    .pickerStyle(.menu).labelsHidden()
                    if c.chargeMode == .hold {
                        slider("hold", { tr("Hold battery at %@", percent($0)) }, c.hold, 20...95) { v, _ in ["hold", "\(v)"] }
                    } else if c.chargeMode == .cycle {
                        // The two levels push each other, so they always stay 5% apart.
                        slider("low", { tr("Lower level: %@", percent($0)) }, c.low, 20...90) { v, now in ["cycle", "\(v)", "\(max(v + 5, now.high))"] }
                        slider("high", { tr("Upper level: %@", percent($0)) }, c.high, 25...95) { v, now in ["cycle", "\(min(v - 5, now.low))", "\(v)"] }
                    }
                    let heat = c.heatLimit == 0 ? Config().heatLimit : c.heatLimit
                    toggle(tr("Pause charging above %@", temperature(Double(heat))), c.heatLimit > 0) { ["heat", $0 ? "\(heat)" : "off"] }
                }
            }
            section(tr("Without power adapter")) {
                slider("grace", { tr("Stay awake for up to %@", minutes($0)) }, c.batteryGraceMinutes, 0...240, step: 15) { v, now in ["battery", "\(v)", "\(now.batteryFloor)"] }
                slider("floor", { tr("Sleep below %@", percent($0)) }, c.batteryFloor, 5...95) { v, now in ["battery", "\(now.batteryGraceMinutes)", "\(v)"] }
            }
            section(tr("General")) {
                toggle(tr("Restart Wi-Fi after an outage"), c.wifiRecovery) { ["wifi", $0 ? "on" : "off"] }
                toggle(tr("Keep the display on"), c.keepDisplayOn) { ["display", $0 ? "on" : "off"] }
                Toggle(tr("Dim display when the lid is closed"), isOn: $model.darkDisplay)
                autostart
            }
            Button(tr("Restore defaults")) { model.restoreDefaults() }
        } else {
            autostart
        }
        Button(model.copied ? tr("Copied") : tr("Copy diagnostics")) { model.copyDiagnostics() }
        Text(tr("Contains the Mac model, macOS version, status and recent events. No names, addresses or network names."))
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var remote: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(model.checks, id: \.title) { c in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: ["checkmark.circle.fill", "info.circle.fill", "xmark.octagon.fill"][c.level.rawValue])
                        .foregroundStyle([Color.green, .orange, .red][c.level.rawValue])
                        .accessibilityLabel(["OK", tr("Note"), tr("Problem")][c.level.rawValue])
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.title).fontWeight(.medium)
                        Text(c.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        Button(tr("Check again")) { model.loadChecks() }
    }

    @ViewBuilder private var history: some View {
        let events = model.entries.filter { $0.event != nil }.suffix(6).reversed()
        if model.entries.isEmpty {
            Text(tr("Nothing recorded yet.")).foregroundStyle(.secondary)
        } else {
            Text(tr("Battery level, last 3 days")).fontWeight(.medium)
            Chart(Array(model.entries.enumerated()), id: \.offset) { _, e in
                if let soc = e.soc {
                    LineMark(x: .value(tr("History"), e.date), y: .value(tr("Battery"), soc)).interpolationMethod(.stepEnd)
                }
            }
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { AxisGridLine(); AxisValueLabel(format: .dateTime.day().month(.defaultDigits).locale(Strings.locale)) }
            }
            .chartYAxis { AxisMarks(values: [0, 50, 100]) { AxisGridLine(); AxisValueLabel() } }
            .frame(height: 110)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("Battery level, last 3 days"))
            .accessibilityValue(model.entries.compactMap(\.soc).suffix(1).map(percent).joined())
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(events.enumerated()), id: \.offset) { _, e in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: e.event!.isWarning ? "exclamationmark.triangle.fill" : "circle.fill")
                            .font(.caption2).foregroundStyle(e.event!.isWarning ? .orange : .secondary).frame(width: 14)
                            .accessibilityLabel(tr("Note")).accessibilityHidden(!e.event!.isWarning)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.event!.text).fixedSize(horizontal: false, vertical: true)
                            Text(e.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Strings.locale))).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func row(_ name: String, _ value: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary)
            Text(value)
        }
    }
}

private extension View {
    /// The tabs of the macOS 26 design only fill the row on request. Older versions do it anyway.
    @ViewBuilder func fullWidth() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { buttonSizing(.flexible) } else { self }
        #else
        self
        #endif
    }
}

@main
struct WakebookApp: App {
    @StateObject private var model = Model()

    init() {
        let a = CommandLine.arguments
        if a.count == 4, a[1] == "--snapshot" {
            Strings.language = a[3]
            Strings.locale = Locale(identifier: a[3])
            renderPreviews(to: a[2])
            exit(0)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            Panel(model: model)
        } label: {
            Image(systemName: model.snapshot.problem == nil ? "sun.horizon.fill" : "exclamationmark.triangle.fill")
                .accessibilityLabel(model.snapshot.problem.map { "Wakebook: " + $0.text } ?? "Wakebook")
            Text(model.snapshot.soc.map(percent) ?? "")
        }
        .menuBarExtraStyle(.window)
    }
}

/// Renders the panel with sample data to PNG files: `WakebookApp --snapshot DIR LANGUAGE`.
@MainActor
func renderPreviews(to dir: String) {
    _ = NSApplication.shared
    var healthy = Snapshot()
    healthy.soc = 50; healthy.milliamps = 0; healthy.external = true; healthy.lidClosed = true
    healthy.sleepDisabled = true; healthy.limits = [50]; healthy.config = Config(); healthy.canLimitCharge = true
    healthy.state = State(); healthy.state?.updated = Date(); healthy.state?.temperature = 34
    var full = healthy; full.config?.fullCharge = Date(); full.limits = []; full.milliamps = 1500
    var cycle = healthy; cycle.config?.chargeMode = .cycle
    var open = healthy; open.config?.awakeMode = .open
    let start = Date().addingTimeInterval(-3 * 86400)
    var entries = (0..<144).map { i in
        Entry(date: start.addingTimeInterval(Double(i) * 1800), soc: max(50, 98 - i * 2), celsius: 33, event: nil)
    }
    entries.append(Entry(date: Date().addingTimeInterval(-7200), soc: 50, celsius: 33, event: .adapterOff))
    entries.append(Entry(date: Date().addingTimeInterval(-7000), soc: 50, celsius: 33, event: .adapterOn))
    for (name, snapshot, page, dark) in [("overview", healthy, Page.overview, false), ("full", full, .overview, true),
                                         ("remote", healthy, .remote, false), ("history", healthy, .history, true), ("settings", healthy, .settings, false), ("cycle", cycle, .settings, true),
                                         ("open", open, .overview, false), ("stopped", Snapshot(), .overview, false)] {
        let model = Model(live: false)
        model.snapshot = snapshot
        var facts = RemoteFacts()
        facts.alive = true; facts.sleepBlocked = true; facts.external = true; facts.fileVault = true
        facts.tools = ["Screen Sharing", "Tailscale"]; facts.autoUpdates = true
        model.checks = readiness(facts)
        model.entries = entries
        model.page = page
        let view = NSHostingView(rootView: Panel(model: model).background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}
