// Cửa sổ nổi không lấy focus, để con trỏ vẫn ở app đang gõ. Chỉ nhận bàn phím khi đang tạm dừng để sửa chữ.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

private final class Panel: NSPanel {
    let heading = NSTextField(labelWithString: "")
    private let acceptsKeyboard: Bool
    override var canBecomeKey: Bool { acceptsKeyboard }

    init(content: NSView, acceptsKeyboard: Bool) {
        self.acceptsKeyboard = acceptsKeyboard
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 150),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .none // đổi khung không được mờ dần
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false

        let background = NSVisualEffectView(frame: contentLayoutRect)
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        heading.font = .boldSystemFont(ofSize: 12)
        heading.textColor = .secondaryLabelColor
        heading.frame = NSRect(x: 16, y: 120, width: 488, height: 18)
        background.addSubview(heading)
        background.addSubview(content)
        contentView = background
    }

    /// App không có menu Edit nên phải tự xử lý ⌘A, ⌘C, ⌘V, ⌘X, ⌘Z.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let actions = ["a": "selectAll:", "c": "copy:", "v": "paste:", "x": "cut:", "z": "undo:"]
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let action = flags == .command ? actions[key] : flags == [.command, .shift] && key == "z" ? "redo:" : nil
        if let action, firstResponder?.tryToPerform(Selector(action), with: nil) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}

/// Hai khung cùng vị trí: một để hiện chữ, một để sửa. Khung mới hiện trước rồi khung cũ mới ẩn,
/// nhờ vậy trả được bàn phím về app đang gõ mà popup không chớp.
final class Popup {
    private let body = NSTextField(wrappingLabelWithString: "")
    private let scroll = NSTextView.scrollableTextView()
    private let viewer: Panel
    private let editing: Panel
    private var editor: NSTextView { scroll.documentView as! NSTextView }
    private var pendingHide: DispatchWorkItem?

    init() {
        body.font = .systemFont(ofSize: 15)
        body.frame = NSRect(x: 16, y: 14, width: 488, height: 98)
        body.maximumNumberOfLines = 5
        viewer = Panel(content: body, acceptsKeyboard: false)

        scroll.frame = NSRect(x: 12, y: 12, width: 496, height: 102)
        scroll.drawsBackground = false
        editing = Panel(content: scroll, acceptsKeyboard: true)
        editor.font = .systemFont(ofSize: 15)
        editor.textColor = .labelColor
        editor.backgroundColor = .textBackgroundColor.withAlphaComponent(0.5)
        editor.isRichText = false
        editor.allowsUndo = true
    }

    /// Chữ trong ô sửa.
    var editedText: String { editor.string }

    /// Hiện chữ; nếu đang sửa thì trả bàn phím về app đang gõ.
    func show(_ heading: String, _ text: String = "") {
        viewer.heading.stringValue = heading
        body.stringValue = text.count > 260 ? "…" + text.suffix(260) : text
        place(viewer, over: editing)
        viewer.orderFrontRegardless()
        replace(editing, with: viewer)
    }

    /// Hiện chữ trong ô sửa được và nhận bàn phím, app đang gõ vẫn ở phía trước.
    func edit(_ heading: String, _ text: String) {
        editing.heading.stringValue = heading
        editor.string = text
        editor.undoManager?.removeAllActions()
        let end = NSRange(location: (text as NSString).length, length: 0)
        editor.setSelectedRange(end)
        editor.scrollRangeToVisible(end)
        place(editing, over: viewer)
        editing.makeKeyAndOrderFront(nil)
        editing.makeFirstResponder(editor)
        replace(viewer, with: editing)
    }

    func hide(after seconds: Double = 0) {
        pendingHide?.cancel()
        guard seconds > 0 else { viewer.orderOut(nil); editing.orderOut(nil); return }
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        pendingHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Ẩn khung cũ sau khi khung mới đã vẽ xong.
    private func replace(_ old: Panel, with new: Panel) {
        guard old.isVisible else { return }
        new.displayIfNeeded()
        CATransaction.flush()
        old.orderOut(nil)
    }

    /// Huỷ hẹn giờ tắt của lần trước, đặt khung trùng với khung kia hoặc ở giữa phía dưới màn hình.
    private func place(_ panel: Panel, over other: Panel) {
        pendingHide?.cancel()
        if panel.isVisible { return }
        if other.isVisible { panel.setFrameOrigin(other.frame.origin) }
        else if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - 260, y: screen.minY + 80))
        }
    }
}
