import Foundation
import Darwin

/// Keeps restartable playback publication in a child process. Restarting the whole
/// helper reproduces the manual recovery that worked on the user's headset.
final class RecoveryController: NSObject {
    private let executable: URL
    private let childArguments: [String]
    let refreshInterval: TimeInterval
    var onUpdate: (() -> Void)?
    private(set) var refreshCount = 0
    private(set) var lastEvent = "Starting"
    private(set) var helperPID: Int32?
    var onMediaCommand: ((MediaRequest) -> Void)?
    private var controlPipe: Pipe?
    private var controlBuffer = ""
    private var child: Process?
    private var fallback: Timer?
    private var pendingPause: DispatchWorkItem?
    private var forceStop: DispatchWorkItem?
    private var stopping = false
    private var lastRestart = Date.distantPast

    init(executable: URL, refreshInterval: TimeInterval, forwardControls: Bool = false) {
        self.executable = executable
        self.childArguments = ["--helper", "--parent-pid", String(getpid())] + (forwardControls ? ["--forward-controls"] : [])
        self.refreshInterval = refreshInterval
    }

    private func log(_ message: String) {
        lastEvent = message
        onUpdate?()
        print("[recovery \(ISO8601DateFormatter().string(from: Date()))] \(message)")
        fflush(stdout)
    }

    func start() {
        // Music's notification name/payload are not a documented Apple API.
        // The periodic fallback does not depend on their availability.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(musicChanged(_:)),
            name: Notification.Name("com.apple.Music.playerInfo"), object: nil,
            suspensionBehavior: .deliverImmediately)
        log("Automatic recovery enabled; fallback interval \(refreshInterval)s. Media keys may target the helper.")
        launch()
        if refreshInterval > 0 {
        fallback = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, !self.stopping else { return }
            if Date().timeIntervalSince(self.lastRestart) >= self.refreshInterval {
                self.restart(reason: "periodic fallback")
            }
        }
        if let fallback { RunLoop.main.add(fallback, forMode: .common) }
        }
    }

    @objc private func musicChanged(_ note: Notification) {
        guard let state = note.userInfo?["Player State"] as? String,
              ["Playing", "Paused", "Stopped"].contains(state) else { return }
        // Log only the playback state, never song titles or library metadata.
        log("Music state: \(state)")
        pendingPause?.cancel()
        guard state == "Paused" || state == "Stopped" else { return }
        let work = DispatchWorkItem { [weak self] in self?.restart(reason: "Music \(state.lowercased())") }
        pendingPause = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func launch() {
        guard !stopping, child == nil else { return }
        let process = Process()
        process.executableURL = executable
        process.arguments = childArguments
        if childArguments.contains("--forward-controls") {
            let pipe = Pipe()
            controlPipe = pipe
            controlBuffer = ""
            process.standardOutput = pipe
            pipe.fileHandleForReading.readabilityHandler = { [weak self, weak process] handle in
                let data = handle.availableData
                if data.isEmpty { handle.readabilityHandler = nil; return }
                DispatchQueue.main.async {
                    guard let self, let process, self.child === process, !self.stopping else { return }
                    self.controlBuffer += String(decoding: data, as: UTF8.self)
                    while let newline = self.controlBuffer.firstIndex(of: "\n") {
                        let line = String(self.controlBuffer[..<newline])
                        self.controlBuffer.removeSubrange(...newline)
                        let prefix = "BLUEWAKE_CONTROL:"
                        if line.hasPrefix(prefix),
                           let command = try? JSONDecoder().decode(MediaRequest.self, from: Data(line.dropFirst(prefix.count).utf8)) {
                            self.onMediaCommand?(command)
                        }
                    }
                    if self.controlBuffer.utf8.count > 8192 { self.controlBuffer = "" }
                }
            }
        } else {
            process.standardOutput = FileHandle.standardOutput
        }
        process.standardError = FileHandle.standardError
        process.terminationHandler = { [weak self] exited in
            DispatchQueue.main.async {
                guard let self, self.child === exited else { return }
                self.forceStop?.cancel()
                self.forceStop = nil
                self.controlPipe?.fileHandleForReading.readabilityHandler = nil
                self.controlPipe = nil
                self.child = nil
                self.helperPID = nil
                self.log("Helper exited (status \(exited.terminationStatus))")
                // Avoid a tight loop if the audio helper repeatedly crashes.
                let delay = exited.terminationStatus == 0 ? 0.15 : max(0.15, 1 - Date().timeIntervalSince(self.lastRestart))
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.launch() }
            }
        }
        lastRestart = Date()
        do {
            try process.run()
            child = process
            helperPID = process.processIdentifier
            log("Helper started, PID \(process.processIdentifier)")
        } catch {
            log("Unable to start helper: \(error.localizedDescription); will retry")
            controlPipe?.fileHandleForReading.readabilityHandler = nil
            controlPipe = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.launch() }
        }
    }

    func restart(reason: String = "manual recovery") {
        guard !stopping, forceStop == nil else { return }
        refreshCount += 1
        log("Refreshing: \(reason)")
        lastRestart = Date()
        guard let child else { launch(); return }
        guard child.isRunning else { return } // termination handler will replace it
        child.terminate()
        let work = DispatchWorkItem { [weak self, weak child] in
            guard let self, let child, self.child === child, child.isRunning else { return }
            self.log("Helper did not exit; terminating owned PID \(child.processIdentifier)")
            kill(child.processIdentifier, SIGKILL)
        }
        forceStop = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    func stop() {
        stopping = true
        controlPipe?.fileHandleForReading.readabilityHandler = nil
        controlPipe = nil
        fallback?.invalidate()
        pendingPause?.cancel()
        forceStop?.cancel()
        DistributedNotificationCenter.default().removeObserver(self)
        if let child, child.isRunning {
            child.terminationHandler = nil
            child.terminate()
            // Bounded shutdown, then reap our own child so Stop leaves no helper.
            let deadline = Date().addingTimeInterval(2)
            while child.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
            if child.isRunning { kill(child.processIdentifier, SIGKILL) }
            child.waitUntilExit()
        }
        child = nil
        helperPID = nil
        log("Stopped; helper reaped")
    }
}
