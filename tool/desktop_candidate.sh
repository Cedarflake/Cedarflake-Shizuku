#!/usr/bin/env bash
# Build an internal test candidate in a new directory. Never install or publish it.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(awk '/^version:/{print $2}' pubspec.yaml)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$ ]]
mkdir -p build/candidates
out=$(mktemp -d "$PWD/build/candidates/shizuku.XXXXXXXX")
stage="$out/package"
mkdir "$stage"

case "$(uname -s)" in
  Linux)
    [[ $(uname -m) == x86_64 ]]
    bundle=build/linux/x64/release/bundle
    app="$stage/usr/lib/shizuku"
    mkdir -p "$stage"/{DEBIAN,usr/{bin,lib,share/{applications,pixmaps}}}
    cp -a "$bundle" "$app"
    test -x "$app/cedarflake_shizuku"
    ln -s ../lib/shizuku/cedarflake_shizuku "$stage/usr/bin/shizuku"
    install -m 644 assets/branding/shizuku.png "$stage/usr/share/pixmaps/dev.cedarflake.shizuku.png"
    install -m 644 linux/dev.cedarflake.shizuku.desktop "$stage/usr/share/applications/"
    cat > "$stage/DEBIAN/control" <<EOF
Package: shizuku
Version: $version
Architecture: amd64
Maintainer: Cedarflake
Section: sound
Priority: optional
Depends: libgtk-3-0t64 | libgtk-3-0, libstdc++6, libgl1, libxi6, libx11-6, libasound2t64 | libasound2, xdg-utils
Description: Shizuku local music player
EOF
    assets="$app/data/flutter_assets"
    ;;
  Darwin)
    bundle=build/macos/Build/Products/Release/Shizuku.app
    app="$stage/Shizuku.app"
    ditto "$bundle" "$app"
    plutil -lint "$app/Contents/Info.plist"
    lipo -verify_arch arm64 "$app/Contents/MacOS/Shizuku"
    ln -s /Applications "$stage/Applications"
    assets="$app/Contents/Frameworks/App.framework/Resources/flutter_assets"
    ;;
  *) echo "Build on Linux x64 or macOS Apple silicon." >&2; exit 1 ;;
esac

for license in bass bass_fx; do
  cmp "third_party/bass_bpm/licenses/$license.txt" "$assets/third_party/bass_bpm/licenses/$license.txt"
done
test -s "$assets/assets/branding/shizuku.png"
test -s "$assets/NOTICES.Z"

if [[ $(uname -s) == Linux ]]; then
  artifact="$out/shizuku_${version}_amd64.deb"
  dpkg-deb --root-owner-group --build "$stage" "$artifact"
  dpkg-deb --extract "$artifact" "$out/check"
  test -x "$out/check/usr/bin/shizuku"
  cmp "$app/cedarflake_shizuku" "$out/check/usr/bin/shizuku"
else
  artifact="$out/Shizuku-$version.dmg"
  hdiutil create -quiet -volname Shizuku -srcfolder "$stage" -format UDZO "$artifact"
  hdiutil verify "$artifact"
fi
echo "$artifact"
