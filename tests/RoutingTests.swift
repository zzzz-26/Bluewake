import Foundation
import Darwin

@main
struct RoutingTests {
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError(message) }
    }

    static func pump(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    static func main() throws {
        let music = AudioTarget(pid: 10, bundleID: "com.apple.Music", name: "Music")
        let browser = AudioTarget(pid: 20, bundleID: "test.browser", name: "Browser")
        var selection = AudioTargetSelection()
        selection.update(active: [browser, music], frontmostPID: music.pid)
        check(selection.target == music, "Simultaneous starts should prefer foreground")
        selection.update(active: [browser], frontmostPID: browser.pid)
        check(selection.target == music, "Pausing Music must not redirect to existing background audio")
        selection.update(active: [], frontmostPID: nil)
        selection.update(active: [browser], frontmostPID: nil)
        check(selection.target == browser, "New playback should become the target")
        selection.observedPlaying(music)
        check(selection.target == music, "Playback notification should update target")
        for action in [MediaAction.play, .pause, .toggle, .stop, .next, .previous, .skipForward, .skipBackward] {
            check(MediaRequest(action: action).script(bundleID: music.bundleID) != nil, "Music mapping missing")
            check(MediaRequest(action: action).script(bundleID: "com.spotify.client") != nil, "Spotify mapping missing")
        }
        check(MediaRequest(action: .next).script(bundleID: "com.apple.QuickTimePlayerX") == nil, "Don't invent QuickTime track commands")
        check(MediaRequest(action: .pause).mediaKey == nil, "Absolute pause must not become toggle")
        check(MediaRequest(action: .toggle).mediaKey == 16, "Toggle key mapping")
        check(MediaRequest(action: .play).script(bundleID: "bad\"\nactivate") == nil, "Unknown IDs must not enter scripts")
        check(MediaRequest(action: .skipForward, seconds: .infinity).safeSeconds == 15, "Reject invalid skip duration")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = folder.appendingPathComponent("fake-helper")
        // No audio or media APIs: this exercises the real supervisor and private pipe.
        try "#!/bin/sh\nprintf '%s\\n' 'ignored log' 'BLUEWAKE_CONTROL:{\"action\":\"next\",\"seconds\":15}'\nexec /bin/sleep 30\n".write(to: helper, atomically: true, encoding: .utf8)
        chmod(helper.path, 0o700)
        let controller = RecoveryController(executable: helper, refreshInterval: 0, forwardControls: true)
        var received: [MediaAction] = []
        controller.onMediaCommand = { received.append($0.action) }
        controller.start()
        pump(2.2)
        check(controller.refreshCount == 0, "Fallback off must not trigger periodic refresh")
        check(received == [.next], "Pipe must forward one command and ignore logs")
        let firstPID = controller.helperPID
        controller.restart()
        pump(1.5)
        check(controller.refreshCount == 1, "Manual recovery must work with fallback off")
        check(controller.helperPID != firstPID && controller.helperPID != nil, "Helper must be replaced")
        check(received == [.next, .next], "New helper must retain forwarding")
        let lastPID = controller.helperPID!
        controller.stop()
        pump(0.2)
        check(kill(lastPID, 0) == -1 && errno == ESRCH, "Stop must reap child")
        print("PASS: target selection, command mappings, fallback off, manual refresh, command pipe, cleanup")
    }
}
