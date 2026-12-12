import Foundation

/// A single abbreviation -> expansion pair, e.g. `pmail` -> `me@example.com`.
public struct Snippet: Codable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var abbreviation: String
    public var value: String
    public var enabled: Bool

    public init(id: UUID = UUID(), abbreviation: String, value: String, enabled: Bool = true) {
        self.id = id
        self.abbreviation = abbreviation
        self.value = value
        self.enabled = enabled
    }

    // Tolerate older/hand-edited files that omit `id` or `enabled`.
    enum CodingKeys: String, CodingKey { case id, abbreviation, value, enabled }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        abbreviation = try c.decode(String.self, forKey: .abbreviation)
        value = try c.decode(String.self, forKey: .value)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }

    /// An abbreviation is usable if it is non-empty and contains no whitespace.
    public var isValid: Bool {
        !abbreviation.isEmpty && abbreviation.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
    }
}
