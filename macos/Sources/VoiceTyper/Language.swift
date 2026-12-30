// Ngôn ngữ giao diện (không liên quan đến ngôn ngữ nhận giọng nói).
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

enum Language: String, CaseIterable {
    case vietnamese = "vi", english = "en"

    var name: String { self == .vietnamese ? "Tiếng Việt" : "English" }

    /// Chưa chọn thì theo ngôn ngữ của macOS.
    static var current: Language {
        get {
            UserDefaults.standard.string(forKey: "language").flatMap(Language.init)
                ?? (Locale.preferredLanguages.first?.hasPrefix("vi") == true ? .vietnamese : .english)
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "language") }
    }
}

/// Chữ trên giao diện theo ngôn ngữ đang chọn.
func tr(_ english: String, _ vietnamese: String) -> String {
    Language.current == .english ? english : vietnamese
}
