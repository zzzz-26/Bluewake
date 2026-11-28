import AppKit
import ServiceManagement

final class MenuBarApp: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private var statusItem: NSStatusItem!
    private var recovery: RecoveryController?
    private let defaults = UserDefaults.standard
    private var enabled = true
    private var interval = 5.0

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["recoveryEnabled": true, "refreshInterval": 5.0])
        enabled = defaults.bool(forKey: "recoveryEnabled")
        interval = defaults.double(forKey: "refreshInterval")
        if ![2.0, 5.0, 10.0, 30.0].contains(interval) { interval = 5 }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = Self.menuIcon()
        statusItem.button?.setAccessibilityLabel("Bluewake")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        if enabled { startRecovery() }
        updateAppearance()
    }

    private static func menuIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { _ in
            NSColor.labelColor.setStroke()
            let path = NSBezierPath()
            path.lineWidth = 1.8
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            // A quiet waveform held between two open arcs.
            path.move(to: NSPoint(x: 2, y: 10))
            for point in [NSPoint(x: 5, y: 10), NSPoint(x: 7, y: 15), NSPoint(x: 10, y: 5), NSPoint(x: 13, y: 14), NSPoint(x: 15, y: 10), NSPoint(x: 18, y: 10)] {
                path.line(to: point)
            }
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    private func startRecovery() {
        guard recovery == nil else { return }
        let controller = RecoveryController(executable: helperURL(), refreshInterval: interval)
        controller.onUpdate = { [weak self] in self?.updateAppearance() }
        recovery = controller
        controller.start()
    }

    func stopRecovery() {
        recovery?.stop()
        recovery = nil
        updateAppearance()
    }

    private func updateAppearance() {
        statusItem?.button?.appearsDisabled = !enabled
        statusItem?.button?.toolTip = "Bluewake — \(enabled ? "Recovery on" : "Recovery off")"
    }

    private func item(_ title: String, _ action: Selector? = nil, key: String = "") -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: key)
        result.target = self
        return result
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(item("Bluewake"))
        menu.addItem(item(enabled ? "Bluetooth recovery is on" : "Bluetooth recovery is off"))
        menu.addItem(.separator())
        let toggle = item("Enable Audio Recovery", #selector(toggleRecovery))
        toggle.state = enabled ? .on : .off
        menu.addItem(toggle)
        let recover = item("Recover Audio Now", #selector(recoverNow))
        recover.isEnabled = enabled
        menu.addItem(recover)
        let intervalItem = item("Fallback Interval")
        let intervals = NSMenu()
        for seconds in [2, 5, 10, 30] {
            let choice = item("\(seconds) seconds\(seconds == 5 ? " (Default)" : "")", #selector(changeInterval(_:)))
            choice.tag = seconds
            choice.state = interval == Double(seconds) ? .on : .off
            intervals.addItem(choice)
        }
        intervalItem.submenu = intervals
        menu.addItem(intervalItem)
        menu.addItem(.separator())
        let login = item("Launch at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        if SMAppService.mainApp.status == .requiresApproval {
            menu.addItem(item("Approve in Login Items…", #selector(openLoginSettings)))
        }
        menu.addItem(item("Copy Diagnostics", #selector(copyDiagnostics)))
        menu.addItem(item("About Bluewake", #selector(about)))
        menu.addItem(.separator())
        menu.addItem(item("Quit Bluewake", #selector(quit), key: "q"))
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(recoverNow) { return enabled }
        return menuItem.action != nil
    }

    @objc private func toggleRecovery() {
        enabled.toggle()
        defaults.set(enabled, forKey: "recoveryEnabled")
        if enabled { startRecovery() } else { stopRecovery() }
        updateAppearance()
    }

    @objc private func recoverNow() { recovery?.restart() }

    @objc private func changeInterval(_ sender: NSMenuItem) {
        interval = Double(sender.tag)
        defaults.set(interval, forKey: "refreshInterval")
        stopRecovery()
        if enabled { startRecovery() }
    }

    @objc private func toggleLogin() {
        do {
            switch SMAppService.mainApp.status {
            case .enabled, .requiresApproval: try SMAppService.mainApp.unregister()
            default: try SMAppService.mainApp.register()
            }
        } catch { showMessage("Couldn’t change Launch at Login", error.localizedDescription) }
    }

    @objc private func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }

    @objc private func copyDiagnostics() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let text = """
        Bluewake \(version)
        macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        Recovery: \(enabled ? "on" : "off")
        Fallback: \(Int(interval)) seconds
        Helper running: \(recovery?.helperPID != nil)
        Refreshes this session: \(recovery?.refreshCount ?? 0)
        Last event: \(recovery?.lastEvent ?? "Recovery off")
        Login item: \(SMAppService.mainApp.status == .enabled ? "enabled" : "not enabled")
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc private func about() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        showMessage("Bluewake \(version)", "Keep Bluetooth audio awake.\n\nRecovers audio after media pauses by restarting a silent Now Playing helper.\n\nMedia keys may target Bluewake. Recovery can leave brief gaps and use extra battery.\n\nOpen source · MIT License\n© 2026 Bluewake contributors")
    }

    private func showMessage(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) { stopRecovery() }
}
