# VoiceTyper

App thanh menu cho macOS: bấm `⌃V` (đổi được trong Cài đặt), nói tiếng Việt, bấm lại để chữ được điền vào ô đang gõ (không có ô nhập thì chép vào clipboard). `Esc` để huỷ. Nhận giọng nói bằng [tinyasr](https://github.com/dkaraush/tinyasr), chạy trên máy.

## Cấu trúc

- `macos/`: app macOS (Swift)
- `vendor/tinyasr`, `models/`: thư viện nhận giọng nói và model, dùng chung cho các nền tảng (không nằm trong git)

## Build (macOS)

Cần Command Line Tools và Rust (`brew install rust`). Mã tinyasr đặt ở `vendor/tinyasr`, model đã giải nén (`vi.tzf`, `silero_vad.onnx`, `tinypar.tpar`) đặt ở `models/`.

```sh
cd macos
./setup-signing.sh   # một lần duy nhất
./build.sh
open build/VoiceTyper.app
```

Lần đầu cấp quyền **Microphone** và **Accessibility** (trên macOS 27 nằm trong *System Settings → Privacy & Security → Device Control and Data Access*). `setup-signing.sh` tạo chứng chỉ ký riêng để quyền được giữ qua các lần build.

Log nhận biết ô nhập (không chứa nội dung nói): `~/Library/Logs/VoiceTyper.log`.

## Giấy phép

GPL-3.0-or-later (theo tinyasr).
