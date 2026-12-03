import Foundation

public enum AyuGramIconSettings {
    private static let key = "swiftgram.ayuGram.iconSelection.v1"
    public static var selectedName: String? {
        switch UserDefaults.standard.string(forKey: key) {
        case nil, "AyuGram", "AyuClassic":
            return nil
        case let name?:
            return name
        }
    }
    public static func select(_ name: String?) {
        let stored: String
        if name == nil || name == "AyuGram" || name == "AyuClassic" {
            stored = "AyuGram"
        } else {
            stored = name!
        }
        UserDefaults.standard.set(stored, forKey: key)
    }
}
