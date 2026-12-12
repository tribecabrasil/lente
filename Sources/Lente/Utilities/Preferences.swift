import Foundation

/// Preferências simples guardadas em UserDefaults.
enum Preferences {
    private enum Key: String {
        case scriptText
        case wordsPerMinute
        case fontSize
        case cameraID
        case microphoneID
        case windowPlaced
        case monitorToken
    }

    static let defaultWordsPerMinute = 140.0
    static let defaultFontSize = 30.0

    private static var defaults: UserDefaults { .standard }

    static var scriptText: String? {
        get { defaults.string(forKey: Key.scriptText.rawValue) }
        set { defaults.set(newValue, forKey: Key.scriptText.rawValue) }
    }

    static var wordsPerMinute: Double {
        get { double(for: .wordsPerMinute) ?? defaultWordsPerMinute }
        set { defaults.set(newValue, forKey: Key.wordsPerMinute.rawValue) }
    }

    static var fontSize: Double {
        get { double(for: .fontSize) ?? defaultFontSize }
        set { defaults.set(newValue, forKey: Key.fontSize.rawValue) }
    }

    static var cameraID: String? {
        get { defaults.string(forKey: Key.cameraID.rawValue) }
        set { defaults.set(newValue, forKey: Key.cameraID.rawValue) }
    }

    static var microphoneID: String? {
        get { defaults.string(forKey: Key.microphoneID.rawValue) }
        set { defaults.set(newValue, forKey: Key.microphoneID.rawValue) }
    }

    /// Verdadeiro depois que a janela foi posicionada perto da câmera pela primeira vez.
    static var windowPlaced: Bool {
        get { defaults.bool(forKey: Key.windowPlaced.rawValue) }
        set { defaults.set(newValue, forKey: Key.windowPlaced.rawValue) }
    }

    /// Código secreto do link do monitor no iPhone.
    static var monitorToken: String? {
        get { defaults.string(forKey: Key.monitorToken.rawValue) }
        set { defaults.set(newValue, forKey: Key.monitorToken.rawValue) }
    }

    private static func double(for key: Key) -> Double? {
        defaults.object(forKey: key.rawValue) as? Double
    }
}
