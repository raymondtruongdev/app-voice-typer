# VoiceTyper

App thanh menu cho macOS: bấm `F10` (đổi được trong Cài đặt), nói tiếng Việt, Anh hoặc Trung, bấm lại để chữ được điền vào ô đang gõ (không có ô nhập thì chép vào clipboard). `Esc` để huỷ. Nhận giọng nói bằng [tinyasr](https://github.com/dkaraush/tinyasr), chạy trên máy.

## Sử dụng

- **Model nhận dạng giọng nói:** Tiếng Việt, English hoặc 中文 (giản thể), chọn trong menu 🎙 hoặc nút ở góc popup. Đổi khi đang nói thì cả đoạn đang nói được nhận lại bằng ngôn ngữ mới; muốn trộn nhiều thứ tiếng thì tạm dừng, đổi rồi nói tiếp.
- **Tạm dừng để sửa:** khi đang nói, bấm `F9` (đổi được). Popup thành ô sửa chữ; bấm `F9` lần nữa để nói tiếp, chữ mới nối vào cuối phần đã sửa. Bấm phím bật / dừng để điền luôn.
- **Thời gian tắt popup:** chọn trong menu 🎙, từ tắt ngay đến 30 giây sau khi xong.
- **Ngôn ngữ giao diện:** tiếng Việt hoặc English, chọn trong menu 🎙 → Giao diện (Interface). Lần đầu theo ngôn ngữ của macOS.

## Cấu trúc

- `macos/`: app macOS (Swift)
- `vendor/tinyasr`, `models/`: thư viện nhận giọng nói và model, dùng chung cho các nền tảng (không nằm trong git)

## Tải tinyasr và model

Mã tinyasr và model là của tác giả khác nên không nằm trong repo này. Trên máy mới, chạy một lần ở thư mục gốc của repo, trước khi build (trên Windows dùng Git Bash).

| Thành phần | Nguồn | Phiên bản |
| --- | --- | --- |
| tinyasr 0.1.0 | [dkaraush/tinyasr](https://github.com/dkaraush/tinyasr) | commit `8bdecc4` |
| Model | [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR/tree/fd84d0d9d53869464859e521b7e783ddae89f056/models) (Hugging Face) | revision `fd84d0d` |

```sh
# tinyasr: chỉ lấy các file cần để build (khoảng 2 MB), không tải cả repo
REV=8bdecc4d2bdd3eb53f3c7961372f8b102ea86dd0
git init vendor/tinyasr
git -C vendor/tinyasr remote add origin https://github.com/dkaraush/tinyasr.git
git -C vendor/tinyasr sparse-checkout set src include
git -C vendor/tinyasr fetch --depth 1 --filter=blob:none origin $REV
git -C vendor/tinyasr checkout $REV

# model
mkdir -p models
BASE=https://huggingface.co/TelegramMessenger/TinyASR/resolve/fd84d0d9d53869464859e521b7e783ddae89f056/models
for f in vi.tzf en-ru-uk.tzf zh.tzf silero_vad.onnx tinypar.tpar; do
  curl -fL "$BASE/$f.gz" | gunzip > "models/$f"
done
```

SHA-256 sau khi giải nén (kiểm tra bằng `shasum -a 256 models/*`):

```
78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69  models/en-ru-uk.tzf
f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31  models/silero_vad.onnx
0a1d94dd4580a67ba3a38946ff66681e2640bf02e411604410a12b6103896ac9  models/tinypar.tpar
6c4f2ad58ad6444bae8c636c98d0ed6ef8305f266bac5769d948dcb366ade31f  models/vi.tzf
77e634e6b16298862169df056b9f279dc9d4fd13f982eccc4f690c86a35e1bdd  models/zh.tzf
```

## Build (macOS)

Cần Command Line Tools và Rust (`brew install rust`), cùng tinyasr và model đã tải ở bước trên.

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
