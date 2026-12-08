import SwiftUI

/// Shown only on first launch, to choose the secret code.
struct SetupView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationStack {
            CodeForm(
                intro: "This app looks and works like a normal calculator. Choose a secret code: typing it and pressing = opens your hidden vault.",
                buttonTitle: "Start"
            ) { code in
                appState.setPasscode(code)
            }
            .navigationTitle("Set your code")
        }
    }
}

/// Reusable form for choosing a new code (setup and Settings).
struct CodeForm: View {
    var intro: String?
    let buttonTitle: String
    let onSave: (String) -> Void

    @State private var code = ""
    @State private var confirm = ""
    @State private var error: String?

    var body: some View {
        Form {
            if let intro {
                Section { Text(intro) }
            }
            Section {
                TextField("New code, e.g. 8+8", text: $code)
                    .keyboardType(.numbersAndPunctuation)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("Confirm code", text: $confirm)
                    .keyboardType(.numbersAndPunctuation)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            } header: {
                Text("Secret code")
            } footer: {
                Text("Use numbers and + − × ÷ (type * for ×, / for ÷). To open the vault, type the code on the calculator, then press =.")
            }
            if let error {
                Section { Text(error).foregroundStyle(.red) }
            }
            Section {
                Button(buttonTitle) {
                    if let message = Passcode.validate(code, confirm: confirm) {
                        error = message
                    } else {
                        onSave(code)
                    }
                }
                .frame(maxWidth: .infinity)
                .disabled(code.isEmpty)
            }
        }
    }
}
