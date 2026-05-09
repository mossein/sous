import SwiftUI

struct SettingsView: View {
    @State private var settings = AppSettings.shared
    @State private var notifStatus: String = "checking..."

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("xAI API key (sk-...)", text: $settings.xaiAPIKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Model", text: $settings.grokModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Grok")
                } footer: {
                    Text(settings.hasAPIKey
                         ? "Key saved. Receipt parsing and recipes are enabled."
                         : "Without a key the app still works manually. Receipt parsing and Grok recipes need a key.")
                }

                Section("Cooking") {
                    Stepper(
                        "Cook reminder lead: \(settings.defaultCookLeadMinutes) min",
                        value: $settings.defaultCookLeadMinutes,
                        in: 5...240,
                        step: 5
                    )
                }

                Section("Profile") {
                    Stepper(
                        "Household size: \(settings.householdSize)",
                        value: $settings.householdSize,
                        in: 1...12
                    )
                    TextField("Diet / dislikes (e.g. vegetarian, no shrimp)", text: $settings.diet, axis: .vertical)
                        .lineLimit(1...3)
                }

                Section("Notifications") {
                    LabeledContent("Status", value: notifStatus)
                    Button("Request permission") {
                        Task {
                            _ = await NotificationsService.requestAuthorization()
                            await refreshNotifStatus()
                        }
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: "0.1.0")
                    LabeledContent("Bundle", value: "com.mo.sous")
                }
            }
            .navigationTitle("Settings")
            .task { await refreshNotifStatus() }
        }
    }

    private func refreshNotifStatus() async {
        let s = await NotificationsService.authorizationStatus()
        notifStatus = switch s {
        case .authorized: "authorized"
        case .denied: "denied"
        case .notDetermined: "not asked yet"
        case .provisional: "provisional"
        case .ephemeral: "ephemeral"
        @unknown default: "unknown"
        }
    }
}

#Preview {
    SettingsView()
}
