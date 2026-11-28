# Security

Bluewake does not use the network, record audio, request microphone access, or require administrator privileges. Recovery launches only its bundled audio helper and manages that child process. Optional media-control forwarding reads output-process metadata and can send Apple Events to Music/Spotify/QuickTime or targeted media-key events to another detected app, subject to macOS permissions. It never records audio or globally reposts media keys.

Please use the repository's private vulnerability reporting feature if enabled. If it is unavailable, open a minimal issue asking for a private contact method without publishing exploit details or personal data. This source preparation does not create a hosted repository or promise a response SLA.

Do not attach signing credentials, private audio, or full system logs to reports. “Copy Diagnostics” is designed to provide a limited local status summary. Inspect any attachment before sharing it.

Report ordinary headset compatibility problems through the bug-report template. Gatekeeper warnings on the ad-hoc signed development candidate are a distribution limitation, not evidence that notarization has occurred.
