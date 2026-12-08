import SwiftUI

struct NotesView: View {
    @EnvironmentObject private var vault: VaultStore
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if vault.notes.isEmpty {
                    ContentUnavailableView("No notes yet",
                                           systemImage: "note.text",
                                           description: Text("Tap the pencil to write a private note."))
                } else {
                    List {
                        ForEach(vault.sortedNotes) { note in
                            NavigationLink(value: note.id) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(note.title.isEmpty ? "Untitled" : note.title)
                                        .font(.headline)
                                        .lineLimit(1)
                                    if !note.body.isEmpty {
                                        Text(note.body)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                    Text(note.modified, format: .dateTime.day().month().year().hour().minute())
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .onDelete { offsets in
                            let sorted = vault.sortedNotes
                            offsets.map { sorted[$0].id }.forEach { vault.deleteNote($0) }
                        }
                    }
                }
            }
            .navigationTitle("Notes")
            .navigationDestination(for: UUID.self) { id in
                NoteEditorView(noteID: id)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { path.append(vault.newNote().id) } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
            .lockToolbar()
        }
    }
}

struct NoteEditorView: View {
    @EnvironmentObject private var vault: VaultStore
    let noteID: UUID

    @State private var title = ""
    @State private var text = ""
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            TextField("Title", text: $title)
                .font(.title2.bold())
                .padding(.horizontal)
                .padding(.top, 8)
            TextEditor(text: $text)
                .padding(.horizontal, 12)
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded, let note = vault.note(id: noteID) else { return }
            title = note.title
            text = note.body
            loaded = true
        }
        .onChange(of: title) { save() }
        .onChange(of: text) { save() }
        .onDisappear {
            // Don't keep notes that were opened but never written.
            if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                vault.deleteNote(noteID)
            }
        }
    }

    /// Saves (encrypted) on every change, so nothing is lost if the app is closed.
    private func save() {
        guard loaded, var note = vault.note(id: noteID),
              note.title != title || note.body != text else { return }
        note.title = title
        note.body = text
        vault.update(note)
    }
}
