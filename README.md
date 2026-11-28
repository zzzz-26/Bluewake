<img src="Resources/bluewake.svg" width="88" height="88" alt="Bluewake waveform icon">

# Bluewake

**Keep Bluetooth audio awake.**

Bluewake is a small, open-source macOS menu-bar app for a frustrating headset problem: pausing Music or another media player silences all Bluetooth audio, even though a video or game keeps running.

It runs a silent audio helper and refreshes its Now Playing state by restarting it after Music pauses, with a periodic fallback for other players. You can turn recovery off or quit directly from the menu bar.

The recovery approach was confirmed working with a **SteelSeries Arctis Nova Pro Wireless over Bluetooth**. It is a workaround for the observed cutoff, not a firmware fix or a confirmed diagnosis of power-saving behavior. Other headsets may behave differently.

## Features

- Menu-bar switch to enable or disable audio recovery.
- **Recover Audio Now** for immediate manual recovery.
- Music pause/stop detection, plus a configurable 2, 5, 10, or 30-second fallback—or **Off**.
- Optional media-control forwarding to the last detected audio player.
- A GitHub link in About Bluewake: [zzzz-26/Bluewake](https://github.com/zzzz-26/Bluewake).
- Optional **Launch at Login**, off by default.
- Remembers your recovery and interval preferences.
- Silent output, no microphone access, no telemetry, and no network requests.
- Native Swift and Apple frameworks; no third-party runtime dependencies.

## Requirements

- macOS **13 Ventura or later**.
- An Intel or Apple silicon Mac. The release script builds a universal app; runtime testing has been on Apple silicon.
- A Bluetooth audio device selected as your Mac's sound output.

## Build and run

Install Xcode or Apple's Command Line Tools, then run from this repository:

```sh
./scripts/build.sh
open build/Bluewake.app
```

The build script uses `swiftc`, AppKit, AVFoundation, MediaPlayer, and ServiceManagement. It creates an app bundle and signs it locally with an ad-hoc signature. No package manager or Xcode project is needed. The app appears as a waveform in the menu bar; it does not open a main window or add a Dock icon.

For both processor architectures:

```sh
./scripts/build.sh --universal
```

### Installing a packaged build

Unzip `Bluewake-0.1.0-universal.zip`, move **Bluewake.app** to Applications, and open it. Choose **Launch at Login** only after putting it in its permanent location.

**Distribution status:** the initial locally generated release candidate is ad-hoc signed, not Developer ID signed or notarized. A downloaded copy may be blocked by Gatekeeper. Building locally is the supported development path; maintainers should follow [the release guide](docs/RELEASING.md) before publishing a notarized binary. There is no automatic updater.

## Using Bluewake

1. Connect your Bluetooth headset and select it in macOS Sound settings.
2. Open Bluewake. Recovery is on by default for the first launch.
3. Play a video, then play and pause Music to check whether the audio continues or recovers.
4. Click the waveform in the menu bar to control Bluewake.

| Control | What it does |
| --- | --- |
| Enable Audio Recovery | Starts or stops the audio helper; the menu-bar app stays open. |
| Recover Audio Now | Restarts the helper immediately. |
| Fallback Interval | Sets periodic refresh frequency; default is 5 seconds. **Off** disables the periodic timer while preserving Music-triggered recovery, Recover Audio Now, and helper-failure recovery. |
| Forward Media Controls (Experimental) | Attempts to forward play/pause, stop, track, and skip commands received by the audio helper to the last detected player. Off by default. |
| Launch at Login | Registers or removes Bluewake as a macOS login item. macOS may require approval in System Settings. |
| Copy Diagnostics | Copies version, OS, recovery settings, and helper status to the clipboard for a bug report. |
| Quit Bluewake | Stops recovery, cleans up the helper, and exits. |

Disabling recovery is remembered across launches. Quitting does not change your enabled preference or remove a login item you opted into. To uninstall, turn off **Launch at Login**, quit Bluewake, and move the app to Trash.

## What to expect

**This is recovery, not guaranteed uninterrupted playback.** Music's pause notification normally triggers a refresh after 0.4 seconds. Other players, including QuickTime and previews, rely on the fallback interval. With fallback **Off**, those pauses may require **Recover Audio Now**; Music pause notifications and recovery from a failed helper remain active. Startup and scheduling add some latency. A brief gap can remain, and shorter intervals cause more frequent helper restarts.

Bluewake publishes Now Playing information. It may replace the displayed media title or receive keyboard/headset media commands intended for another player. With forwarding off, if Pause reaches the helper, it exits and recovery starts a new one. With forwarding on, received commands are passed to the menu-bar app for a best-effort attempt at the selected player. Use an application's on-screen controls if media keys behave differently while Bluewake is enabled.

The helper follows the **default audio output**, including built-in speakers if you disconnect Bluetooth. Bluewake does not force a device, change system volume, reconnect Bluetooth, block sleep, or resume your paused music. Continuous audio may use extra headset battery. If recurring refreshes make your setup worse, disable recovery.

Music's notification name is undocumented and may change. When enabled, the timer fallback continues to work without it. A working engine or a “playing” display does not prove that your headset is audible.

## Media-control forwarding

Turn on **Forward Media Controls (Experimental)** in the menu. The **Player** line shows the current target; the status below it reports the last attempt or permission problem. The setting is remembered.

On macOS 14.2+, Bluewake polls Core Audio's active output-process metadata every half second, excludes itself, and remembers the last newly active app. An active stream is not proof of audible sound. Embedded helpers are mapped to their enclosing app where possible; some shared browser/WebKit processes cannot be identified. When multiple apps start between samples, the foreground player wins, then process ID breaks ties. The target stays selected when it pauses, so Play can resume it instead of changing an already-playing background app. Quitting the target does not cause Bluewake to launch it again or choose an unrelated app.

On older macOS, detection is limited to Music and Spotify playback notifications. Those notifications are undocumented. Detection begins when forwarding is enabled; on older systems, start playback once to identify the player. No audio is recorded or analyzed.

- **Music / Spotify:** AppleScript sends play, pause/toggle, next/previous, and skip commands. Spotify Stop is implemented as Pause.
- **QuickTime:** AppleScript supports play, pause/toggle, stop, and timed skips on the front document. Next/previous track is unsupported because QuickTime has no track queue.
- **Other detected apps:** Bluewake attempts targeted play/pause-toggle and next/previous media-key events. The app may ignore these events. Absolute Play/Pause/Stop and timed skip are not converted into ambiguous toggles. Browser tab selection and browser-specific playback control are not implemented.

macOS may ask for **Automation** permission to control Music, Spotify, or QuickTime on the first command. Other apps require **Accessibility** permission; the menu links to the relevant System Settings page. Permissions are only relevant to this opt-in feature; normal audio recovery does not need them. A pending AppleScript command/permission prompt prevents additional script commands from queueing. A command already sent may finish after forwarding is disabled.

The helper sends commands over its private parent pipe. Bluewake never globally reposts media keys, which could route them back to itself. There is no general public API here guaranteeing control of every Now Playing application, so this option is deliberately best-effort. Confirm target selection and behavior with your actual apps.

## How it works

```text
Menu-bar app
  └─ Recovery controller
       ├─ Music pause/stop → delayed refresh
       ├─ Fallback timer → refresh
       └─ Audio helper process
            ├─ AVAudioEngine → digital silence
            └─ MPNowPlayingInfoCenter → playing state
```

Early tests found that a continuously open silent stream and a quiet tone did not prevent the cutoff. Restarting a helper that also published Now Playing state restored audio while Music remained paused. Bluewake automates that observed recovery. It does not claim to control the headset's firmware or send a specific Bluetooth power command.

The helper is a nested app with its own identity. It is terminated and reaped when recovery stops, and watches its parent so it can exit if the menu-bar app is forcibly terminated. Recovery failures are retried with a delay rather than a tight restart loop.

## Privacy

No accounts, analytics, recording, or network services. Music notifications are inspected only for playback state; song metadata is neither retained nor logged. Preferences use macOS UserDefaults. Opt-in media forwarding reads active output-process identifiers (not audio samples) and remembers its target only in memory. Diagnostics include the target app name and forwarding result. Diagnostic text is copied only when you choose **Copy Diagnostics**. Terminal diagnostic runs print process and recovery events locally. Launch at Login is opt-in.

## Testing and development

Requires Python 3 for the tests and source archive tooling:

```sh
./scripts/build.sh
python3 tests/test_cli.py
./scripts/test-routing.sh  # fake helper; no real audio or media commands
# Close Bluewake first. This test opens real silent audio streams:
python3 tests/test_recovery.py
```

The live test covers repeated helper replacement, normal expiry, termination, and orphan cleanup. It does not replace listening tests on physical Bluetooth hardware. See [CONTRIBUTING.md](CONTRIBUTING.md) for UI and headset checks and [docs/VALIDATION.md](docs/VALIDATION.md) for the current evidence.

Foreground diagnostics:

```sh
build/Bluewake.app/Contents/MacOS/Bluewake --recover --interval 5 --duration 30
build/Bluewake.app/Contents/MacOS/Bluewake --help
```

Do not run a diagnostic recovery process alongside the menu-bar app. When migrating from the original Audio Keepalive prototype, run its `Stop.command` first so its launchd job does not run alongside Bluewake.

## Releases and contributing

[Release guide](docs/RELEASING.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

Bluewake is independent of Apple and SteelSeries. Licensed under the [MIT License](LICENSE).
