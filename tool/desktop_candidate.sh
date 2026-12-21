#!/usr/bin/env bash
# Package the Release build from this checkout without installing or publishing it.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(awk '/^version:/{print $2}' pubspec.yaml)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[a-z]+\.[0-9]+)?\+[0-9]+$ ]]
release=${version%+*}
grep -Fq "const shizukuVersion = '$release';" lib/app/presentation/shizuku_licenses.dart
name="Cedarflake-Shizuku-v$release"
mkdir -p build/candidates
out=$(mktemp -d "$PWD/build/candidates/shizuku.XXXXXXXX")
stage="$out/package"
mkdir "$stage"

case "$(uname -s)" in
  MINGW*|MSYS*)
    PATH="$PATH:/c/Program Files/7-Zip"
    bundle=build/windows/x64/runner/Release
    app="$stage/Cedarflake-Shizuku"
    mkdir -p "$app"
    # Rebuilding in place can leave obsolete plugins in the runner directory.
    for file in cedarflake_shizuku.exe flutter_windows.dll mpv_audio_kit.dll \
        mpv_audio_kit_plugin.dll file_selector_windows_plugin.dll cnativeapi.dll \
        sqlite3.dll bass.dll bass_fx.dll dartjni.dll ShizukuUpdate.exe; do
      test -s "$bundle/$file"
      cp "$bundle/$file" "$app/"
    done
    # The release folder can still contain an earlier native build.
    cmp build/native_assets/windows/mpv_audio_kit.dll "$app/mpv_audio_kit.dll"
    mkdir -p "$app/data/licenses"
    cp -a "$bundle/data/"{app.so,icudtl.dat} "$app/data/"
    # Flutter reuses build/flutter_assets across build modes. A previous
    # debug run can leave a kernel with local source paths beside release assets.
    mkdir -p "$app/data/flutter_assets"
    cp -a "$bundle/data/flutter_assets/"{assets,fonts,packages,shaders,AssetManifest.bin,FontManifest.json,NativeAssetsManifest.json,NOTICES.Z} \
      "$app/data/flutter_assets/"
    cp -a "$bundle/data/licenses/bass_bpm" "$app/data/licenses/"
    test -s "$app/data/app.so"
    test -s "$app/data/icudtl.dat"
    assets="$app/data/flutter_assets"
    bass="$app/data/licenses/bass_bpm"
    notices="$app/data/licenses"
    platform=windows-x86_64
    ;;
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
Version: ${version/-/\~}
Architecture: amd64
Maintainer: Cedarflake
Section: sound
Priority: optional
Depends: libgtk-3-0t64 | libgtk-3-0, libstdc++6, libgl1, libxi6, libx11-6, libasound2t64 | libasound2, xdg-utils
Description: Shizuku local music player
EOF
    assets="$app/data/flutter_assets"
    notices="$stage/usr/share/doc/shizuku"
    platform=linux-x86_64
    ;;
  Darwin)
    bundle=build/macos/Build/Products/Release/Shizuku.app
    app="$stage/Shizuku.app"
    ditto "$bundle" "$app"
    plutil -lint "$app/Contents/Info.plist"
    lipo "$app/Contents/MacOS/Shizuku" -verify_arch arm64
    ln -s /Applications "$stage/Applications"
    assets="$app/Contents/Frameworks/App.framework/Resources/flutter_assets"
    notices="$stage/Licenses"
    platform=macos
    ;;
  *) echo "Build on Windows x64, Linux x64 or macOS Apple silicon." >&2; exit 1 ;;
esac

bass=${bass:-"$assets/third_party/bass_bpm/licenses"}
for license in bass bass_fx; do
  cmp "third_party/bass_bpm/licenses/$license.txt" "$bass/$license.txt"
done
test -s "$assets/assets/branding/shizuku.png"
# Flutter collects the root LICENSE for the in-app license page.
gzip -cd "$assets/NOTICES.Z" | grep -Fx 'cedarflake_shizuku' > /dev/null

# Keep the relative links in the offline agreement and security policy intact.
mkdir -p "$notices"
for document in LICENSE EULA.md SECURITY.md; do
  test -s "$document"
  cp "$document" "$notices/"
done

# The native release supplies per-platform texts, source URLs and build revisions.
archive="$out/licenses.zip"
grep -Fq "libmpvRelease = 'r29'" third_party/mpv_audio_kit/lib/src/internals/libmpv_release.dart
digest=ed0573fb2032a3823379e9e76767a12293d6bf4bd3d7b4de0237472c8001659e
curl -fsSL --retry 3 -o "$archive" https://github.com/ales-drnz/mpv_audio_kit/releases/download/libmpv-r29/licenses.zip
[[ $(openssl dgst -sha256 "$archive" | awk '{print $NF}') == "$digest" ]]
if [[ $platform == windows-x86_64 ]]; then
  mkdir -p "$notices/libmpv"
  (cd "$notices/libmpv" && 7z x "$archive" "$platform")
else
  unzip -q "$archive" "$platform/*" -d "$notices/libmpv"
fi
test -s "$notices/libmpv/$platform/THIRD_PARTY_LICENSES.txt"
cp third_party/mpv_audio_kit/LICENSE "$notices/mpv_audio_kit.txt"

case "$platform" in
  windows-x86_64)
    pwsh -NoProfile -File tool/windows/release_package.ps1 -Payload "$(cygpath -w "$app")" -AcceptWixBinaryEula
    artifact="$out/windows-public/$name-windows-x64.zip"
    7z t "$artifact"
    ;;
  linux-x86_64)
    artifact="$out/$name-linux-x64.deb"
    dpkg-deb --root-owner-group --build "$stage" "$artifact"
    dpkg-deb --extract "$artifact" "$out/check"
    test -x "$out/check/usr/bin/shizuku"
    cmp "$app/cedarflake_shizuku" "$out/check/usr/bin/shizuku"
    ;;
  macos)
    artifact="$out/$name-macos-arm64.dmg"
    hdiutil create -quiet -volname Shizuku -srcfolder "$stage" -format UDZO "$artifact"
    hdiutil verify "$artifact"
    ;;
esac
echo "$artifact"
