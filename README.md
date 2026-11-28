<img src="Resources/bluewake.svg" width="88" height="88" alt="Bluewake waveform icon">

# Bluewake

**Keep Bluetooth audio awake.**

Bluewake is a small, open-source macOS menu-bar app for a frustrating headset problem: pausing Music or another media player silences all Bluetooth audio, even though a video or game keeps running.

It runs a silent audio helper and refreshes its Now Playing state by restarting it after Music pauses, with a periodic fallback for other players. You can turn recovery off or quit directly from the menu bar.

The recovery approach was confirmed working with a **SteelSeries Arctis Nova Pro Wireless over Bluetooth**. It is a workaround for the observed cutoff, not a firmware fix or a confirmed diagnosis of power-saving behavior. Other headsets may behave differently.

## Features

- Menu-bar switch to enable or disable audio recovery.
- **Recover Audio Now** for immediate manual recovery.
- Music pause/stop detection, plus a configurable 2, 5, 10, or 30-second fallback.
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
| Fallback Interval | Sets how often to refresh when no Music pause notification arrives; default is 5 seconds. |
| Launch at Login | Registers or removes Bluewake as a macOS login item. macOS may require approval in System Settings. |
| Copy Diagnostics | Copies version, OS, recovery settings, and helper status to the clipboard for a bug report. |
| Quit Bluewake | Stops recovery, cleans up the helper, and exits. |

Disabling recovery is remembered across launches. Quitting does not change your enabled preference or remove a login item you opted into. To uninstall, turn off **Launch at Login**, quit Bluewake, and move the app to Trash.

## What to expect

**This is recovery, not guaranteed uninterrupted playback.** Music's pause notification normally triggers a refresh after 0.4 seconds. Other players, including QuickTime and previews, rely on the fallback interval. Startup and scheduling add some latency. A brief gap can remain, and shorter intervals cause more frequent helper restarts.

Bluewake publishes Now Playing information. It may replace the displayed media title or receive keyboard/headset media commands intended for another player. If Pause reaches the helper, it exits and recovery starts a new one. Use an application's on-screen controls if media keys behave differently while Bluewake is enabled.

The helper follows the **default audio output**, including built-in speakers if you disconnect Bluetooth. Bluewake does not force a device, change system volume, reconnect Bluetooth, block sleep, or resume your paused music. Continuous audio may use extra headset battery. If recurring refreshes make your setup worse, disable recovery.

Music's notification name is undocumented and may change. The timer fallback continues to work without it. A working engine or a “playing” display does not prove that your headset is audible.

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

No accounts, analytics, recording, or network services. Music notifications are inspected only for playback state; song metadata is neither retained nor logged. Preferences use macOS UserDefaults. Diagnostic text is copied only when you choose **Copy Diagnostics**. Terminal diagnostic runs print process and recovery events locally. Launch at Login is opt-in.

## Testing and development

Requires Python 3 for the tests and source archive tooling:

```sh
./scripts/build.sh
python3 tests/test_cli.py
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
