#!/bin/bash
set -euo pipefail
cd -P "$(dirname "$0")"

plutil -lint Tools/Info.plist
deployment="$(plutil -extract LSMinimumSystemVersion raw -o - Tools/Info.plist)"
identifier="$(plutil -extract CFBundleIdentifier raw -o - Tools/Info.plist)"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
mkdir -p build dist
stage="$(mktemp -d "$PWD/build/.CastType.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT

# Build a clean bundle so stale resources cannot enter the signed archive.
app="$stage/CastType.app"
binary="$app/Contents/MacOS/CastType"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Tools/Info.plist "$app/Contents/Info.plist"
xcrun --sdk macosx swift Tools/Icon.swift
/usr/bin/iconutil -c icns build/CastType.iconset -o build/CastType.icns
cp build/CastType.icns "$app/Contents/Resources/"

architectures=(arm64 x86_64)
slices=()
for arch in "${architectures[@]}"; do
    slice="$stage/CastType-$arch"
    xcrun --sdk macosx swiftc -swift-version 5 -O -module-name CastType \
        -sdk "$sdk" -target "$arch-apple-macosx$deployment" \
        Sources/*.swift -o "$slice"
    slices+=("$slice")
done
xcrun lipo -create "${slices[@]}" -output "$binary"
found="$(xcrun lipo -archs "$binary")"
for arch in "${architectures[@]}"; do
    [[ " $found " == *" $arch "* ]] || { echo "Missing: $arch ($found)" >&2; exit 1; }
done

# Sign after combining both slices and keep only the app in the ZIP.
codesign --force --sign - --options runtime --timestamp=none --identifier "$identifier" "$app"
codesign --verify --strict --all-architectures "$app"
# Omit ZIP extra fields, including the build machine's UID and GID.
(cd "$stage" && /usr/bin/zip -X -q -r CastType.zip CastType.app)

# Replace just the generated artifacts after a successful build.
if [[ -e build/CastType.app || -L build/CastType.app ]]; then
    mv build/CastType.app "$stage/previous.app"
fi
mv "$app" build/CastType.app
mv -f "$stage/CastType.zip" dist/CastType.zip
printf 'Built %s\n' "$PWD/build/CastType.app" "$PWD/dist/CastType.zip"
