#!/bin/bash
# Makes "build/Lyridoodle.app" for this Mac. With --dist, it runs on every Mac, and the disk image for a release is made as well.
# It is signed ad hoc unless SIGN_IDENTITY names a certificate. If dmgbuild is installed, the disk image gets a nice window.
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/Lyridoodle.app"
mode="${1:-}"
if [[ -n "${NOTARY_PROFILE:-}" && ( -z "${SIGN_IDENTITY:-}" || "$SIGN_IDENTITY" == "-" || "$mode" != --dist ) ]]; then
    echo "Notarization requires --dist and a Developer ID signing identity." >&2
    exit 1
fi
if [[ "$mode" == --dist ]]; then archs=(arm64 x86_64); else archs=("$(uname -m)"); fi

compile() { swift build -c release --product Lyridoodle --triple "$1-apple-macosx14.0" --scratch-path ".build/$1" "${@:2}"; }
running=()
for arch in "${archs[@]}"; do compile "$arch" & running+=($!); done
for one in "${running[@]}"; do wait "$one"; done
programs=()
for arch in "${archs[@]}"; do programs+=("$(compile "$arch" --show-bin-path)/Lyridoodle"); done

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
lipo -create -output "$app/Contents/MacOS/Lyridoodle" "${programs[@]}"
strip -x "$app/Contents/MacOS/Lyridoodle"
cp -R App/Fonts App/Lyridoodle.icns LICENSE "$app/Contents/Resources/"
cp App/Info.plist "$app/Contents/"
for key in CFBundleShortVersionString CFBundleVersion; do plutil -replace "$key" -string "$(cat VERSION)" "$app/Contents/Info.plist"; done
codesign --force --options runtime --entitlements App/Lyridoodle.entitlements --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
echo "$app $(cat VERSION) for $(lipo -archs "$app/Contents/MacOS/Lyridoodle")"
[[ "$mode" == --dist ]] || exit 0

image="build/Lyridoodle.dmg"
rm -f "$image"
if command -v dmgbuild > /dev/null; then
    dmgbuild -s App/dmg.py Lyridoodle "$image"
else
    folder="$(mktemp -d)"
    cp -R "$app" "$folder/"
    ln -s /Applications "$folder/Applications"
    hdiutil create -quiet -volname Lyridoodle -srcfolder "$folder" -format UDZO "$image"
    rm -rf "$folder"
fi
if [[ -n "${SIGN_IDENTITY:-}" && "$SIGN_IDENTITY" != "-" ]]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$image"
    codesign --verify --strict "$image"
fi
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$image" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$image"
    xcrun stapler validate "$image"
    spctl --assess --type open --context context:primary-signature "$image"
fi
(cd build && shasum -a 256 Lyridoodle.dmg | tee Lyridoodle.dmg.sha256)
