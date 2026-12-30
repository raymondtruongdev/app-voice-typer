#!/bin/sh
# Build app rồi đóng gói thành macos/build/VoiceTyper-<phiên bản>-macOS-AppleSilicon.dmg (chip M1 trở lên).
set -eu
cd "$(dirname "$0")"
./build.sh
VERSION=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
DMG="build/VoiceTyper-$VERSION-macOS-AppleSilicon.dmg"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
ditto build/VoiceTyper.app "$TMP/VoiceTyper.app"
ln -s /Applications "$TMP/Applications"
cp ../LICENSE "$TMP/LICENSE.txt"   # GPL yêu cầu kèm giấy phép
hdiutil create -volname "VoiceTyper $VERSION" -srcfolder "$TMP" -format UDZO -ov "$DMG" >/dev/null
echo "Xong: macos/$DMG"
