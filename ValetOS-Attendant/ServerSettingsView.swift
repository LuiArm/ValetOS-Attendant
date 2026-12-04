import SwiftUI

/// Where the app connects. Clear the token to go back to the offline demo.
struct ServerSettingsView: View {
    @Environment(SessionStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var baseURL = ""
    @State private var token = ""
    @State private var result: String?
    @State private var runner = ActionRunner()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("http://localhost:3000", text: $baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Access token", text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Server")
                } footer: {
                    Text("Start the API, then in the api folder run: npm run dev:token -- dev|attendant\nPaste the token here. Leave it empty to use the offline demo.")
                }

                Section {
                    Button {
                        Task {
                            await runner.run {
                                let me = try await APIClient(baseURL: baseURL, token: token).me()
                                result = "Connected as \(me.user.email) at \(me.organization.name)."
                            }
                        }
                    } label: {
                        HStack {
                            Text("Test connection")
                            if runner.isWorking { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(runner.isWorking || token.trimmingCharacters(in: .whitespaces).isEmpty)

                    if let result {
                        Label(result, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Tone.green.fg)
                            .font(.subheadline)
                    }
                }

                Section {
                    Button("Save") {
                        store.settings.apply(baseURL: baseURL, token: token)
                        store.locationId = nil
                        dismiss()
                    }
                    Button("Use offline demo", role: .destructive) {
                        store.settings.apply(baseURL: baseURL, token: "")
                        store.locationId = nil
                        dismiss()
                    }
                }
            }
            .navigationTitle("Server settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .errorAlert(runner)
            .onAppear {
                baseURL = store.settings.baseURL
                token = store.settings.token
            }
        }
    }
}
