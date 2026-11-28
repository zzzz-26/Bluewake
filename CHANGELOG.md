# Changelog

## Unreleased

- Added the project GitHub link and a View on GitHub button to About Bluewake.
- Added Fallback Interval → Off and `--interval 0`, retaining Music/manual recovery and failed-helper retries.
- Added opt-in media-control forwarding with Core Audio output-process tracking on macOS 14.2+ and Music/Spotify notification detection on older systems.
- Added explicit Music/Spotify/QuickTime command mappings, targeted media-key attempts for other apps, permission/error status, and diagnostics.
- Added private helper command transport, routing tests, and Automation entitlement/usage text for signed builds.

## 0.1.0 — Initial release candidate

- Native menu-bar app with an original waveform icon.
- Enable/disable, manual recovery, interval selection, and Quit controls.
- Optional macOS Launch at Login and remembered preferences.
- Silent audio helper with Now Playing publication.
- Music pause/stop recovery and a five-second default fallback.
- Supervised helper cleanup, parent-death detection, and local diagnostics.
- Universal app build, MIT license, CI checks, and optional Developer ID/notarization packaging.

The underlying recovery approach was confirmed by one user with a SteelSeries Arctis Nova Pro Wireless connected over Bluetooth. This first release does not establish broad device compatibility. Developer ID signing and notarization require maintainer credentials and are not included in the locally generated candidate.
