# Release guide

The project is prepared for publication as an independent repository. No hosted repository, release, Apple Developer identity, or notarization account is assumed.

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

## Publishing

Create the repository from this folder, enable issues and private vulnerability reporting if desired, and push reviewed source. Do not publish the parent playground or the legacy prototype. Tag the reviewed commit `vVERSION`, attach the verified artifacts and checksums, and use the changelog as the release description. Mark the initial version as a prerelease until the validation matrix is satisfactory.

CI builds and uploads development artifacts only. It does not have signing secrets or publish releases. Do not describe a CI archive as notarized.
