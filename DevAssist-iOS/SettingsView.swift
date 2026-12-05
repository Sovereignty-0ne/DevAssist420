import SwiftUI

struct APISettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var apiKey = ""
    @State private var selectedProvider = "openai"
    @State private var hasSavedKey = false
    @State private var showingAlert = false
    @State private var alertTitle = "API Credential"
    @State private var alertMessage = ""
    @State private var showingPrivacyPolicy = false

    var body: some View {
        NavigationView {
            Form {
                Section("Provider Credential Rotation") {
                    Picker("Provider", selection: $selectedProvider) {
                        Text("OpenAI").tag("openai")
                        Text("Anthropic").tag("anthropic")
                        Text("xAI").tag("xai")
                    }
                    .onChange(of: selectedProvider) { _ in
                        apiKey = ""
                        refreshProviderStatus()
                    }

                    SecureField("Replacement API key", text: $apiKey)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    HStack {
                        Text("Stored in this device's Keychain")
                        Spacer()
                        Text(hasSavedKey ? "Configured" : "Not configured")
                            .foregroundColor(hasSavedKey ? .green : .secondary)
                    }
                    .font(.caption)

                    Button("Save / Rotate Provider Key") {
                        saveAPIKey()
                    }
                    .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("Remove Selected Provider Key", role: .destructive) {
                        clearSelectedKey()
                    }
                    .disabled(!hasSavedKey)
                }

                Section("Privacy & Security") {
                    Button("View Privacy Policy") {
                        showingPrivacyPolicy = true
                    }

                    Button("Clear Device Identifier", role: .destructive) {
                        UserDefaults.standard.removeObject(forKey: "device_id")
                    }
                }

                Section("App Information") {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("4.2.0").foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Build")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert(alertTitle, isPresented: $showingAlert) {
                Button("OK") {}
            } message: {
                Text(alertMessage)
            }
            .sheet(isPresented: $showingPrivacyPolicy) {
                PrivacyPolicyView()
            }
        }
        .onAppear {
            refreshProviderStatus()
        }
    }

    private func saveAPIKey() {
        let candidate = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard KeychainManager.shared.saveAPIKey(candidate, for: selectedProvider) else {
            alertTitle = "Credential Not Saved"
            alertMessage = "The provider key format was rejected or the Keychain update failed. The existing credential remains intact."
            showingAlert = true
            return
        }
        apiKey = ""
        refreshProviderStatus()
        alertTitle = "Provider Key Updated"
        alertMessage = "The replacement credential was stored in the device Keychain. Provider-side authentication and revocation remain separate verification steps."
        showingAlert = true
    }

    private func refreshProviderStatus() {
        hasSavedKey = KeychainManager.shared.hasAPIKey(for: selectedProvider)
    }

    private func clearSelectedKey() {
        guard KeychainManager.shared.deleteAPIKey(for: selectedProvider) else {
            alertTitle = "Credential Removal Failed"
            alertMessage = "The selected provider credential could not be removed."
            showingAlert = true
            return
        }
        refreshProviderStatus()
        alertTitle = "Credential Removed"
        alertMessage = "The selected provider credential was removed from this device."
        showingAlert = true
    }
}

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Privacy Policy")
                        .font(.largeTitle)
                        .fontWeight(.bold)

                    Text("Last updated: \(Date().formatted(date: .abbreviated, time: .omitted))")
                        .foregroundColor(.secondary)

                    Group {
                        Text("Data Collection").font(.headline)
                        Text("We collect only the minimum data necessary to provide our services. This includes:")
                        Text("• Messages you send to the chatbot\n• Device information for analytics\n• Usage patterns to improve the app")
                    }

                    Group {
                        Text("Data Security").font(.headline)
                        Text("Provider API keys and OAuth tokens are stored in the iOS Keychain with device-only accessibility.")
                    }

                    Group {
                        Text("Third-Party Services").font(.headline)
                        Text("This app may use third-party services that have their own privacy policies. Review their policies before enabling a provider.")
                    }

                    Spacer()
                }
                .padding()
            }
            .navigationTitle("Privacy Policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
