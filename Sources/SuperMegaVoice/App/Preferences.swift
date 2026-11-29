import Foundation
import Observation

private let defaults = UserDefaults.standard

@Observable
final class Preferences {
    enum Mode: String {
        case pushToTalk, toggle
    }

    var hotkey: Hotkey { didSet { store(hotkey, "hotkey") } }
    var mode: Mode { didSet { defaults.set(mode.rawValue, forKey: "mode") } }
    var inputDeviceUID: String? { didSet { defaults.set(inputDeviceUID, forKey: "inputDeviceUID") } }
    var modelsFolderBookmark: Data? { didSet { defaults.set(modelsFolderBookmark, forKey: "modelsFolderBookmark") } }
    var selectedModel: String? { didSet { defaults.set(selectedModel, forKey: "selectedModel") } }
    var removeFillers: Bool { didSet { defaults.set(removeFillers, forKey: "removeFillers") } }
    var replacements: [Replacement] { didSet { store(replacements, "replacements") } }

    init() {
        func load<T: Decodable>(_ key: String) -> T? {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
        }
        hotkey = load("hotkey") ?? .default
        mode = defaults.string(forKey: "mode").flatMap(Mode.init) ?? .toggle
        inputDeviceUID = defaults.string(forKey: "inputDeviceUID")
        modelsFolderBookmark = defaults.data(forKey: "modelsFolderBookmark")
        selectedModel = defaults.string(forKey: "selectedModel")
        removeFillers = defaults.object(forKey: "removeFillers") as? Bool ?? true
        replacements = load("replacements") ?? []
    }

    private func store(_ value: some Encodable, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
