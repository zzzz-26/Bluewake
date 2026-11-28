import AppKit
import Darwin

let usage = """
Bluewake — recover Bluetooth audio after media pauses.

Open Bluewake.app normally for the menu-bar controls.
Command-line diagnostics:
  Bluewake --recover [--interval 5] [--duration SECONDS]
  Bluewake --helper [--duration SECONDS]
  Bluewake --help

Intervals: 0 (fallback off), or 2–60 seconds. No microphone, network, or third-party packages.
"""

struct Options {
    var forwardControls = false
    var helper = false
    var recover = false
    var interval = 5.0
    var duration: Double?
    var parentPID: Int32?
}

func fail(_ message: String) -> Never {
    fputs("\(message)\n\(usage)\n", stderr)
    exit(2)
}

var options = Options()
var arguments = Array(CommandLine.arguments.dropFirst())
var suppliedInterval = false
while !arguments.isEmpty {
    let flag = arguments.removeFirst()
    switch flag {
    case "--help", "-h": print(usage); exit(0)
    case "--helper": options.helper = true
    case "--forward-controls": options.forwardControls = true
    case "--recover": options.recover = true
    case "--interval", "--duration", "--parent-pid":
        guard !arguments.isEmpty, let value = Double(arguments.removeFirst()), value.isFinite else {
            fail("Expected a finite number for \(flag)")
        }
        if flag == "--interval" {
            guard value == 0 || (2 ... 60).contains(value) else { fail("Interval must be 0 (off) or 2–60 seconds") }
            options.interval = value
            suppliedInterval = true
        } else if flag == "--duration" {
            guard value > 0 else { fail("Duration must be positive") }
            options.duration = value
        } else {
            guard value >= 2, value <= Double(Int32.max), value.rounded() == value else {
                fail("Invalid parent process ID")
            }
            options.parentPID = Int32(value)
        }
    default: fail("Unknown option: \(flag)")
    }
}
if options.forwardControls && !options.helper { fail("--forward-controls is an internal helper option") }
if options.helper && options.recover { fail("Choose one diagnostic mode") }
if suppliedInterval && !options.recover { fail("--interval requires --recover") }
if options.parentPID != nil && !options.helper { fail("--parent-pid is for the helper only") }
if options.duration != nil && !options.helper && !options.recover { fail("--duration requires a diagnostic mode") }

func helperURL() -> URL {
    Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Bluewake Audio.app/Contents/MacOS/BluewakeAudio")
}

var signalSources: [DispatchSourceSignal] = []
func installSignalHandlers(_ shutdown: @escaping () -> Void) {
    for number in [SIGINT, SIGTERM] {
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
        source.setEventHandler { shutdown(); exit(0) }
        source.resume()
        signalSources.append(source)
    }
}

if options.helper || options.recover {
    let engine = AudioEngine(toneDB: nil, publishMediaState: true, forwardControls: options.forwardControls)
    let recovery = RecoveryController(executable: helperURL(), refreshInterval: options.interval)
    let shutdown = { if options.helper { engine.stop() } else { recovery.stop() } }
    installSignalHandlers(shutdown)
    if options.helper {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        engine.start()
    } else {
        recovery.start()
    }
    var parentWatch: Timer?
    if let expected = options.parentPID {
        parentWatch = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if getppid() != expected { shutdown(); exit(0) }
        }
    }
    if let duration = options.duration {
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { shutdown(); exit(0) }
    }
    withExtendedLifetime(parentWatch) { RunLoop.main.run() }
} else {
    let app = NSApplication.shared
    let delegate = MenuBarApp()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    installSignalHandlers { delegate.stopRecovery() }
    app.run()
}
