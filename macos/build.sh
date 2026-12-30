#!/bin/sh
# Build thư viện, app và đóng gói thành macos/build/VoiceTyper.app
set -eu
cd "$(dirname "$0")"
(cd ../vendor/tinyasr && cargo build --release --features c-api)
swift build -c release
APP=build/VoiceTyper.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/VoiceTyper "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp ../models/vi.tzf ../models/en-ru-uk.tzf ../models/zh.tzf ../models/silero_vad.onnx ../models/tinypar.tpar "$APP/Contents/Resources/"
# Ký bằng chứng chỉ riêng (setup-signing.sh) để quyền không mất sau mỗi lần build; chưa có thì ký ad-hoc
ID=$(security find-certificate -c "VoiceTyper Local Signing" -Z 2>/dev/null | awk '/SHA-1/ {print $3}')
[ -n "$ID" ] || echo "Cảnh báo: chưa chạy ./setup-signing.sh, ký ad-hoc"
codesign --force --sign "${ID:--}" "$APP"
echo "Xong: macos/$APP"
