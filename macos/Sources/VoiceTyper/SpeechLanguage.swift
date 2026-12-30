// Ngôn ngữ nhận giọng nói (khác với ngôn ngữ giao diện trong Language.swift).
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

enum SpeechLanguage: String, CaseIterable {
    case vietnamese = "vi", english = "en", chinese = "zh-Hans" // mã ngôn ngữ của tinyasr

    /// Model tiếng Anh tốt nhất của tinyasr đi chung gói với tiếng Nga và Ukraina.
    var modelFile: String {
        switch self {
        case .vietnamese: return "vi.tzf"
        case .english: return "en-ru-uk.tzf"
        case .chinese: return "zh.tzf"
        }
    }

    var name: String {
        switch self {
        case .vietnamese: return "Tiếng Việt"
        case .english: return "English"
        case .chinese: return "中文"
        }
    }

    /// Tên ngắn cho nút trên popup.
    var shortName: String {
        switch self {
        case .vietnamese: return "VI"
        case .english: return "EN"
        case .chinese: return "中文"
        }
    }

    static var saved: SpeechLanguage {
        get { UserDefaults.standard.string(forKey: "speechLanguage").flatMap(SpeechLanguage.init) ?? .vietnamese }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "speechLanguage") }
    }
}
