import SwiftUI

struct SettingsView: View {
    @AppStorage("currency") private var currency: String = "€"
    @State private var region: String = Locale.current.region?.identifier ?? "DE"
    @AppStorage("openai_api_key") private var apiKey: String = ""

    var body: some View {
        Form {
            Section(header: Text("Allgemein")) {
                Picker("Währung", selection: $currency) {
                    Text("€").tag("€")
                    Text("$").tag("$")
                    Text("£").tag("£")
                    Text("CHF").tag("CHF")
                }
                TextField("Region", text: $region)
            }

            Section(header: Text("OpenAI"), footer: Text("Der Schlüssel wird lokal gespeichert und nur für die Preisberechnung genutzt.")) {
                SecureField("API Key (sk-…)", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
            }

            Section(header: Text("Info")) {
                LabeledContent("Version", value: "MVP 0.1")
                Text("Die Schätzung ist unverbindlich und dient nur als Orientierung.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Settings")
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { SettingsView() }
    }
}
