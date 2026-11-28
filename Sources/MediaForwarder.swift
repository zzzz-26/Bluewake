import AppKit
import CoreAudio
import ApplicationServices

/// Metadata-only output tracking: no taps, audio capture, or private MediaRemote APIs.
final class MediaForwarder: NSObject {
    private var selection = AudioTargetSelection()
    private var timer: Timer?
    private var enabled = false
    private var busy = false
    private var generation = 0
    private(set) var lastResult = "Not used"
    var targetName: String { selection.target?.name ?? "No player detected" }

    func start() {
        guard !enabled else { return }
        enabled = true
        for name in ["com.apple.Music.playerInfo", "com.spotify.client.PlaybackStateChanged"] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(playerChanged(_:)),
                name: Notification.Name(name), object: nil, suspensionBehavior: .deliverImmediately)
        }
        sample()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.sample() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        enabled = false
        generation += 1
        timer?.invalidate()
        timer = nil
        DistributedNotificationCenter.default().removeObserver(self)
        selection = AudioTargetSelection()
        lastResult = "Forwarding off"
    }

    @objc private func playerChanged(_ notification: Notification) {
        guard enabled, notification.userInfo?["Player State"] as? String == "Playing" else { return }
        let id = notification.name.rawValue == "com.apple.Music.playerInfo" ? "com.apple.Music" : "com.spotify.client"
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            selection.observedPlaying(AudioTarget(pid: app.processIdentifier, bundleID: id, name: app.localizedName ?? id))
        }
    }

    private func sample() {
        guard enabled else { return }
        if #available(macOS 14.2, *) {
            guard let targets = audioTargets() else { return }
            selection.update(active: targets, frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier)
        }
    }

    @available(macOS 14.2, *)
    private func audioTargets() -> [AudioTarget]? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return nil }
        if size == 0 { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        let status = objects.withUnsafeMutableBytes {
            AudioObjectGetPropertyData(system, &address, 0, nil, &size, $0.baseAddress!)
        }
        guard status == noErr else { return nil }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        var targets: [Int32: AudioTarget] = [:]
        for object in objects.prefix(Int(size) / MemoryLayout<AudioObjectID>.size) {
            guard readUInt(object, kAudioProcessPropertyIsRunningOutput) == 1,
                  let pid = readUInt(object, kAudioProcessPropertyPID),
                  let process = NSRunningApplication(processIdentifier: Int32(bitPattern: pid)) else { continue }
            // Resolve embedded browser audio helpers to the enclosing application.
            let owner = apps.first { app in
                if app.processIdentifier == process.processIdentifier { return true }
                guard let root = app.bundleURL?.path, let child = process.bundleURL?.path else { return false }
                return child.hasPrefix(root + "/")
            }
            guard let app = owner, let id = app.bundleIdentifier,
                  !id.hasPrefix("dev.bluewake."), !id.hasPrefix("local.codexplayground.") else { continue }
            targets[app.processIdentifier] = AudioTarget(pid: app.processIdentifier, bundleID: id, name: app.localizedName ?? id)
        }
        return Array(targets.values)
    }

    private func readUInt(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var result: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &result) == noErr ? result : nil
    }

    func forward(_ request: MediaRequest) {
        guard enabled else { return }
        guard let target = selection.target,
              let app = NSRunningApplication(processIdentifier: target.pid),
              !app.isTerminated, app.bundleIdentifier == target.bundleID else {
            lastResult = "No detected player is still running"
            return
        }
        if let source = request.script(bundleID: target.bundleID) {
            guard !busy else { lastResult = "Waiting for the previous command or Automation approval"; return }
            busy = true
            let token = generation
            lastResult = "Sending \(request.action.rawValue) to \(target.name)"
            // AppleScript may wait for Automation permission. Never block the audio/UI loop.
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                var error: NSDictionary?
                NSAppleScript(source: source)?.executeAndReturnError(&error)
                let code = error?[NSAppleScript.errorNumber] as? Int
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.busy = false
                    guard self.enabled, self.generation == token else { return }
                    self.lastResult = code.map { "Command failed (\($0)); check Automation permission" }
                        ?? "Sent \(request.action.rawValue) to \(target.name)"
                }
            }
            return
        }
        guard let key = request.mediaKey else {
            lastResult = "\(request.action.rawValue) is not supported for \(target.name)"
            return
        }
        guard AXIsProcessTrusted() else {
            lastResult = "Accessibility permission needed for targeted media keys"
            return
        }
        // Post only to the selected process. Global reposting could loop back into Bluewake.
        for down in [true, false] {
            let flags = down ? 0xA00 : 0xB00
            guard let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(flags)), timestamp: 0,
                windowNumber: 0, context: nil, subtype: 8, data1: (key << 16) | flags, data2: -1)?.cgEvent else { continue }
            event.postToPid(target.pid)
        }
        lastResult = "Attempted \(request.action.rawValue) for \(target.name); app support varies"
    }
}
