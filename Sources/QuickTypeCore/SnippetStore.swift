import Foundation

/// Persists snippets as a JSON file on the local disk. Nothing ever leaves the machine.
///
/// Default location: `~/Library/Application Support/QuickType/snippets.json`
/// The file is written atomically with owner-only (0600) permissions.
public final class SnippetStore {
    public let fileURL: URL

    public static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("QuickType", isDirectory: true)
            .appendingPathComponent("snippets.json")
    }

    public init(fileURL: URL = SnippetStore.defaultURL) {
        self.fileURL = fileURL
    }

    public func load() throws -> [Snippet] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        if data.isEmpty { return [] }
        return try JSONDecoder().decode([Snippet].self, from: data)
    }

    public func save(_ snippets: [Snippet]) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snippets)
        try data.write(to: fileURL, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
