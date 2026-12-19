#!/bin/sh
set -eu

cd "$(dirname "$0")"
app="$PWD/build/GazeMirror.app"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources"
cp Info.plist "$app/Contents/Info.plist"
cp LICENSE THIRD-PARTY-NOTICES "$resources/"
arch="$(uname -m)"
xcrun swiftc -O -target "$arch-apple-macosx14.0" \
    Sources/GazeMirror/*.swift -o "$app/Contents/MacOS/GazeMirror"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
