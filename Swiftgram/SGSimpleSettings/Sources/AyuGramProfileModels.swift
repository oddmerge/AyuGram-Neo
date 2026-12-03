import Foundation
import AVFoundation
import CoreGraphics

/// The local profile decorations of the Larp plugin: a fake number, extra usernames, collectible gifts and a background.
/// They used to come from a server run by the original AyuGram developer; they are now kept on this device only.

public struct AyuGramProfileNftColors: Codable, Equatable {
    public var center: String
    public var edge: String
    public var pattern: String?
    public var text: String?

    public init(center: String, edge: String, pattern: String?, text: String?) {
        self.center = center
        self.edge = edge
        self.pattern = pattern
        self.text = text
    }

    static func isHex(_ value: String) -> Bool {
        return value.count == 6 && value.unicodeScalars.allSatisfy { CharacterSet(charactersIn: "0123456789abcdefABCDEF").contains($0) }
    }

    public static func rgb(_ value: String?) -> UInt32? {
        guard let value, AyuGramProfileNftColors.isHex(value) else {
            return nil
        }
        return UInt32(value, radix: 16)
    }
}

public struct AyuGramProfileNft: Codable, Equatable {
    public var slug: String?
    public var collection: String?
    public var model: String?
    public var backdrop: String?
    public var pattern: String?
    public var number: Int32?
    public var colors: AyuGramProfileNftColors?
    public var pinned: Bool

    public init(slug: String, pinned: Bool) {
        self.slug = slug
        self.collection = nil
        self.model = nil
        self.backdrop = nil
        self.pattern = nil
        self.number = nil
        self.colors = nil
        self.pinned = pinned
    }

    public init(collection: String, model: String?, backdrop: String?, pattern: String?, number: Int32, colors: AyuGramProfileNftColors?, pinned: Bool) {
        self.slug = nil
        self.collection = collection
        self.model = model
        self.backdrop = backdrop
        self.pattern = pattern
        self.number = number
        self.colors = colors
        self.pinned = pinned
    }

    public var key: String {
        if let slug = self.slug {
            return "slug:" + slug.lowercased()
        }
        return "custom:" + (self.collection ?? "").lowercased() + "#" + String(self.number ?? 0)
    }

    public var title: String {
        if let slug = self.slug {
            return slug
        }
        return (self.collection ?? "") + " #" + String(self.number ?? 0)
    }

    public static func parseSlug(_ input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = text.range(of: "nft/", options: .caseInsensitive) {
            text = String(text[range.upperBound...])
        } else if let range = text.range(of: "slug=", options: .caseInsensitive) {
            text = String(text[range.upperBound...])
        }
        if let index = text.firstIndex(where: { $0 == "?" || $0 == "#" || $0 == "/" || $0 == "&" || $0 == " " }) {
            text = String(text[..<index])
        }
        return AyuGramProfileNft.isValidSlug(text) ? text : nil
    }

    public static func isValidSlug(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2 else {
            return false
        }
        let name = Array(parts[0].unicodeScalars)
        let number = Array(parts[1].unicodeScalars)
        guard name.count >= 2, name.count <= 48, number.count >= 1, number.count <= 7 else {
            return false
        }
        func isLetter(_ scalar: Unicode.Scalar) -> Bool {
            return (scalar >= "a" && scalar <= "z") || (scalar >= "A" && scalar <= "Z")
        }
        func isDigit(_ scalar: Unicode.Scalar) -> Bool {
            return scalar >= "0" && scalar <= "9"
        }
        guard isLetter(name[0]), name.allSatisfy({ isLetter($0) || isDigit($0) }) else {
            return false
        }
        guard number[0] != "0", number.allSatisfy({ isDigit($0) }) else {
            return false
        }
        return true
    }
}

public struct AyuGramProfileBackground: Codable, Equatable {
    public var isVideo: Bool
    public var url: String
    public var width: Int
    public var height: Int
    public var mime: String
    public var size: Int
    public var duration: Double?
    public var updatedAt: Double
}

public struct AyuGramProfileHolder: Equatable {
    public var id: Int64
    public var pinned: Bool

    public init(id: Int64, pinned: Bool) {
        self.id = id
        self.pinned = pinned
    }
}

public struct AyuGramProfileEntry: Codable, Equatable {
    public var id: Int64
    public var nfts: [AyuGramProfileNft]
    public var usernames: [String]
    public var background: AyuGramProfileBackground?
    public var hideReal: Bool
    public var hiddenGifts: [String]
    public var statusSlug: String?
    public var number: String?
    public var updatedAt: Double

    public init(id: Int64, nfts: [AyuGramProfileNft], usernames: [String], background: AyuGramProfileBackground?, hideReal: Bool = false, hiddenGifts: [String] = [], statusSlug: String? = nil, number: String? = nil, updatedAt: Double) {
        self.id = id
        self.nfts = nfts
        self.usernames = usernames
        self.background = background
        self.hideReal = hideReal
        self.hiddenGifts = hiddenGifts
        self.statusSlug = statusSlug
        self.number = number
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, nfts, usernames, background, hideReal, hiddenGifts, statusSlug, number, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int64.self, forKey: .id)
        self.nfts = try container.decodeIfPresent([AyuGramProfileNft].self, forKey: .nfts) ?? []
        self.usernames = try container.decodeIfPresent([String].self, forKey: .usernames) ?? []
        self.background = try container.decodeIfPresent(AyuGramProfileBackground.self, forKey: .background)
        self.hideReal = try container.decodeIfPresent(Bool.self, forKey: .hideReal) ?? false
        self.hiddenGifts = try container.decodeIfPresent([String].self, forKey: .hiddenGifts) ?? []
        self.statusSlug = try container.decodeIfPresent(String.self, forKey: .statusSlug)
        self.number = try container.decodeIfPresent(String.self, forKey: .number).flatMap(AyuGramProfileEntry.normalizeNumber)
        self.updatedAt = try container.decodeIfPresent(Double.self, forKey: .updatedAt) ?? 0.0
    }

    public var isEmpty: Bool {
        return self.nfts.isEmpty && self.usernames.isEmpty && self.background == nil && !self.hideReal && self.hiddenGifts.isEmpty && self.number == nil
    }

    public func isFakeNumber(_ value: String) -> Bool {
        guard let number = self.number, let normalized = AyuGramProfileEntry.normalizeNumber(value) else {
            return false
        }
        return number == normalized
    }

    public static func normalizeNumber(_ value: String) -> String? {
        guard value.count <= 32 else {
            return nil
        }
        var digits = String(String.UnicodeScalarView(value.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) && $0 != "(" && $0 != ")" && $0 != "-" }))
        if digits.hasPrefix("+") {
            digits.removeFirst()
        }
        guard digits.count == 11, digits.hasPrefix("888"), digits.unicodeScalars.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
            return nil
        }
        return "+" + digits
    }

    public static func formatNumber(_ value: String) -> String {
        guard let normalized = AyuGramProfileEntry.normalizeNumber(value) else {
            return value
        }
        let digits = Array(normalized.dropFirst())
        return "+" + String(digits[0 ..< 3]) + " " + String(digits[3 ..< 7]) + " " + String(digits[7 ..< 11])
    }

    public var orderedNfts: [AyuGramProfileNft] {
        return self.nfts.filter { $0.pinned } + self.nfts.filter { !$0.pinned }
    }

    public static func normalizeUsername(_ value: String) -> String? {
        var name = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if name.hasPrefix("@") {
            name.removeFirst()
        }
        if let range = name.range(of: "t.me/") {
            name = String(name[range.upperBound...])
        }
        guard name.count >= 4, name.count <= 32, name.unicodeScalars.allSatisfy({ ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9") || $0 == "_" }) else {
            return nil
        }
        return name
    }
}
