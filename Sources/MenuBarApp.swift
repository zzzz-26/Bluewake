import AppKit
import ServiceManagement

final class MenuBarApp: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private var statusItem: NSStatusItem!
    private var recovery: RecoveryController?
    private let defaults = UserDefaults.standard
    private var enabled = true
    private var interval = 5.0
    private var forwardControls = false
    private let forwarder = MediaForwarder()

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["recoveryEnabled": true, "refreshInterval": 5.0, "forwardMediaControls": false])
        enabled = defaults.bool(forKey: "recoveryEnabled")
        interval = defaults.double(forKey: "refreshInterval")
        if ![0.0, 2.0, 5.0, 10.0, 30.0].contains(interval) { interval = 5 }
        forwardControls = defaults.bool(forKey: "forwardMediaControls")
        if forwardControls { forwarder.start() }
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
        let controller = RecoveryController(executable: helperURL(), refreshInterval: interval, forwardControls: forwardControls)
        controller.onMediaCommand = { [weak self] request in self?.forwarder.forward(request) }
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
        for seconds in [0, 2, 5, 10, 30] {
            let choice = item(seconds == 0 ? "Off (No Periodic Refresh)" : "\(seconds) seconds\(seconds == 5 ? " (Default)" : "")", #selector(changeInterval(_:)))
            choice.tag = seconds
            choice.state = interval == Double(seconds) ? .on : .off
            intervals.addItem(choice)
        }
        intervalItem.submenu = intervals
        menu.addItem(intervalItem)
        let forwarding = item("Forward Media Controls (Experimental)", #selector(toggleForwarding))
        forwarding.state = forwardControls ? .on : .off
        menu.addItem(forwarding)
        if forwardControls {
            menu.addItem(item("Player: " + forwarder.targetName))
            menu.addItem(item(forwarder.lastResult))
            menu.addItem(item("Accessibility Settings…", #selector(openAccessibility)))
        }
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
        return menuItem.hasSubmenu || menuItem.action != nil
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

    @objc private func toggleForwarding() {
        forwardControls.toggle()
        defaults.set(forwardControls, forKey: "forwardMediaControls")
        stopRecovery()
        if forwardControls { forwarder.start() } else { forwarder.stop() }
        if enabled { startRecovery() }
        if forwardControls {
            showMessage("Media-control forwarding", "Bluewake will attempt to control the last detected audio player. Music, Spotify, and QuickTime may ask for Automation permission. Other apps need Accessibility permission and may ignore targeted media keys.\n\nDetection uses active output streams on macOS 14.2+; on older systems it uses Music/Spotify notifications. See Player and status in the menu. Unsupported commands will not be sent globally.")
        }
    }

    @objc private func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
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
        Fallback: \(interval == 0 ? "off" : "\(Int(interval)) seconds")
        Forward media controls: \(forwardControls)
        Forwarding target: \(forwarder.targetName)
        Forwarding result: \(forwarder.lastResult)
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
        let description = "Keep Bluetooth audio awake.\n\nRecovers audio after media pauses by restarting a silent Now Playing helper.\n\nMedia keys may target Bluewake. Recovery can leave brief gaps and use extra battery.\n\nOpen source · MIT License\n© 2026 Bluewake contributors\n\nhttps://github.com/zzzz-26/Bluewake"
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Bluewake \(version)"
        alert.informativeText = description
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "View on GitHub")
        if alert.runModal() == .alertSecondButtonReturn {
            NSWorkspace.shared.open(URL(string: "https://github.com/zzzz-26/Bluewake")!)
        }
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

    func applicationWillTerminate(_ notification: Notification) { stopRecovery(); forwarder.stop() }
}
