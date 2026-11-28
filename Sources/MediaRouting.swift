import Foundation

enum MediaAction: String, Codable {
    case play, pause, toggle, stop, next, previous, skipForward, skipBackward
}

struct MediaRequest: Codable {
    let action: MediaAction
    var seconds: Double = 15

    var safeSeconds: Double { seconds.isFinite ? min(max(seconds, 1), 600) : 15 }

    /// Only fixed, known application identifiers are interpolated into scripts.
    func script(bundleID: String) -> String? {
        let body: String
        switch bundleID {
        case "com.apple.Music", "com.spotify.client":
            switch action {
            case .play: body = "play"
            case .pause: body = "pause"
            case .toggle: body = "playpause"
            case .stop: body = bundleID == "com.spotify.client" ? "pause" : "stop"
            case .next: body = "next track"
            case .previous: body = "previous track"
            case .skipForward: body = "set player position to (player position + \(safeSeconds))"
            case .skipBackward: body = "set player position to ((player position - \(safeSeconds)))\nif player position < 0 then set player position to 0"
            }
        case "com.apple.QuickTimePlayerX":
            let command: String
            switch action {
            case .play: command = "play"
            case .pause: command = "pause"
            case .stop: command = "stop"
            case .toggle: command = "if playing then\npause\nelse\nplay\nend if"
            case .skipForward:
                command = "set current time to (current time + \(safeSeconds))"
            case .skipBackward:
                command = "set t to current time - \(safeSeconds)\nif t < 0 then set t to 0\nset current time to t"
            case .next, .previous: return nil // QuickTime has no track queue.
            }
            body = "if (count of documents) = 0 then error \"No open movie\"\ntell front document\n\(command)\nend tell"
        default: return nil
        }
        return "with timeout of 10 seconds\ntell application id \"\(bundleID)\"\n\(body)\nend tell\nend timeout"
    }

    // Absolute play/pause/stop cannot safely be mapped to a toggle for unknown apps.
    var mediaKey: Int? {
        switch action {
        case .toggle: return 16
        case .next: return 17
        case .previous: return 18
        default: return nil
        }
    }
}

struct AudioTarget: Equatable {
    let pid: Int32
    let bundleID: String
    let name: String
}

struct AudioTargetSelection {
    private(set) var target: AudioTarget?
    private var previousPIDs: Set<Int32> = []

    mutating func observedPlaying(_ app: AudioTarget) { target = app }

    mutating func update(active: [AudioTarget], frontmostPID: Int32?) {
        let fresh = active.filter { !previousPIDs.contains($0.pid) }
        previousPIDs = Set(active.map(\.pid))
        // Keep the last player after it pauses, rather than choosing background audio.
        // Simultaneous starts have no known ordering: prefer foreground, then PID.
        if let next = fresh.first(where: { $0.pid == frontmostPID }) ?? fresh.sorted(by: { $0.pid < $1.pid }).first {
            target = next
        }
    }
}
