// VoiceTyper: bấm phím tắt (mặc định F10) để nói, bấm lại để điền chữ vào con trỏ, F9 tạm dừng để sửa, Esc để huỷ.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import AVFoundation
import Carbon.HIToolbox

final class App: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private enum State { case loading, idle, recording, paused, processing }
    private var state = State.loading
    private let queue = DispatchQueue(label: "asr", qos: .userInteractive)
    private var transcriber: Transcriber?
    private let microphone = Microphone()
    private let popup = Popup()
    private var toggle: HotKey?
    private var pause: HotKey?
    private var escape: HotKey?
    private var item: NSStatusItem!
    private var pcm: [Float] = []
    private var draft = "" // chữ của các đoạn trước lần tạm dừng, gồm cả phần người dùng đã sửa
    private var lastText = ""
    private var shortcuts: [Shortcut.Role: Shortcut] = [.toggle: .load(.toggle), .pause: .load(.pause)]
    private var menuToggle: NSMenuItem!
    private var menuPause: NSMenuItem!
    private let delayMenu = HideDelay.menu()
    private lazy var settings = SettingsWindow(
        current: { [unowned self] in shortcuts[$0]! },
        suspend: { [unowned self] in toggle = nil; pause = nil },
        apply: { [unowned self] in change($0, to: $1) },
        languageChanged: { [unowned self] in buildMenu(); bindKeys() })
    private var toggleLabel: String { shortcuts[.toggle]!.label }
    private var pauseLabel: String { shortcuts[.pause]!.label }
    private var listeningHint: String {
        tr("● Listening — \(toggleLabel) to finish, ", "● Đang nghe — \(toggleLabel) để xong, ")
            + (pause == nil ? "" : tr("\(pauseLabel) to pause, ", "\(pauseLabel) tạm dừng, ")) + tr("Esc to cancel", "Esc để huỷ")
    }
    private var pausedHint: String {
        tr("⏸ Paused, edit text — ", "⏸ Tạm dừng, sửa được chữ — ")
            + (pause == nil ? "" : tr("\(pauseLabel) to resume, ", "\(pauseLabel) nói tiếp, "))
            + tr("\(toggleLabel) to finish, Esc to cancel", "\(toggleLabel) để xong, Esc để huỷ")
    }
    private var recordingID = 0
    private let maxSamples = 16000 * 60 * 5 // mỗi đoạn tự dừng sau 5 phút

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "🎙…"
        buildMenu()

        // Xin quyền Accessibility (để dán vào ô đang gõ)
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)

        bindKeys()
        if toggle == nil {
            popup.show(tr("Could not register \(toggleLabel)", "Không đăng ký được \(toggleLabel)"), tr("Choose another key in 🎙 → Settings.", "Chọn phím khác trong 🎙 → Cài đặt."))
            popup.hide(after: 4)
        }

        queue.async {
            do {
                let t = try Transcriber(directory: Bundle.main.resourceURL!)
                DispatchQueue.main.async { self.transcriber = t; self.state = .idle; self.item.button?.title = "🎙" }
            } catch {
                DispatchQueue.main.async { self.popup.show(tr("Could not load the model", "Không nạp được model"), error.localizedDescription) }
            }
        }
    }

    /// Mục có phím ⌘ tự vẽ; một mục ẩn đi kèm giữ cho phím đó vẫn bấm được khi menu đang mở.
    private func addItem(to menu: NSMenu, _ title: String, key: String, action: Selector, target: AnyObject) {
        let visible = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        visible.target = target
        visible.setTitle(title, shortcut: "⌘" + key.uppercased())
        let hidden = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        hidden.target = target
        hidden.isHidden = true
        hidden.allowsKeyEquivalentWhenHidden = true
    }

    /// Dựng menu theo ngôn ngữ đang chọn; tên và phím của hai mục đầu do bindKeys điền.
    private func buildMenu() {
        let menu = NSMenu()
        menuToggle = menu.addItem(withTitle: "", action: #selector(toggleRecording), keyEquivalent: "")
        menuToggle.target = self
        menuPause = menu.addItem(withTitle: "", action: #selector(togglePause), keyEquivalent: "")
        menuPause.target = self
        menu.addItem(withTitle: tr("Copy Last Text", "Chép lại lần cuối"), action: #selector(copyLast), keyEquivalent: "").target = self
        menu.addItem(.separator())
        // Không dùng submenu: macOS chừa riêng một cột cho dấu › làm phím tắt không thẳng mép phải
        let delay = menu.addItem(withTitle: "", action: #selector(chooseDelay), keyEquivalent: "")
        delay.target = self
        delay.setTitleWithChevron(tr("Close Popup After", "Tắt popup sau khi xong"))
        addItem(to: menu, tr("Settings…", "Cài đặt…"), key: ",", action: #selector(showPreferenceRows), target: self)
        menu.addItem(.separator())
        menu.addItem(withTitle: tr("About VoiceTyper", "Giới thiệu VoiceTyper"), action: #selector(openAbout), keyEquivalent: "").target = self
        addItem(to: menu, tr("Quit VoiceTyper", "Thoát VoiceTyper"), key: "q", action: #selector(NSApplication.terminate(_:)), target: NSApp)
        item.menu = menu
    }

    private func hotKey(_ s: Shortcut, _ action: @escaping (App) -> Void) -> HotKey? {
        HotKey(key: s.key, modifiers: s.modifiers) { [weak self] in if let self { action(self) } }
    }

    /// Đăng ký phím tắt theo trạng thái: phím tạm dừng và Esc chỉ chiếm khi đang thu hoặc tạm dừng.
    private func bindKeys() {
        toggle = nil; pause = nil; escape = nil
        toggle = hotKey(shortcuts[.toggle]!) { $0.toggleRecording() }
        if state == .recording || state == .paused {
            pause = hotKey(shortcuts[.pause]!) { $0.togglePause() }
            escape = HotKey(key: kVK_Escape, modifiers: 0) { [weak self] in self?.cancel() }
        }
        menuToggle.setTitle(state == .recording || state == .paused ? tr("Finish and Insert", "Xong, điền chữ") : tr("Start Dictation", "Bắt đầu nói"), shortcut: toggleLabel)
        menuPause.setTitle(state == .paused ? tr("Resume Dictation", "Nói tiếp") : tr("Pause to Edit", "Tạm dừng để sửa"), shortcut: pauseLabel)
    }

    /// Đổi phím tắt; trùng phím kia hoặc không đăng ký được thì giữ phím cũ.
    private func change(_ role: Shortcut.Role, to new: Shortcut) -> Bool {
        toggle = nil; pause = nil
        defer { bindKeys() }
        let clash = shortcuts.contains { $0.key != role && $0.value.sameKeys(as: new) }
        guard !clash, hotKey(new, { _ in }) != nil else { return false }
        shortcuts[role] = new
        new.save(role)
        return true
    }

    @objc private func chooseDelay() { delayMenu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }

    /// Làm mờ các mục chưa dùng được.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleRecording): return state != .loading && state != .processing
        case #selector(togglePause): return state == .recording || state == .paused
        case #selector(copyLast): return !lastText.isEmpty
        default: return true
        }
    }

    @objc private func showPreferenceRows() { settings.show() }
    @objc private func openAbout() { About.show() }

    /// Mở lại app (khi đang chạy) thì hiện cửa sổ cài đặt, phòng khi biểu tượng bị che trên thanh menu.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show()
        return false
    }

    @objc private func toggleRecording() {
        switch state {
        case .idle: start()
        case .recording, .paused: finish()
        case .loading, .processing: break
        }
    }

    @objc private func togglePause() {
        switch state {
        case .recording: pauseToEdit()
        case .paused: resume()
        case .loading, .idle, .processing: break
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
                    self.popup.show(tr("Microphone access needed", "Chưa có quyền micro"), "System Settings → Privacy & Security → Microphone")
                    self.popup.hide(after: 4)
                    return
                }
                guard self.state == .idle else { return }
                self.draft = ""
                do { try self.record() } catch {
                    self.popup.show(tr("Error", "Lỗi"), error.localizedDescription)
                    self.popup.hide(after: 4)
                }
            }
        }
    }

    /// Thu một đoạn mới, nối tiếp `draft`.
    private func record() throws {
        guard let transcriber else { return }
        Inserter.prepare()
        recordingID += 1
        let id = recordingID
        let before = draft
        do {
            try queue.sync { pcm = []; try transcriber.start() }
            try microphone.start { [weak self] chunk in
                self?.queue.async {
                    guard let self, id == self.recordingID, self.pcm.count < self.maxSamples else { return }
                    self.pcm += chunk
                    let text = Self.append(transcriber.push(chunk), to: before)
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
            throw error
        }
        enter(.recording)
        popup.show(listeningHint, draft)
    }

    private func enter(_ new: State) {
        state = new
        item.button?.title = new == .recording ? "🔴" : new == .paused ? "⏸" : "🎙"
        bindKeys()
    }

    private static func append(_ text: String, to draft: String) -> String {
        if draft.isEmpty || text.isEmpty { return draft + text }
        return draft + (draft.last!.isWhitespace ? "" : " ") + text
    }

    /// Dừng micro, nhận lại cả đoạn vừa thu rồi nối vào `draft`.
    private func closeSegment(then done: @escaping (Error?) -> Void) {
        guard let transcriber else { return }
        microphone.stop()
        enter(.processing)
        popup.show(tr("Processing…", "Đang xử lý…"), draft)
        queue.async {
            transcriber.cancel()
            let result = Result { self.pcm.isEmpty ? "" : try transcriber.transcribe(self.pcm) }
            self.pcm = []
            DispatchQueue.main.async {
                switch result {
                case .success(let text): self.draft = Self.append(text, to: self.draft); done(nil)
                case .failure(let error): done(error)
                }
            }
        }
    }

    private func pauseToEdit() {
        closeSegment { error in self.showEditor(error) }
    }

    private func showEditor(_ error: Error?) {
        enter(.paused)
        popup.edit(error.map { tr("Error", "Lỗi") + ": \($0.localizedDescription)" } ?? pausedHint, draft)
    }

    private func resume() {
        draft = popup.editedText
        enter(.processing)
        popup.show(tr("Opening microphone…", "Đang mở micro…"), draft)
        // Mở micro chặn luồng chính một lúc, nên để popup vẽ xong đã
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            do { try self.record() } catch { self.showEditor(error) }
        }
    }

    private func cancel() {
        guard state == .recording || state == .paused, let transcriber else { return }
        if state == .paused { draft = popup.editedText }
        if !draft.isEmpty { lastText = draft } // lỡ tay huỷ vẫn lấy lại được bằng "Copy Last Text"
        microphone.stop()
        recordingID += 1
        enter(.idle)
        queue.async { transcriber.cancel(); self.pcm = [] }
        popup.hide()
    }

    private func finish() {
        if state == .paused {
            draft = popup.editedText
            enter(.processing)
            popup.show(tr("Inserting…", "Đang điền…"), draft)
            // Chờ bàn phím về lại app đang gõ rồi mới dán
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.deliver() }
        } else if state == .recording {
            closeSegment { error in
                guard let error else { return self.deliver() }
                if !self.draft.isEmpty { self.lastText = self.draft }
                self.enter(.idle)
                self.popup.show(tr("Error", "Lỗi"), error.localizedDescription)
                self.popup.hide(after: max(HideDelay.seconds, HideDelay.standard))
            }
        }
    }

    private func deliver() {
        enter(.idle)
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        // Thông báo cần người dùng đọc thì luôn giữ đủ lâu, kể cả khi chọn "Immediately"
        var delay = max(HideDelay.seconds, HideDelay.standard)
        if text.isEmpty {
            popup.show(tr("No speech detected", "Không nghe thấy tiếng nói"))
        } else {
            lastText = text
            switch Inserter.deliver(text) {
            case .pasted:
                popup.show(tr("✓ Inserted", "✓ Đã điền"), text)
                delay = HideDelay.seconds
            case .pastedAndCopied:
                popup.show(tr("✓ Pasted (text is still on the clipboard)", "✓ Đã dán (chữ vẫn còn trong clipboard)"), text)
                delay = HideDelay.seconds
            case .copied:
                let why = AXIsProcessTrusted() ? tr("📋 Copied, press ⌘V to paste", "📋 Đã chép, bấm ⌘V để dán")
                    : tr("⚠️ No paste permission (Device Control and Data Access / Accessibility). Press ⌘V.", "⚠️ Chưa có quyền dán (Device Control and Data Access / Accessibility). Bấm ⌘V.")
                popup.show(why, text)
            }
        }
        popup.hide(after: delay)
    }
}

/// Đọc file WAV/âm thanh bất kỳ (chế độ kiểm thử: VoiceTyper --file a.wav <thư mục model>)
func readAudio(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    guard file.processingFormat.sampleRate == 16000, file.processingFormat.channelCount == 1,
          let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
    else { throw ASRError(errorDescription: "A 16 kHz mono file is required") }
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
            print("live:", live)
            print("full:", try transcriber.transcribe(pcm))
            return
        }
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
