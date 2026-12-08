import SwiftUI

struct VaultView: View {
    var body: some View {
        TabView {
            NotesView()
                .tabItem { Label("Notes", systemImage: "note.text") }
            PhotosVaultView()
                .tabItem { Label("Photos & Videos", systemImage: "photo.on.rectangle") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}

/// Adds a lock button that returns to the calculator.
private struct LockToolbar: ViewModifier {
    @EnvironmentObject private var appState: AppState

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { appState.lock() } label: {
                    Image(systemName: "lock.fill")
                }
                .accessibilityLabel("Lock")
            }
        }
    }
}

extension View {
    func lockToolbar() -> some View { modifier(LockToolbar()) }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var vault: VaultStore
    @State private var showChangeCode = false
    @State private var confirmErase = false

    var body: some View {
        NavigationStack {
            List {
                Section("How to open the vault") {
                    Label("Type your secret code on the calculator (default 8+8), then press =", systemImage: "equal.circle")
                    Label("Leaving the app locks it again automatically", systemImage: "lock.rotation")
                }

                Section("In the vault") {
                    LabeledContent("Notes", value: "\(vault.notes.count)")
                    LabeledContent("Photos", value: "\(vault.photos.filter { !$0.video }.count)")
                    LabeledContent("Videos", value: "\(vault.photos.filter { $0.video }.count)")
                }

                Section("Security") {
                    Button("Change secret code") { showChangeCode = true }
                    Button("Lock now") { appState.lock() }
                }

                Section {
                    Button("Erase all vault data", role: .destructive) { confirmErase = true }
                } footer: {
                    Text("After hiding, the app offers to delete the originals from Photos. Also empty Albums → Recently Deleted in the Photos app so they are fully gone.")
                }
            }
            .navigationTitle("Settings")
            .lockToolbar()
            .sheet(isPresented: $showChangeCode) {
                NavigationStack {
                    CodeForm(buttonTitle: "Save new code") { code in
                        appState.setPasscode(code)
                        showChangeCode = false
                    }
                    .navigationTitle("Change code")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showChangeCode = false }
                        }
                    }
                }
            }
            .confirmationDialog("Erase every note and photo in the vault? This can't be undone.",
                                isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase everything", role: .destructive) { vault.eraseAll() }
            }
        }
    }
}
