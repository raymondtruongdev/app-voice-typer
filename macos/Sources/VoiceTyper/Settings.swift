// Phím tắt người dùng chọn và cửa sổ cài đặt.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox

struct Shortcut: Equatable {
    let key: Int
    let modifiers: Int // cờ modifier của Carbon
    let keyName: String

    static let standard = Shortcut(key: kVK_ANSI_V, modifiers: controlKey, keyName: "V")

    var label: String {
        var out = ""
        if modifiers & controlKey != 0 { out += "⌃" }
        if modifiers & optionKey != 0 { out += "⌥" }
        if modifiers & shiftKey != 0 { out += "⇧" }
        if modifiers & cmdKey != 0 { out += "⌘" }
        return out + keyName
    }

    static func load() -> Shortcut {
        let d = UserDefaults.standard
        guard let name = d.string(forKey: "hotkeyName") else { return standard }
        return Shortcut(key: d.integer(forKey: "hotkeyCode"), modifiers: d.integer(forKey: "hotkeyModifiers"), keyName: name)
    }

    func save() {
        let d = UserDefaults.standard
        d.set(key, forKey: "hotkeyCode")
        d.set(modifiers, forKey: "hotkeyModifiers")
        d.set(keyName, forKey: "hotkeyName")
    }

    /// Phím vừa bấm thành phím tắt. Phải có ⌃, ⌥ hoặc ⌘ (trừ phím F) để không chiếm phím gõ chữ.
    init?(event: NSEvent) {
        var mods = 0
        let flags = event.modifierFlags
        if flags.contains(.control) { mods |= controlKey }
        if flags.contains(.option) { mods |= optionKey }
        if flags.contains(.shift) { mods |= shiftKey }
        if flags.contains(.command) { mods |= cmdKey }
        let code = Int(event.keyCode)
        let functionKeys = [kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
                            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"]
        if let name = functionKeys[code] {
            self.init(key: code, modifiers: mods, keyName: name)
            return
        }
        guard mods & (controlKey | optionKey | cmdKey) != 0 else { return nil }
        let name: String
        if code == kVK_Space { name = "Space" }
        else if code == kVK_Return { name = "Return" }
        else if let c = event.characters(byApplyingModifiers: []), !c.isEmpty { name = c.uppercased() }
        else { return nil }
        self.init(key: code, modifiers: mods, keyName: name)
    }

    init(key: Int, modifiers: Int, keyName: String) {
        self.key = key
        self.modifiers = modifiers
        self.keyName = keyName
    }
}

final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let button = NSButton()
    private let note = NSTextField(wrappingLabelWithString: "")
    private var monitor: Any?
    private let current: () -> Shortcut
    private let suspend: () -> Void
    private let apply: (Shortcut) -> Bool

    /// suspend: tạm gỡ phím tắt để bắt được phím mới. apply: đăng ký phím, trả về false nếu không được.
    init(current: @escaping () -> Shortcut, suspend: @escaping () -> Void, apply: @escaping (Shortcut) -> Bool) {
        self.current = current
        self.suspend = suspend
        self.apply = apply
    }

    func show() {
        if window == nil { build() }
        button.title = current().label
        note.stringValue = "Bấm vào ô phím tắt rồi nhấn tổ hợp mới. Esc để bỏ qua."
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 150),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Cài đặt VoiceTyper"
        w.isReleasedWhenClosed = false
        w.delegate = self

        let label = NSTextField(labelWithString: "Phím tắt bật / dừng nghe:")
        label.frame = NSRect(x: 20, y: 108, width: 190, height: 20)
        button.bezelStyle = .rounded
        button.target = self
        button.action = #selector(record)
        button.frame = NSRect(x: 214, y: 101, width: 146, height: 32)
        note.font = .systemFont(ofSize: 12)
        note.textColor = .secondaryLabelColor
        note.frame = NSRect(x: 20, y: 48, width: 340, height: 40)
        let reset = NSButton(title: "Mặc định (\(Shortcut.standard.label))", target: self, action: #selector(restore))
        reset.frame = NSRect(x: 14, y: 12, width: 150, height: 30)
        for view in [label, button, note, reset] { w.contentView?.addSubview(view) }
        window = w
    }

    @objc private func record() {
        guard monitor == nil else { return }
        suspend()
        button.title = "Nhấn phím…"
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if Int(event.keyCode) == kVK_Escape { self.finish(self.current()) }
            else if let shortcut = Shortcut(event: event) { self.finish(shortcut) }
            else { self.note.stringValue = "Cần kèm ⌃, ⌥ hoặc ⌘ (hoặc dùng phím F1–F12)." }
            return nil
        }
    }

    @objc private func restore() { finish(.standard) }

    private func finish(_ shortcut: Shortcut) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if apply(shortcut) {
            note.stringValue = shortcut.modifiers == controlKey
                ? "Đang dùng \(shortcut.label). Phím này sẽ không còn tới app khác (ví dụ Terminal)."
                : "Đang dùng \(shortcut.label)."
        } else {
            note.stringValue = "Không đăng ký được \(shortcut.label), có thể app khác đang dùng."
        }
        button.title = current().label
    }

    func windowWillClose(_ notification: Notification) {
        if monitor != nil { finish(current()) }
    }
}
