// VoiceTyper: bấm phím tắt (mặc định ⌃V) để nói, bấm lại để điền chữ vào con trỏ, Esc để huỷ.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import AVFoundation
import Carbon.HIToolbox

final class App: NSObject, NSApplicationDelegate {
    private enum State { case loading, idle, recording, processing }
    private var state = State.loading
    private let queue = DispatchQueue(label: "asr", qos: .userInteractive)
    private var transcriber: Transcriber?
    private let microphone = Microphone()
    private let popup = Popup()
    private var toggle: HotKey?
    private var escape: HotKey?
    private var item: NSStatusItem!
    private var pcm: [Float] = []
    private var lastText = ""
    private var shortcut = Shortcut.load()
    private var menuToggle: NSMenuItem!
    private lazy var settings = SettingsWindow(
        current: { [unowned self] in shortcut },
        suspend: { [unowned self] in toggle = nil },
        apply: { [unowned self] in register($0) })
    private var listeningHint: String { "● Đang nghe — \(shortcut.label) để xong, Esc để huỷ" }
    private var recordingID = 0
    private let maxSamples = 16000 * 60 * 5 // tự dừng sau 5 phút

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "🎙…"
        let menu = NSMenu()
        menuToggle = menu.addItem(withTitle: "Bật / dừng nghe", action: #selector(toggleRecording), keyEquivalent: "")
        menuToggle.target = self
        menu.addItem(withTitle: "Cài đặt…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Chép lại lần cuối", action: #selector(copyLast), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Thoát", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu

        // Xin quyền Accessibility (để dán vào ô đang gõ)
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)

        if !register(shortcut) {
            popup.show("Không đăng ký được \(shortcut.label)", "Chọn phím khác trong menu 🎙 → Cài đặt.")
            popup.hide(after: 4)
        }

        queue.async {
            do {
                let t = try Transcriber(directory: Bundle.main.resourceURL!)
                DispatchQueue.main.async { self.transcriber = t; self.state = .idle; self.item.button?.title = "🎙" }
            } catch {
                DispatchQueue.main.async { self.popup.show("Không nạp được model", error.localizedDescription) }
            }
        }
    }

    /// Đăng ký phím tắt mới; không được thì giữ phím cũ.
    private func register(_ new: Shortcut) -> Bool {
        toggle = nil
        let make = { (s: Shortcut) in HotKey(key: s.key, modifiers: s.modifiers) { [weak self] in self?.toggleRecording() } }
        if let hotKey = make(new) {
            toggle = hotKey
            shortcut = new
            new.save()
            menuToggle.title = "Bật / dừng nghe (\(new.label))"
            return true
        }
        toggle = make(shortcut)
        return false
    }

    @objc private func openSettings() { settings.show() }

    /// Mở lại app (khi đang chạy) thì hiện cửa sổ cài đặt, phòng khi biểu tượng bị che trên thanh menu.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show()
        return false
    }

    @objc private func toggleRecording() {
        switch state {
        case .idle: start()
        case .recording: finish()
        case .loading, .processing: break
        }
    }

    @objc private func copyLast() {
        guard !lastText.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lastText, forType: .string)
    }

    private func start() {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async {
                guard granted else {
                    self.popup.show("Chưa có quyền micro", "System Settings → Privacy & Security → Microphone")
                    self.popup.hide(after: 4)
                    return
                }
                self.record()
            }
        }
    }

    private func record() {
        guard state == .idle, let transcriber else { return }
        Inserter.prepare()
        recordingID += 1
        let id = recordingID
        do {
            try queue.sync { pcm = []; try transcriber.start() }
            try microphone.start { [weak self] chunk in
                self?.queue.async {
                    guard let self, id == self.recordingID, self.pcm.count < self.maxSamples else { return }
                    self.pcm += chunk
                    let text = transcriber.push(chunk)
                    let full = self.pcm.count >= self.maxSamples
                    DispatchQueue.main.async {
                        guard self.state == .recording, id == self.recordingID else { return }
                        self.popup.show(self.listeningHint, text)
                        if full { self.finish() }
                    }
                }
            }
        } catch {
            microphone.stop()
            popup.show("Lỗi", error.localizedDescription)
            popup.hide(after: 4)
            return
        }
        state = .recording
        item.button?.title = "🔴"
        escape = HotKey(key: kVK_Escape, modifiers: 0) { [weak self] in self?.cancel() }
        popup.show(listeningHint)
    }

    private func stopCapture() {
        microphone.stop()
        escape = nil
        item.button?.title = "🎙"
    }

    private func cancel() {
        guard state == .recording, let transcriber else { return }
        stopCapture()
        recordingID += 1
        state = .idle
        queue.async { transcriber.cancel(); self.pcm = [] }
        popup.hide()
    }

    private func finish() {
        guard state == .recording, let transcriber else { return }
        stopCapture()
        state = .processing
        popup.show("Đang xử lý…")
        queue.async {
            transcriber.cancel()
            let result = Result { try transcriber.transcribe(self.pcm) }
            self.pcm = []
            DispatchQueue.main.async {
                self.state = .idle
                switch result {
                case .success(let text) where text.isEmpty:
                    self.popup.show("Không nghe thấy tiếng nói")
                case .success(let text):
                    self.lastText = text
                    switch Inserter.deliver(text) {
                    case .pasted: self.popup.show("✓ Đã điền", text)
                    case .pastedAndCopied: self.popup.show("✓ Đã dán (chữ vẫn còn trong clipboard)", text)
                    case .copied:
                        let why = AXIsProcessTrusted() ? "📋 Đã chép, bấm ⌘V để dán"
                            : "⚠️ Chưa có quyền dán (Device Control and Data Access / Accessibility). Bấm ⌘V."
                        self.popup.show(why, text)
                    }
                case .failure(let error):
                    self.popup.show("Lỗi", error.localizedDescription)
                }
                self.popup.hide(after: 2.5)
            }
        }
    }
}

/// Đọc file WAV/âm thanh bất kỳ (chế độ kiểm thử: VoiceTyper --file a.wav <thư mục model>)
func readAudio(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    guard file.processingFormat.sampleRate == 16000, file.processingFormat.channelCount == 1,
          let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
    else { throw ASRError(errorDescription: "Cần file 16 kHz mono") }
    try file.read(into: buffer)
    return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

@main
enum Main {
    static func main() throws {
        let args = CommandLine.arguments
        if args.count == 4, args[1] == "--file" {
            let transcriber = try Transcriber(directory: URL(fileURLWithPath: args[3]))
            let pcm = try readAudio(URL(fileURLWithPath: args[2]))
            try transcriber.start()
            var live = ""
            for i in stride(from: 0, to: pcm.count, by: 640) { live = transcriber.push(Array(pcm[i..<min(i + 640, pcm.count)])) }
            transcriber.cancel()
            print("trực tiếp:", live)
            print("cả đoạn:  ", try transcriber.transcribe(pcm))
            return
        }
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
