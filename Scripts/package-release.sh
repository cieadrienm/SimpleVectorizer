#!/bin/bash
# Builds SimpleVectorizer.app in release mode, packages build/SimpleVectorizer-<version>.zip,
# computes its SHA-256 checksum, and prints the JSON manifest snippet for SimpleUpdater.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_PATH="$(NOTARIZE="${NOTARIZE:-1}" ./Scripts/bundle.sh release | tail -1)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PATH/Contents/Info.plist")"
ZIP_PATH="build/SimpleVectorizer-${VERSION}.zip"

rm -f "$ZIP_PATH"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"
SHA256="$(shasum -a 256 "$ZIP_PATH" | awk '{print $1}')"

cat <<EOF
=== Packaged Release ===
Archive: $ZIP_PATH
Version: $VERSION (build $BUILD)
SHA-256: $SHA256

JSON manifest snippet:
{
  "net.cieadrienm.simplevectorizer": {
    "version": "$VERSION",
    "build": $BUILD,
    "url": "https://github.com/cieadrienm/SimpleVectorizer/releases/download/v$VERSION/SimpleVectorizer-$VERSION.zip",
    "sha256": "$SHA256",
    "notes_fr": "Mise à jour SimpleVectorizer v$VERSION",
    "notes_en": "SimpleVectorizer v$VERSION update"
  }
}
EOF
