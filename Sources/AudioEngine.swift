import AVFoundation
import AppKit
import MediaPlayer

final class AudioEngine {
    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var watchdog: Timer?
    private var needsRebuild = true
    private var lastError: String?
    private let amplitude: Float
    private let publishMediaState: Bool
    private let forwardControls: Bool
    private var mediaTimer: Timer?
    private var commandTargets: [(MPRemoteCommand, Any)] = []
    private let startedAt = Date()

    init(toneDB: Double?, publishMediaState: Bool, forwardControls: Bool = false) {
        amplitude = toneDB.map { Float(pow(10, $0 / 20)) } ?? 0
        self.publishMediaState = publishMediaState
        self.forwardControls = forwardControls
    }

    func start() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.needsRebuild = true }
        rebuild()
        if publishMediaState {
            let commands = MPRemoteCommandCenter.shared()
            let routes: [(MPRemoteCommand, MediaAction)] = forwardControls ? [
                (commands.playCommand, .play), (commands.pauseCommand, .pause),
                (commands.togglePlayPauseCommand, .toggle), (commands.stopCommand, .stop),
                (commands.nextTrackCommand, .next), (commands.previousTrackCommand, .previous),
                (commands.skipForwardCommand, .skipForward), (commands.skipBackwardCommand, .skipBackward)
            ] : [(commands.pauseCommand, .pause), (commands.togglePlayPauseCommand, .toggle), (commands.stopCommand, .stop)]
            commands.skipForwardCommand.preferredIntervals = [15]
            commands.skipBackwardCommand.preferredIntervals = [15]
            for (command, action) in routes {
                command.isEnabled = true
                let target = command.addTarget { [weak self] event in
                    guard let self else { return .commandFailed }
                    if self.forwardControls {
                        let request = MediaRequest(action: action, seconds: (event as? MPSkipIntervalCommandEvent)?.interval ?? 15)
                        // Anonymous stdout pipe is read only by our supervising app.
                        if let data = try? JSONEncoder().encode(request), let json = String(data: data, encoding: .utf8) {
                            print("BLUEWAKE_CONTROL:" + json)
                            fflush(stdout)
                        }
                    } else {
                        DispatchQueue.main.async { self.stop(); exit(0) }
                    }
                    return .success
                }
                commandTargets.append((command, target))
            }
            publishState()
            mediaTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                self?.publishState()
            }
            print("Now Playing publication enabled.")
            fflush(stdout)
        }
        watchdog = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.needsRebuild || self.engine?.isRunning != true { self.rebuild() }
        }
    }

    private func publishState() {
        let center = MPNowPlayingInfoCenter.default()
        guard engine?.isRunning == true else {
            center.playbackState = .stopped
            return
        }
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: "Bluewake",
            MPMediaItemPropertyArtist: "Bluetooth audio recovery",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: Date().timeIntervalSince(startedAt),
            MPNowPlayingInfoPropertyPlaybackRate: 1.0
        ]
        center.playbackState = .playing
    }

    private func rebuild() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.stop()
        engine = nil
        needsRebuild = false
        let candidate = AVAudioEngine()
        let hardware = candidate.outputNode.outputFormat(forBus: 0)
        guard hardware.sampleRate > 0, hardware.channelCount > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: hardware.sampleRate,
                                         channels: min(hardware.channelCount, 2)) else {
            report("Waiting for an available audio output")
            needsRebuild = true
            return
        }
        let amplitude = self.amplitude
        let step = 2 * Double.pi * 200 / format.sampleRate
        var phase = 0.0
        let source = AVAudioSourceNode(format: format) { silent, _, frames, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            silent.pointee = ObjCBool(amplitude == 0)
            // No allocations, locks, logging, or system calls in the audio callback.
            for frame in 0..<Int(frames) {
                let sample: Float = amplitude == 0 ? 0 : amplitude * Float(sin(phase))
                for buffer in buffers {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                }
                phase += step
                if phase >= 2 * Double.pi { phase -= 2 * Double.pi }
            }
            return noErr
        }
        candidate.attach(source)
        candidate.connect(source, to: candidate.mainMixerNode, format: format)
        candidate.connect(candidate.mainMixerNode, to: candidate.outputNode, format: format)
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: candidate, queue: .main
        ) { [weak self] _ in self?.needsRebuild = true }
        engine = candidate
        do {
            try candidate.start()
            print("Keepalive running: \(amplitude == 0 ? "silence" : "quiet 200 Hz tone"), \(Int(format.sampleRate)) Hz. Ctrl-C to stop.")
            fflush(stdout)
            lastError = nil
        } catch {
            report("Audio start failed; retrying: \(error.localizedDescription)")
            needsRebuild = true
        }
    }

    private func report(_ message: String) {
        if lastError != message { fputs(message + "\n", stderr); lastError = message }
    }

    func stop() {
        mediaTimer?.invalidate()
        if publishMediaState {
            MPNowPlayingInfoCenter.default().playbackState = .stopped
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            for (command, target) in commandTargets { command.removeTarget(target) }
            commandTargets.removeAll()
        }
        watchdog?.invalidate()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        engine?.stop()
    }
}

