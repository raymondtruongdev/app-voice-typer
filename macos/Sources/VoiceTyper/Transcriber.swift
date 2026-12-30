// Bọc API C của tinyasr. Mọi lời gọi phải đi qua cùng một hàng đợi (thư viện không an toàn đa luồng).
// SPDX-License-Identifier: GPL-3.0-or-later
import CTinyASR
import Foundation

private struct Word: Decodable { let text: String; let join: Bool? }
private struct Event: Decodable {
    let type: String
    let words: [Word]?
    let open: [Word]?
    let tail: [Word]?
}

private func join(_ words: [Word]) -> String {
    var out = ""
    for w in words {
        if !out.isEmpty && !out.hasSuffix("\n") && !w.text.hasPrefix("\n") && w.join != true { out += " " }
        out += w.text
    }
    return out
}

struct ASRError: LocalizedError {
    let errorDescription: String?
}

final class Transcriber {
    private let models: OpaquePointer
    private let language: String
    private var session: OpaquePointer?
    private var committed: [Word] = []
    private var open: [Word] = []

    init(directory: URL, language: SpeechLanguage) throws {
        self.language = language.rawValue
        var err = [CChar](repeating: 0, count: 512)
        let asr = directory.appendingPathComponent(language.modelFile).path
        let vad = directory.appendingPathComponent("silero_vad.onnx").path
        guard let m = tinyasr_load_file(asr, vad, &err, err.count) else {
            throw ASRError(errorDescription: String(cString: err))
        }
        models = m
        _ = tinyasr_set_para_file(m, directory.appendingPathComponent("tinypar.tpar").path, &err, err.count)
        tinyasr_set_threads(m, 4)
    }

    deinit {
        cancel()
        tinyasr_free(models)
    }

    /// Đang nhận trực tiếp.
    var isLive: Bool { session != nil }

    /// Bắt đầu nhận trực tiếp.
    func start() throws {
        cancel()
        var err = [CChar](repeating: 0, count: 512)
        guard let s = tinyasr_session_new(models, language, nil, 1, 0, &err, err.count) else {
            throw ASRError(errorDescription: String(cString: err))
        }
        session = s
    }

    /// Đẩy một mẩu âm thanh, trả về chữ tạm để hiện trên popup.
    func push(_ pcm: [Float]) -> String {
        guard let s = session, let json = tinyasr_session_push(s, pcm, pcm.count),
              let events = try? JSONDecoder().decode([Event].self, from: Data(String(cString: json).utf8))
        else { return join(committed + open) }
        for e in events {
            switch e.type {
            case "commit": committed += e.words ?? []; open = []
            case "replace": committed = e.words ?? []; open = []
            case "partial": open = (e.open ?? []) + (e.tail ?? [])
            default: break
            }
        }
        return join(committed + open)
    }

    func cancel() {
        if let s = session { tinyasr_session_free(s) }
        session = nil
        committed = []
        open = []
    }

    /// Xử lý lại cả đoạn ghi âm: chính xác hơn và có dấu câu tốt hơn nhận trực tiếp.
    func transcribe(_ pcm: [Float]) throws -> String {
        var err = [CChar](repeating: 0, count: 512)
        guard let f = tinyasr_file_new(models, language, 0, &err, err.count) else {
            throw ASRError(errorDescription: String(cString: err))
        }
        defer { tinyasr_file_free(f) }
        var words: [Word] = []
        func drain() {
            while let json = tinyasr_file_next(f) {
                words += (try? JSONDecoder().decode([Word].self, from: Data(String(cString: json).utf8))) ?? []
            }
        }
        tinyasr_file_push(f, pcm, pcm.count)
        tinyasr_file_finish(f)
        drain()
        return join(words).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
