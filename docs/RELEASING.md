# Release guide

Repository: https://github.com/zzzz-26/Bluewake. CI can build and attach release assets automatically; no Apple Developer identity or notarization account is configured by this workflow.

## Local candidate

1. Update `VERSION`, `CHANGELOG.md`, and the integer `CFBundleVersion` in `Resources/Info.plist` for each distributed build.
2. Close Bluewake before rebuilding the running app bundle.
3. Run the CLI and live recovery tests; complete the relevant UI/hardware checks in `CONTRIBUTING.md`.
4. Run `./scripts/package.sh`.

Artifacts in `dist/`:

- `Bluewake-VERSION-universal.zip`: Apple silicon + Intel app, signed ad hoc unless an identity is supplied.
- `Bluewake-VERSION-source.zip`: allowlisted source files, docs, and workflow files.
- `Bluewake-VERSION-SHA256SUMS.txt`: SHA-256 checksums of both archives.

The script builds the nested helper and signs it before the outer app. Do not substitute `codesign --deep` for explicit signing; `--deep` is used only for verification.

## Developer ID signing and notarization

For a normal public binary distribution, use a **Developer ID Application** certificate and Apple's notarization service. The local candidate is not notarized. See Apple's [notarization requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

Store credentials in Keychain using `xcrun notarytool store-credentials` outside this repository. Then run:

```sh
BLUEWAKE_SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)' \
BLUEWAKE_NOTARY_PROFILE='your-keychain-profile' \
./scripts/package.sh
```

This explicitly requests signing, uploads the app archive to Apple, waits for a result, staples the ticket, and repackages the app. These operations need network access and your credentials. Signing identity/profile names are inputs, not secrets stored in source. Never commit certificates, passwords, or API keys.

Verify the final artifact:

```sh
codesign --verify --deep --strict build/Bluewake.app
xcrun stapler validate build/Bluewake.app
spctl --assess --type execute --verbose build/Bluewake.app
```

Test the downloaded/notarized artifact on a clean Mac and verify Launch at Login after placing it in Applications. Intel is cross-compiled locally; do not mark Intel runtime support tested without an Intel run. The app targets macOS 13, but minimum-version runtime testing also remains necessary.

## Automatic GitHub releases

Commit and push the workflow changes before creating the next tag. The tagged commit must include this workflow.

Supported tags are numeric two- or three-component versions, optionally prefixed with `v`: `1.1`, `v1.1`, `1.1.0`, or `v1.1.0`. Suffixes such as `-beta` are rejected because the same version is used in the macOS bundle; use GitHub's prerelease checkbox with a numeric tag instead.

Either:

- Push a new version tag, for example `git tag v1.1.0` followed by `git push origin v1.1.0`. CI creates or updates the matching release after validation succeeds.
- Publish a release through GitHub's Releases UI. The `release: published` event builds its exact tag and adds the assets to that release, including releases marked as prereleases. Draft releases do not start this build until published.

For tagged runs, CI writes the numeric tag version into `VERSION` in its temporary checkout. It does not commit that change. This keeps app metadata, source archive, ZIP names, and checksum names aligned even if the checked-in `VERSION` is older. The original tag name (including `v`) identifies the GitHub release.

Each successful release run attaches:

- `Bluewake-VERSION-universal.zip` (arm64 + x86_64)
- `Bluewake-VERSION-source.zip`
- `Bluewake-VERSION-SHA256SUMS.txt`

Assets come from `dist/`. Missing files fail the job, and reruns replace matching assets. Runs for the same tag are serialized. GitHub's normal token recursion protection prevents a release created by the workflow token from starting another release workflow; if a user-generated tag push and release publication both trigger builds, uploads remain idempotent.

Branch pushes and pull requests build and test without publishing a release. Manual runs on a branch also build only; a manual run selected on a tag can retry that tag's release. Build artifacts are available from the Actions run in all cases. The build job has read-only repository access; only the release upload job receives `contents: write`. No personal access token is required.

CI binaries are ad-hoc signed, **not notarized**. See the signing section above for a notarized distribution. A full hosted release run must be verified after pushing these changes; local tests do not exercise GitHub's release-upload API.
