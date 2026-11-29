import AVFoundation
import os

final class AudioRecorder {
    enum RecorderError: LocalizedError {
        case deviceUnavailable, noInput, conversionFailed

        var errorDescription: String? {
            switch self {
            case .deviceUnavailable: "The selected input device is not available."
            case .noInput: "The input device provides no audio."
            case .conversionFailed: "Could not convert the recording to 16 kHz."
            }
        }
    }

    static let sampleRate = 16_000.0

    var onLevel: (Float) -> Void = { _ in }

    private var engine: AVAudioEngine?
    private var inputRate = 0.0
    private let captured = OSAllocatedUnfairLock(initialState: [Float]())
    private var level: Float = 0

    func start(deviceUID: String?) throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        // A saved device that is unplugged falls back to the system default.
        if let deviceUID, var deviceID = InputDevices.deviceID(uid: deviceUID) {
            guard let unit = input.audioUnit,
                AudioUnitSetProperty(
                    unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                    &deviceID, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr
            else { throw RecorderError.deviceUnavailable }
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecorderError.noInput }

        inputRate = format.sampleRate
        level = 0
        captured.withLock { $0.removeAll(keepingCapacity: true) }
        input.installTap(onBus: 0, bufferSize: 4096, format: format, block: Self.tap(into: captured) { [weak self] rms in
            DispatchQueue.main.async { self?.report(rms) }
        })
        try engine.start()
        self.engine = engine
    }

    func stop() throws -> [Float] {
        guard let engine else { return [] }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        let samples = captured.withLock { $0 }
        guard !samples.isEmpty else { return [] }

        guard let source = AVAudioFormat(standardFormatWithSampleRate: inputRate, channels: 1),
            let target = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1),
            let converter = AVAudioConverter(from: source, to: target),
            let inBuffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(samples.count)),
            let outBuffer = AVAudioPCMBuffer(
                pcmFormat: target,
                frameCapacity: AVAudioFrameCount(Double(samples.count) * Self.sampleRate / inputRate) + 1024),
            let inData = inBuffer.floatChannelData, let outData = outBuffer.floatChannelData
        else { throw RecorderError.conversionFailed }

        inData[0].update(from: samples, count: samples.count)
        inBuffer.frameLength = AVAudioFrameCount(samples.count)

        // The input block is @Sendable but convert(to:error:withInputFrom:) calls it synchronously on this thread.
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = inBuffer
        var conversionError: NSError?
        converter.convert(to: outBuffer, error: &conversionError) { _, status in
            defer { pending = nil }
            status.pointee = pending == nil ? .endOfStream : .haveData
            return pending
        }
        if let conversionError { throw conversionError }
        return Array(UnsafeBufferPointer(start: outData[0], count: Int(outBuffer.frameLength)))
    }

    private func report(_ rms: Float) {
        let decibels = 20 * log10(max(rms, 1e-6))
        let target = min(max((decibels + 50) / 40, 0), 1)
        level = target > level ? target : level * 0.6 + target * 0.4
        onLevel(level)
    }

    // Built in a nonisolated context: the tap runs on an audio thread and must not inherit MainActor isolation.
    private nonisolated static func tap(
        into captured: OSAllocatedUnfairLock<[Float]>, level: @escaping @Sendable (Float) -> Void
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
            let frames = Int(buffer.frameLength)
            let channelCount = Int(buffer.format.channelCount)
            let mono = (0..<frames).map { frame in
                (0..<channelCount).reduce(Float(0)) { $0 + channels[$1][frame] } / Float(channelCount)
            }
            let rms = sqrt(mono.reduce(0) { $0 + $1 * $1 } / Float(frames))
            captured.withLock { $0.append(contentsOf: mono) }
            level(rms)
        }
    }
}
