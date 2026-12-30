// Xác định con trỏ có đang ở ô nhập không, rồi dán hoặc chép vào clipboard.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import ApplicationServices

enum Inserter {
    /// Trình duyệt và app Electron chỉ dựng cây accessibility khi được yêu cầu.
    static func prepare() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(element, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    }

    private static func focusedElement() -> AXUIElement? {
        var value: CFTypeRef?
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value else { return nil }
        return (value as! AXUIElement)
    }

    private static func inspect() -> (editable: Bool, role: String) {
        guard let element = focusedElement() else { return (false, "no focused element") }
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value)
        let role = value as? String ?? "?"
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        if subrole as? String == "AXSecureTextField" { return (false, "password field") }
        if ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role) { return (true, role) }
        // Ô soạn thảo tự vẽ (web, Word): có vùng chọn chữ sửa được
        var settable = DarwinBoolean(false)
        AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable)
        return (settable.boolValue, role)
    }

    enum Result { case pasted, pastedAndCopied, copied }

    static func deliver(_ text: String) -> Result {
        let trusted = AXIsProcessTrusted()
        let target = trusted ? inspect() : (editable: false, role: "no Accessibility permission")
        // Nhiều trình soạn thảo tự vẽ (Sublime Text, một số app web) không báo ô nhập cho macOS:
        // vẫn thử dán, và để chữ lại trong clipboard phòng khi không có chỗ nhận.
        let uncertain = trusted && !target.editable && target.role != "password field"
        let result: Result = target.editable ? .pasted : uncertain ? .pastedAndCopied : .copied
        log("\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?") | \(target.role) | \(result)")

        let board = NSPasteboard.general
        let previous: [NSPasteboardItem] = (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        }
        board.clearContents()
        board.setString(text, forType: .string)
        guard result != .copied else { return result }

        let source = CGEventSource(stateID: .privateState) // không lẫn phím ⌃ bạn còn đang giữ
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: down) // phím V
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
        guard result == .pasted else { return result }
        let ours = board.changeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard board.changeCount == ours, !previous.isEmpty else { return } // người dùng vừa chép thứ khác
            board.clearContents()
            board.writeObjects(previous)
        }
        return result
    }

    /// Chỉ ghi tên app và loại ô, không ghi nội dung bạn nói.
    static func log(_ line: String) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/VoiceTyper.log")
        let data = Data("\(ISO8601DateFormatter().string(from: Date())) \(line)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }
}
