import SwiftUI

struct FrameCueSettingsPane: View {
    @AppStorage(FrameCueBrand.useFrameCueBackendDefaultsKey) private var useFrameCueBackend = true
    @State private var apiBaseURLText: String = FrameCueBrand.apiBaseURL.absoluteString
    @State private var healthMessage: String?
    @State private var isCheckingHealth = false

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.lg) {
            Text("Route generative AI through your local FrameCue API instead of Palmier's cloud backend. Keys live in `.env.local` on the machine running the API.")
                .font(.system(size: AppTheme.FontSize.sm))
                .foregroundStyle(AppTheme.Text.tertiaryColor)
                .fixedSize(horizontal: false, vertical: true)

            SettingsToggleRow(
                title: "Use FrameCue Archive",
                subtitle: "When on, generation uses \(FrameCueBrand.archiveSuiteName) at the API URL below. Palmier sign-in is not required.",
                isOn: $useFrameCueBackend
            )

            VStack(alignment: .leading, spacing: AppTheme.Spacing.xs) {
                Text("API base URL")
                    .font(.system(size: AppTheme.FontSize.md))
                    .foregroundStyle(AppTheme.Text.primaryColor)
                TextField("http://127.0.0.1:8787", text: $apiBaseURLText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { persistApiURL() }
                Text("Run `npm run dev:api` from the framecue monorepo on this URL.")
                    .font(.system(size: AppTheme.FontSize.sm))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            }

            HStack(spacing: AppTheme.Spacing.md) {
                Button("Save URL") { persistApiURL() }
                Button(isCheckingHealth ? "Checking…" : "Test connection") {
                    Task { await checkHealth() }
                }
                .disabled(isCheckingHealth)
            }

            if let healthMessage {
                Text(healthMessage)
                    .font(.system(size: AppTheme.FontSize.sm))
                    .foregroundStyle(AppTheme.Text.secondaryColor)
            }
        }
    }

    private func persistApiURL() {
        let trimmed = apiBaseURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, URL(string: trimmed) != nil else {
            healthMessage = "Enter a valid URL (e.g. http://127.0.0.1:8787)"
            return
        }
        UserDefaults.standard.set(trimmed, forKey: FrameCueBrand.apiBaseURLDefaultsKey)
        healthMessage = "Saved API URL."
    }

    private func checkHealth() async {
        persistApiURL()
        isCheckingHealth = true
        defer { isCheckingHealth = false }
        let url = FrameCueBrand.apiBaseURL.appendingPathComponent("api/providers/health")
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                healthMessage = "API unreachable at \(FrameCueBrand.apiBaseURL.absoluteString)"
                return
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let openai = (json["openai"] as? [String: Any])?["configured"] as? Bool ?? false
                let replicate = (json["replicate"] as? [String: Any])?["configured"] as? Bool ?? false
                healthMessage = "Connected. OpenAI: \(openai ? "yes" : "no"), Replicate: \(replicate ? "yes" : "no")."
            } else {
                healthMessage = "Connected."
            }
        } catch {
            healthMessage = "Could not reach API: \(error.localizedDescription)"
        }
    }
}
