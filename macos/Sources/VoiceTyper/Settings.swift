// Phím tắt người dùng chọn và cửa sổ cài đặt.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox

struct Shortcut: Equatable {
    let key: Int
    let modifiers: Int // cờ modifier của Carbon
    let keyName: String

    /// Việc mà phím tắt làm; rawValue là tiền tố khoá trong UserDefaults.
    enum Role: String, CaseIterable {
        case toggle = "hotkey", pause = "pause"

        var standard: Shortcut {
            switch self {
            case .toggle: return Shortcut(key: kVK_F10, modifiers: 0, keyName: "F10")
            case .pause: return Shortcut(key: kVK_F9, modifiers: 0, keyName: "F9")
            }
        }
    }

    func sameKeys(as other: Shortcut) -> Bool { key == other.key && modifiers == other.modifiers }

    var label: String {
        var out = ""
        if modifiers & controlKey != 0 { out += "⌃" }
        if modifiers & optionKey != 0 { out += "⌥" }
        if modifiers & shiftKey != 0 { out += "⇧" }
        if modifiers & cmdKey != 0 { out += "⌘" }
        return out + keyName
    }

    static func load(_ role: Role) -> Shortcut {
        let d = UserDefaults.standard, k = role.rawValue
        guard let name = d.string(forKey: k + "Name") else { return role.standard }
        return Shortcut(key: d.integer(forKey: k + "Code"), modifiers: d.integer(forKey: k + "Modifiers"), keyName: name)
    }

    func save(_ role: Role) {
        let d = UserDefaults.standard, k = role.rawValue
        d.set(key, forKey: k + "Code")
        d.set(modifiers, forKey: k + "Modifiers")
        d.set(keyName, forKey: k + "Name")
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

/// Thời gian giữ popup sau khi điền chữ xong.
enum HideDelay {
    static let standard = 2.5
    private static let choices: [Double] = [0, 1, 2.5, 5, 10, 30]

    private static func title(_ seconds: Double) -> String {
        if seconds == 0 { return tr("Immediately", "Tắt ngay") }
        let number = seconds.formatted(.number.locale(Locale(identifier: Language.current.rawValue)))
        return tr(seconds == 1 ? "1 second" : "\(number) seconds", "\(number) giây")
    }

    static var seconds: Double {
        get { UserDefaults.standard.object(forKey: "hideDelay") as? Double ?? standard }
        set { UserDefaults.standard.set(newValue, forKey: "hideDelay") }
    }

    /// Giá trị đang chọn kèm dấu › để biết bấm vào sẽ có danh sách.
    static var label: String { title(seconds) + " ›" }

    static func menu() -> ChoiceMenu {
        ChoiceMenu(titles: { choices.map(title) }, selected: { choices.firstIndex(of: seconds) }, choose: { seconds = choices[$0] })
    }
}

extension NSFont {
    /// Chữ phím tắt: to hơn tên mục một chút, cùng độ đậm.
    static let shortcut = NSFont.systemFont(ofSize: 14)
}

extension NSMenuItem {
    /// Tên mục kèm phím tắt canh phải. Phím tắt chuẩn của macOS luôn nhỏ và xám nên tự vẽ;
    /// không đặt màu để chữ tự trắng, tự mờ khi mục bị khoá và tự đổi khi được chọn.
    func setTitle(_ title: String, shortcut: String) {
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .right, location: 250)]
        let text = NSMutableAttributedString(string: title + "\t", attributes: [.font: NSFont.menuFont(ofSize: 0)])
        text.append(Self.columns(shortcut))
        text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: text.length))
        attributedTitle = text
    }

    /// Như menu chuẩn: phím một ký tự nằm giữa một ô rộng cố định, để các ký hiệu ⌘ ⌥ ⇧ ⌃ thẳng cột với nhau.
    private static func columns(_ shortcut: String) -> NSAttributedString {
        let text = NSMutableAttributedString(string: shortcut, attributes: [.font: NSFont.shortcut])
        let modifiers = shortcut.prefix { "⌃⌥⇧⌘".contains($0) }.count
        for i in 0..<modifiers { text.addAttribute(.kern, value: 2, range: NSRange(location: i, length: 1)) }
        guard modifiers > 0, shortcut.count == modifiers + 1 else { return text }
        let key = NSRange(location: modifiers, length: text.length - modifiers)
        let spare = max(0, 12 - text.attributedSubstring(from: key).size().width)
        text.addAttribute(.kern, value: 2 + spare / 2, range: NSRange(location: modifiers - 1, length: 1))
        text.addAttribute(.kern, value: spare / 2, range: key)
        return text
    }
}

/// Dòng có menu con. Dòng chuẩn của macOS chừa riêng một cột cho dấu ›, làm phím tắt ở các dòng khác
/// không thẳng mép phải, nên tự vẽ; menu con vẫn do macOS mở khi rê chuột.
final class SubmenuRow: NSView {
    static func item(_ title: String, submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        let row = SubmenuRow(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        row.autoresizingMask = .width
        item.view = row
        return item
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let item = enclosingMenuItem else { return }
        let color: NSColor = item.isHighlighted ? .selectedMenuItemTextColor : .labelColor
        if item.isHighlighted {
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 0), xRadius: 7, yRadius: 7).fill()
        }
        let text = NSAttributedString(string: item.title, attributes: [.font: NSFont.menuFont(ofSize: 0), .foregroundColor: color])
        text.draw(at: NSPoint(x: 30, y: ((bounds.height - text.size().height) / 2).rounded()))
        let chevron = NSBezierPath()
        let tip = NSPoint(x: bounds.maxX - 20, y: bounds.midY)
        chevron.move(to: NSPoint(x: tip.x - 4.5, y: tip.y + 4.5))
        chevron.line(to: tip)
        chevron.line(to: NSPoint(x: tip.x - 4.5, y: tip.y - 4.5))
        chevron.lineWidth = 1.7
        chevron.lineCapStyle = .round
        chevron.lineJoinStyle = .round
        color.setStroke()
        chevron.stroke()
    }
}

/// Danh sách chọn một mục, mục đang chọn có dấu ✓.
final class ChoiceMenu: NSMenu, NSMenuDelegate {
    private let titles: () -> [String]
    private let selected: () -> Int?
    private let choose: (Int) -> Void

    init(titles: @escaping () -> [String], selected: @escaping () -> Int?, choose: @escaping (Int) -> Void) {
        self.titles = titles
        self.selected = selected
        self.choose = choose
        super.init(title: "")
        delegate = self
        menuNeedsUpdate(self)
    }

    required init(coder: NSCoder) { fatalError("unused") }

    func menuNeedsUpdate(_ menu: NSMenu) {
        removeAllItems()
        for (i, title) in titles().enumerated() {
            let item = addItem(withTitle: title, action: #selector(pick), keyEquivalent: "")
            item.target = self
            item.state = i == selected() ? .on : .off
        }
    }

    @objc private func pick(_ item: NSMenuItem) { choose(index(of: item)) }
}

/// Một dòng kiểu menu macOS: tên bên trái, giá trị xám canh phải, tô màu khi rê chuột.
final class MenuRow: NSView {
    private let label: NSTextField
    private let detail = NSTextField(labelWithString: "")
    private let action: (MenuRow) -> Void
    private var hovered = false { didSet { recolor() } }
    var value = "" {
        didSet { detail.stringValue = value; setAccessibilityValue(value) }
    }

    init(_ title: String, frame: NSRect, action: @escaping (MenuRow) -> Void) {
        label = NSTextField(labelWithString: title)
        self.action = action
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 6
        label.frame = NSRect(x: 12, y: 6, width: 200, height: 18)
        detail.frame = NSRect(x: frame.width - 152, y: 5, width: 140, height: 20)
        detail.alignment = .right
        label.font = .menuFont(ofSize: 13)
        detail.font = .shortcut
        for field in [label, detail] { addSubview(field) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        recolor()
    }

    required init?(coder: NSCoder) { fatalError("unused") }

    private func recolor() {
        label.textColor = hovered ? .white : .labelColor
        detail.textColor = hovered ? .white : .labelColor
        layer?.backgroundColor = hovered ? NSColor.controlAccentColor.cgColor : nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { action(self) }
    override func accessibilityPerformPress() -> Bool { action(self); return true }
}

final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var rows: [Shortcut.Role: MenuRow] = [:]
    private var delay: MenuRow!
    private let delayMenu = HideDelay.menu()
    private let note = NSTextField(wrappingLabelWithString: "")
    private var monitor: Any?
    private var editing = Shortcut.Role.toggle
    private let current: (Shortcut.Role) -> Shortcut
    private let suspend: () -> Void
    private let apply: (Shortcut.Role, Shortcut) -> Bool

    /// suspend: tạm gỡ phím tắt để bắt được phím mới. apply: đăng ký phím, trả về false nếu không được.
    init(current: @escaping (Shortcut.Role) -> Shortcut, suspend: @escaping () -> Void,
         apply: @escaping (Shortcut.Role, Shortcut) -> Bool) {
        self.current = current
        self.suspend = suspend
        self.apply = apply
    }

    func show() {
        if window == nil { build() }
        refresh()
        showHelp()
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    private func showHelp() {
        note.stringValue = tr("Click a shortcut row, then press the new keys. Esc to skip.",
                              "Bấm vào một dòng phím tắt rồi nhấn tổ hợp mới. Esc để bỏ qua.")
    }

    /// Dựng lại nội dung sau khi đổi ngôn ngữ giao diện.
    func reload() {
        guard window != nil else { return }
        if monitor != nil { finish(current(editing)) }
        fill()
        refresh()
        showHelp()
    }

    private func refresh() {
        for (role, row) in rows { row.value = current(role).label }
        delay.value = HideDelay.label
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 246),
                         styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.delegate = self
        window = w
        fill()
    }

    /// Nội dung cửa sổ theo ngôn ngữ đang chọn.
    private func fill() {
        window?.title = tr("VoiceTyper Settings", "Cài đặt VoiceTyper")
        let background = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 340, height: 246))
        background.material = .menu
        background.state = .active
        window?.contentView = background

        func row(_ title: String, y: CGFloat, action: @escaping (MenuRow) -> Void) -> MenuRow {
            let row = MenuRow(title, frame: NSRect(x: 6, y: y, width: 328, height: 30), action: action)
            background.addSubview(row)
            return row
        }
        func separator(y: CGFloat) {
            let line = NSBox(frame: NSRect(x: 18, y: y, width: 304, height: 1))
            line.boxType = .separator
            background.addSubview(line)
        }
        rows[.toggle] = row(tr("Start / Finish Dictation", "Bật / dừng nghe"), y: 180) { [unowned self] in record(.toggle, $0) }
        rows[.pause] = row(tr("Pause / Resume", "Tạm dừng / nói tiếp"), y: 150) { [unowned self] in record(.pause, $0) }
        separator(y: 143)
        delay = row(tr("Close Popup After", "Tắt popup sau khi xong"), y: 106) { [unowned self] row in
            delayMenu.popUp(positioning: nil, at: NSPoint(x: row.bounds.maxX - 110, y: 0), in: row)
            refresh()
        }
        separator(y: 99)
        _ = row(tr("Restore Defaults", "Khôi phục mặc định"), y: 62) { [unowned self] _ in restore() }

        note.font = .systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        note.frame = NSRect(x: 18, y: 12, width: 304, height: 42)
        background.addSubview(note)
    }

    private func record(_ role: Shortcut.Role, _ row: MenuRow) {
        guard monitor == nil else { return }
        editing = role
        suspend()
        row.value = tr("Press keys…", "Nhấn phím…")
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if Int(event.keyCode) == kVK_Escape { self.finish(self.current(role)) }
            else if let shortcut = Shortcut(event: event) { self.finish(shortcut) }
            else { self.note.stringValue = tr("Include ⌃, ⌥ or ⌘ (or use F1–F12).", "Cần kèm ⌃, ⌥ hoặc ⌘ (hoặc dùng phím F1–F12).") }
            return nil
        }
    }

    private func restore() {
        HideDelay.seconds = HideDelay.standard
        for role in Shortcut.Role.allCases {
            editing = role
            guard finish(role.standard) else { return }
        }
        note.stringValue = tr("Defaults restored.", "Đã khôi phục mặc định.")
    }

    @discardableResult
    private func finish(_ shortcut: Shortcut) -> Bool {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        let ok = apply(editing, shortcut)
        if ok {
            note.stringValue = shortcut.modifiers == controlKey
                ? tr("Using \(shortcut.label). Other apps (such as Terminal) will no longer receive it.",
                     "Đang dùng \(shortcut.label). Phím này sẽ không còn tới app khác (ví dụ Terminal).")
                : tr("Using \(shortcut.label).", "Đang dùng \(shortcut.label).")
        } else {
            note.stringValue = tr(
                "Can’t use \(shortcut.label): it matches the other shortcut or is in use by another app.",
                "Không dùng được \(shortcut.label): trùng phím tắt còn lại hoặc app khác đang dùng.")
        }
        refresh()
        return ok
    }

    func windowWillClose(_ notification: Notification) {
        if monitor != nil { finish(current(editing)) }
    }
}
