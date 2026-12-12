import QuickTypeCore
import SwiftUI

/// UI state for the editor. (Kept in an ObservableObject rather than @State because the
/// Command Line Tools toolchain doesn't ship the SwiftUI macro plugin that @State needs.)
final class EditorState: ObservableObject {
    @Published var selection: UUID?
    @Published var search = ""
}

struct EditorView: View {
    @ObservedObject var model: SnippetsModel
    @ObservedObject var state: EditorState

    private var selection: UUID? {
        get { state.selection }
        nonmutating set { state.selection = newValue }
    }
    private var search: String {
        get { state.search }
        nonmutating set { state.search = newValue }
    }

    private var filtered: [Snippet] {
        guard !search.isEmpty else { return model.snippets }
        return model.snippets.filter {
            $0.abbreviation.localizedCaseInsensitiveContains(search)
                || $0.value.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                List(selection: $state.selection) {
                    ForEach(filtered) { snippet in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(snippet.abbreviation.isEmpty ? "(untitled)" : snippet.abbreviation)
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundStyle(snippet.enabled ? .primary : .secondary)
                                Text(snippet.value.replacingOccurrences(of: "\n", with: " ⏎ "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if model.problem(for: snippet) != nil {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }
                        }
                        .tag(snippet.id)
                    }
                }
                .searchable(text: $state.search, placement: .sidebar)

                Divider()
                HStack(spacing: 4) {
                    Button {
                        selection = model.add().id
                        search = ""
                    } label: { Image(systemName: "plus") }
                        .help("Add snippet (⌘N)")
                        .keyboardShortcut("n")
                    Button {
                        if let id = selection { model.delete(ids: [id]); selection = nil }
                    } label: { Image(systemName: "minus") }
                        .help("Delete selected snippet")
                        .disabled(selection == nil)
                    Spacer()
                    Text("\(model.snippets.count) snippets").font(.caption).foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .padding(8)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            if let id = selection, let index = model.snippets.firstIndex(where: { $0.id == id }) {
                SnippetDetail(snippet: $model.snippets[index], problem: model.problem(for: model.snippets[index]))
                    .id(id)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "keyboard").font(.system(size: 40)).foregroundStyle(.secondary)
                    Text("Select a snippet, or press ⌘N to add one").foregroundStyle(.secondary)
                    if let err = model.lastError { Text(err).foregroundStyle(.red).font(.caption) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 620, minHeight: 380)
    }
}

private struct SnippetDetail: View {
    @Binding var snippet: Snippet
    let problem: String?

    var body: some View {
        Form {
            Section {
                TextField("Abbreviation", text: $snippet.abbreviation, prompt: Text("e.g. pmail"))
                    .font(.system(.body, design: .monospaced))
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).font(.caption)
                }
                Toggle("Enabled", isOn: $snippet.enabled)
            } footer: {
                Text("Type the abbreviation in any app and it's replaced with the text below. "
                     + "It only triggers at the start of a word, so \"xpmail\" won't expand \"pmail\". "
                     + "Tip: start abbreviations with a symbol (like ;mail) to avoid accidental expansions.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Expands to") {
                TextEditor(text: $snippet.value)
                    .font(.body)
                    .frame(minHeight: 140)
            }
        }
        .formStyle(.grouped)
        .padding(.top, 4)
    }
}
