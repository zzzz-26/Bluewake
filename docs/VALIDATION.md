# Validation record

## Established behavior

The original recovery mechanism was user-tested on a SteelSeries Arctis Nova Pro Wireless connected to a Mac over Bluetooth. Silence alone and a quiet tone failed. Restarting the silent Now Playing helper restored audio without resuming Music. The user reported the resulting automatic recovery worked perfectly in their setup.

This supports the workaround, not a confirmed diagnosis of headset power management. Control Center could still display Music as playing while the headset was silent.

## Release candidate checks

The menu-bar release adds controls and packaging around that mechanism. Completed locally:

- Universal compilation: `arm64` and `x86_64`, targeting macOS 13.
- Three headless test groups passed: help output; invalid/conflicting arguments rejected without starting audio; bundle/version/helper identity and signature validation.
- Nested helper and outer app pass `codesign --verify --deep --strict` using ad-hoc signatures.
- Generated app icon visually inspected.

The prototype's live recovery/cleanup tests passed previously. The release candidate's expanded live test, including parent-death cleanup, was prepared but **not run** because the requested live-audio test was declined. Menu-bar interaction, relaunch preferences, and the candidate's headset behavior have not been interactively verified. The existing prototype was not stopped or replaced during preparation.

These checks do not establish that every media app or headset works.

Not yet independently validated: Intel runtime, macOS 13 runtime, long-duration battery impact, all sleep/wake and output-switch cases, signed/notarized installation on a clean Mac, and Launch at Login across an actual login. No public release has been published by this preparation.
