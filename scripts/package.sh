#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh --universal
version="$(tr -d '\n' < VERSION)"
mkdir -p dist
archive="$PWD/dist/Bluewake-$version-universal.zip"
ditto -c -k --sequesterRsrc --keepParent build/Bluewake.app "$archive"
if [[ -n "${BLUEWAKE_NOTARY_PROFILE:-}" ]]; then
    if [[ -z "${BLUEWAKE_SIGN_IDENTITY:-}" || "$BLUEWAKE_SIGN_IDENTITY" == '-' ]]; then
        echo 'Notarization requires BLUEWAKE_SIGN_IDENTITY (Developer ID).' >&2; exit 2
    fi
    xcrun notarytool submit "$archive" --keychain-profile "$BLUEWAKE_NOTARY_PROFILE" --wait
    xcrun stapler staple build/Bluewake.app
    xcrun stapler validate build/Bluewake.app
    ditto -c -k --sequesterRsrc --keepParent build/Bluewake.app "$archive"
fi
python3 scripts/source_archive.py
(cd dist && shasum -a 256 "Bluewake-$version-universal.zip" "Bluewake-$version-source.zip" > "Bluewake-$version-SHA256SUMS.txt")
echo "Release files: $PWD/dist"
