import Foundation

/// What each paired host is drawn as: the model it last named, and the picture the person picked over it.
/// Pictures are kept by name, since the drawings belong to the app and its widgets.
public struct HostPictures {
    private static let modelsKey = "hostModels"
    private static let picksKey = "hostPicturePicks"
    /// Longer than any product name. The text comes from the other end.
    private static let longestModel = 80

    private let defaults: UserDefaults
    private var models: [String: String]
    private var picks: [String: String]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        models = defaults.dictionary(forKey: Self.modelsKey) as? [String: String] ?? [:]
        picks = defaults.dictionary(forKey: Self.picksKey) as? [String: String] ?? [:]
    }

    public func model(ofHost hostID: String) -> String? { models[hostID] }

    /// Nil while the picture follows the model.
    public func pick(forHost hostID: String) -> String? { picks[hostID] }

    /// - Returns: whether anything changed. A host that names no model keeps the one it named before: it went back to an older app, not to another computer.
    @discardableResult
    public mutating func remember(model: String?, forHost hostID: String) -> Bool {
        guard let model = model?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestModel), !model.isEmpty,
              models[hostID] != String(model) else { return false }
        models[hostID] = String(model)
        defaults.set(models, forKey: Self.modelsKey)
        return true
    }

    public mutating func setPick(_ picture: String?, forHost hostID: String) {
        picks[hostID] = picture
        defaults.set(picks, forKey: Self.picksKey)
    }

    public mutating func forget(_ hostID: String) {
        models[hostID] = nil
        picks[hostID] = nil
        defaults.set(models, forKey: Self.modelsKey)
        defaults.set(picks, forKey: Self.picksKey)
    }
}
