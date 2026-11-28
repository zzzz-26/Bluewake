# Contributing to Bluewake

Bug reports and focused improvements are welcome. Keep the recovery mechanism small, observable, and reversible.

## Getting started

Build with `./scripts/build.sh`. There are no third-party packages. macOS 13+ and Xcode or Command Line Tools are required; Python 3 is used for tests and packaging. Source is compiled in Swift's default language mode; the tested local compiler is Swift 6.3.3.

- `Sources/MenuBarApp.swift`: menu, preferences, login item, diagnostics.
- `Sources/RecoveryController.swift`: Music notifications and supervised helper lifecycle.
- `Sources/AudioEngine.swift`: silent output and Now Playing publication.
- `Sources/main.swift`: app/diagnostic entry points and signal handling.
- `Resources/`: bundle metadata and source logo.
- `scripts/`: builds, deterministic icon design, signing, and release archives.

## Checks before a pull request

Run `python3 tests/test_cli.py` and `./scripts/test-routing.sh` (fake helper, no audio or real player control). On a Mac with an audio output, close the app and run `python3 tests/test_recovery.py`. For a release build, run `./scripts/build.sh --universal` and verify signatures with `codesign --verify --deep --strict build/Bluewake.app`.

Manually verify:

- Menu appears without a Dock icon or main window.
- Disable stops the helper; enable starts one helper; repeated toggling does not leak children.
- Recover Now replaces the helper and the fallback interval changes as selected.
- Fallback Off performs no periodic refresh, but Music/manual recovery works.
- Forwarding targets the last detected player, handles Automation/Accessibility denial, and never globally reposts a key. Verify Music, Spotify, QuickTime, and a browser separately; inspect the displayed target.
- Quit leaves neither the menu-bar process nor helper running.
- Recovery preference persists across relaunch.
- Launch at Login registers/unregisters on a permanently installed, appropriately signed app; test the next login too.
- Repeated Music pauses and QuickTime pauses with other audio playing over Bluetooth.
- Sleep/wake, disconnect/reconnect, output-device changes, and media-key behavior.

Do not describe a compiler/test pass as proof of headset compatibility. Report the headset model, connection type, macOS version, and exact reproduction steps. Copy Diagnostics deliberately omits song metadata.

## Scope

No telemetry, private Bluetooth commands, or privileged daemon. Only forward user media commands when the optional forwarding feature is enabled; never automatically resume Music as part of audio recovery. Preserve the documented behavior of stopping recovery and child cleanup. Music's distributed notification is undocumented; always retain a working fallback and clearly label device-specific findings.

Submit changes under the project's MIT license. Do not include build artifacts, local logs, signing credentials, or unrelated workspace files.
