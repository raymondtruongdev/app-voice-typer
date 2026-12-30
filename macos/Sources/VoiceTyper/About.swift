// Cửa sổ giới thiệu app và tác giả.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

enum About {
    private static let author = "Truong Quoc Toan"
    private static let email = "raymondtruongdev@gmail.com"

    static func show() {
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        center.paragraphSpacing = 5
        let credits = NSMutableAttributedString()
        func add(_ text: String, _ font: NSFont, _ color: NSColor = .labelColor, link: String? = nil) {
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: center]
            if let link { attributes[.link] = URL(string: link) }
            credits.append(NSAttributedString(string: text, attributes: attributes))
        }
        let small = NSFont.systemFont(ofSize: 11)
        add(tr("Convert speech to text", "Chuyển đổi giọng nói thành văn bản Text") + "\n", small)
        add(tr("Author", "Tác giả") + "\n", small, .secondaryLabelColor)
        add(author + "\n", .boldSystemFont(ofSize: 14))
        add(email + "\n", .systemFont(ofSize: 12), link: "mailto:" + email)
        add(tr("Powered by ", "Dùng "), small, .secondaryLabelColor)
        add("tinyasr", small, link: "https://github.com/dkaraush/tinyasr")
        add(tr(" · GPL-3.0 License", " · Giấy phép GPL-3.0"), small, .secondaryLabelColor)

        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "VoiceTyper", .credits: credits]) // logo và phiên bản lấy từ app
    }
}
