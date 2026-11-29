import Foundation

nonisolated struct Model: Equatable, Sendable {
    enum Kind: Sendable {
        case parakeetV2, parakeetV3
    }

    let name: String
    let url: URL
    let kind: Kind

    var kindLabel: String {
        kind == .parakeetV3 ? "Parakeet v3 · multilingual" : "Parakeet v2 · English"
    }

    static func scan(_ folder: URL) throws -> [Model] {
        let fm = FileManager.default
        return try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            .compactMap { url -> Model? in
                func has(_ file: String) -> Bool { fm.fileExists(atPath: url.appendingPathComponent(file).path) }
                let shared = ["Preprocessor.mlmodelc", "Encoder.mlmodelc", "Decoder.mlmodelc", "parakeet_vocab.json"]
                guard shared.allSatisfy(has) else { return nil }
                // The v3 family (v3 and its retrained derivatives) ships JointDecisionv3; v2 ships JointDecision.
                let kind: Kind
                if has("JointDecisionv3.mlmodelc") {
                    kind = .parakeetV3
                } else if has("JointDecision.mlmodelc") {
                    kind = .parakeetV2
                } else {
                    return nil
                }
                return Model(name: url.lastPathComponent, url: url, kind: kind)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
