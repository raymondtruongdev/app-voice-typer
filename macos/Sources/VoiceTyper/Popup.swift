// Cửa sổ nổi không lấy focus, để con trỏ vẫn ở app đang gõ.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

final class Popup {
    private let panel: NSPanel
    private let title = NSTextField(labelWithString: "")
    private let body = NSTextField(wrappingLabelWithString: "")

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 520, height: 150),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false

        let background = NSVisualEffectView(frame: panel.contentLayoutRect)
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        title.font = .boldSystemFont(ofSize: 12)
        title.textColor = .secondaryLabelColor
        title.frame = NSRect(x: 16, y: 120, width: 488, height: 18)
        body.font = .systemFont(ofSize: 15)
        body.frame = NSRect(x: 16, y: 14, width: 488, height: 98)
        body.maximumNumberOfLines = 5
        background.addSubview(title)
        background.addSubview(body)
        panel.contentView = background
    }

    func show(_ heading: String, _ text: String = "") {
        title.stringValue = heading
        body.stringValue = text.count > 260 ? "…" + text.suffix(260) : text
        if !panel.isVisible, let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - 260, y: screen.minY + 80))
        }
        panel.orderFrontRegardless()
    }

    func hide(after seconds: Double = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [panel] in panel.orderOut(nil) }
    }
}
