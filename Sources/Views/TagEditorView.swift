import SwiftUI

/// Add or remove #tags on one or many photos at once.
struct TagEditorView: View {
    @EnvironmentObject private var tagStore: TagStore
    @Environment(\.dismiss) private var dismiss

    let ids: [String]

    @State private var text = ""
    @FocusState private var focused: Bool

    private var counts: [String: Int] {
        var c: [String: Int] = [:]
        for id in ids { for tag in tagStore.tagSet(for: id) { c[tag, default: 0] += 1 } }
        return c
    }

    private var onAll: [String] { counts.filter { $0.value == ids.count }.map(\.key).sorted() }
    private var onSome: [String] { counts.filter { $0.value < ids.count }.map(\.key).sorted() }

    private var suggestions: [String] {
        let present = Set(onAll)
        let typed = TagStore.parse(text).last ?? ""
        return tagStore.allTagNames
            .filter { !present.contains($0) && (typed.isEmpty || $0.hasPrefix(typed)) }
            .prefix(40)
            .map { $0 }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("#").font(.title3.weight(.semibold)).foregroundStyle(Color.brand)
                        TextField("beach sunset family", text: $text)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($focused)
                            .onSubmit(commit)
                        Button("Add", action: commit)
                            .buttonStyle(.borderless)
                            .disabled(TagStore.parse(text).isEmpty)
                    }
                } footer: {
                    Text(ids.count == 1
                         ? "Separate tags with spaces. Tap a tag below to remove it."
                         : "Editing \(ids.count) items. Separate tags with spaces.")
                }

                if !onAll.isEmpty {
                    Section(ids.count == 1 ? "Tags" : "On All Selected") {
                        FlowLayout(spacing: 6) {
                            ForEach(onAll, id: \.self) { tag in
                                Button { tagStore.remove(tag, from: ids) } label: {
                                    TagChip(tag: tag, systemImage: "xmark", prominent: true)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if !onSome.isEmpty {
                    Section {
                        FlowLayout(spacing: 6) {
                            ForEach(onSome, id: \.self) { tag in
                                Menu {
                                    Button { tagStore.add([tag], to: ids) } label: {
                                        Label("Add to All", systemImage: "plus")
                                    }
                                    Button(role: .destructive) { tagStore.remove(tag, from: ids) } label: {
                                        Label("Remove from All", systemImage: "minus")
                                    }
                                } label: {
                                    TagChip(tag: tag, systemImage: "ellipsis")
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    } header: {
                        Text("On Some Selected")
                    }
                }

                if !suggestions.isEmpty {
                    Section("Your Tags") {
                        FlowLayout(spacing: 6) {
                            ForEach(suggestions, id: \.self) { tag in
                                Button {
                                    tagStore.add([tag], to: ids)
                                    text = ""
                                } label: {
                                    TagChip(tag: tag, systemImage: "plus")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle(ids.count == 1 ? "Edit Tags" : "Tag \(ids.count) Items")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        commit()
                        dismiss()
                    }
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func commit() {
        let tags = TagStore.parse(text)
        guard !tags.isEmpty else { return }
        tagStore.add(tags, to: ids)
        text = ""
    }
}
