import Combine
import Foundation
import QuickTypeCore

/// Source of truth for the snippet list. Saves to disk (debounced) on every change.
final class SnippetsModel: ObservableObject {
    @Published var snippets: [Snippet] = []
    @Published var lastError: String?

    let store: SnippetStore
    /// Called whenever the snippet list changes (used to refresh the matcher).
    var onChange: (([Snippet]) -> Void)?

    private var saveCancellable: AnyCancellable?
    private var isLoading = false

    init(store: SnippetStore = SnippetStore()) {
        self.store = store
        reload()
        saveCancellable = $snippets
            .dropFirst()
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] list in self?.persist(list) }
    }

    func reload() {
        isLoading = true
        defer { isLoading = false }
        do {
            snippets = try store.load()
            lastError = nil
        } catch {
            lastError = "Couldn't read \(store.fileURL.path): \(error.localizedDescription)"
        }
        onChange?(snippets)
    }

    @discardableResult
    func add(abbreviation: String = "", value: String = "") -> Snippet {
        let s = Snippet(abbreviation: abbreviation, value: value)
        snippets.append(s)
        return s
    }

    func delete(ids: Set<UUID>) {
        snippets.removeAll { ids.contains($0.id) }
    }

    /// Problems with a snippet's abbreviation, for display in the editor.
    func problem(for snippet: Snippet) -> String? {
        if snippet.abbreviation.isEmpty { return "Abbreviation is empty" }
        if !snippet.isValid { return "Abbreviation can't contain spaces" }
        let dupes = snippets.filter { $0.abbreviation == snippet.abbreviation && $0.enabled }
        if snippet.enabled && dupes.count > 1 { return "Another snippet uses the same abbreviation" }
        return nil
    }

    private func persist(_ list: [Snippet]) {
        onChange?(list)
        guard !isLoading else { return }
        do {
            try store.save(list)
            lastError = nil
        } catch {
            lastError = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
