import FluidAudio
import Foundation

struct ParakeetTranscriber {
    private let manager: AsrManager

    init(folder: URL, v3: Bool) throws {
        // loadLocal reads exactly this directory: no repo resolution, no download, no writes.
        manager = AsrManager(models: try AsrModels.loadLocal(from: folder, version: v3 ? .v3 : .v2))
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        var state = try TdtDecoderState(decoderLayers: await manager.decoderLayerCount)
        return try await manager.transcribe(samples, decoderState: &state).text
    }
}
