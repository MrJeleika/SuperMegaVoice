protocol Transcriber: Sendable {
    // `samples` are 16 kHz mono Float32.
    func transcribe(_ samples: [Float]) async throws -> String
}
