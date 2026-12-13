#!/bin/bash
# Run locally. No publishing or notarization. Default to local ad hoc signing.
set -euo pipefail
cd "$(dirname "$0")"
OUT="${RELEASE_OUT:-$PWD/build/gaze}"
mkdir -p "$OUT"
RES=Textream/Resources/Privacy-and-Licenses.txt
{
  cat ../PRIVACY.txt
  printf '\nTextream Gaze · An independent modification of https://github.com/f/textream\nOriginal idea by Semih Kışlar. Fork changes by Aniket-pd under MIT.\nNo endorsement by the original author or Apple is implied.\n\n'
  cat ../LICENSE
  printf '\nBundled transcription library and components\n'
  cat Textream/Resources/TranscribeCpp-Licenses.txt
  printf '\nOpenDyslexic 3\n'
  cat Textream/Fonts/OpenDyslexic-OFL.txt
  printf '\nSparkle updater\n'
  cat Textream/Resources/Sparkle-License.txt
} > "$RES"
xcodebuild -project Textream.xcodeproj -scheme Textream -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$PWD/build/DerivedData" \
  'ARCHS=arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO -quiet build
STAGE=$(mktemp -d "$OUT/stage.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Textream Gaze.app"
ditto "build/DerivedData/Build/Products/Release/Textream Gaze.app" "$APP"
cmp "$RES" "$APP/Contents/Resources/Privacy-and-Licenses.txt"
lipo "$APP/Contents/MacOS/Textream Gaze" -verify_arch arm64 x86_64
ID="${SIGN_ID:--}"
TIME=--timestamp=none
if [[ "$ID" != "-" ]]; then TIME=--timestamp; fi
FRAMEWORK="$APP/Contents/Frameworks/CTranscribe.framework"
lipo "$FRAMEWORK/CTranscribe" -verify_arch arm64 x86_64
codesign --force --options runtime "$TIME" --sign "$ID" "$FRAMEWORK"
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
lipo "$SPARKLE/Sparkle" -verify_arch arm64 x86_64
for part in XPCServices/Downloader.xpc XPCServices/Installer.xpc Autoupdate Updater.app; do
  codesign --force --options runtime "$TIME" --sign "$ID" "$SPARKLE/Versions/B/$part"
done
codesign --force --options runtime "$TIME" --sign "$ID" "$SPARKLE"
codesign --force --options runtime "$TIME" --entitlements Textream/Textream-DeveloperID.entitlements --sign "$ID" "$APP"
codesign --verify --deep --strict "$APP"
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/Read Me"
cp "$RES" "$STAGE/Read Me/"
cp ../LICENSE "$STAGE/Read Me/LICENSE.txt"
printf 'Drag Textream Gaze into Applications and eject this disk.\nOpen Textream Gaze from Applications. Choose Classic to try the sample without sensors.\nReopen the guide from Help > Quick Start. Press Esc to stop playback.\n' > "$STAGE/Read Me/Start Here.txt"
DMG="$OUT/Textream-Gaze.dmg"
hdiutil create -quiet -ov -srcfolder "$STAGE" -volname "Textream Gaze" -format UDZO -fs HFS+ "$DMG"
if [[ "$ID" != "-" ]]; then codesign --force --sign "$ID" --timestamp "$DMG"; fi
hdiutil verify -quiet "$DMG"
(cd "$OUT" && shasum -a 256 Textream-Gaze.dmg > SHA256SUMS.txt)
echo "$DMG"
