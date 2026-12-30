// Thu micro, đổi sang float mono 16 kHz.
// SPDX-License-Identifier: GPL-3.0-or-later
import AVFoundation

final class Microphone {
    private var engine: AVAudioEngine?

    func start(onChunk: @escaping ([Float]) -> Void) throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0,
              let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: source, to: target)
        else { throw ASRError(errorDescription: tr("Could not open the microphone", "Không mở được micro")) }

        input.installTap(onBus: 0, bufferSize: 4096, format: source) { buffer, _ in
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * 16000 / source.sampleRate) + 32
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            var used = false
            var error: NSError?
            converter.convert(to: out, error: &error) { _, status in
                if used { status.pointee = .noDataNow; return nil }
                used = true
                status.pointee = .haveData
                return buffer
            }
            if error == nil, out.frameLength > 0, let data = out.floatChannelData {
                onChunk(Array(UnsafeBufferPointer(start: data[0], count: Int(out.frameLength))))
            }
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
}
