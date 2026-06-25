import SwiftUI

/// FrameCue Archive sidebar — Analyze → Plan → Review (Phase 2 scaffold).
struct FrameCueArchiveTab: View {
    @Environment(EditorViewModel.self) private var editor

    @State private var transcriptText = ""
    @State private var editorialMode = "Balanced"
    @State private var stylePackId = "creator-ugc"
    @State private var stylePacks: [FrameCueAPIClient.BootstrapResponse.StylePack] = []
    @State private var suggestions: [FrameCueAPIClient.CutawaySuggestion] = []
    @State private var suggestionStatuses: [String: String] = [:]
    @State private var statusMessage: String?
    @State private var isLoading = false
    @State private var planningSource: String?

    private let editorialModes = ["Balanced", "Punchy", "Sparse"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.lg) {
                header
                analyzeSection
                planSection
                reviewSection
                if let statusMessage {
                    Text(statusMessage)
                        .font(.system(size: AppTheme.FontSize.sm))
                        .foregroundStyle(AppTheme.Text.secondaryColor)
                }
            }
            .padding(AppTheme.Spacing.lg)
        }
        .task { await loadBootstrap() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.xs) {
            Text(FrameCueBrand.archiveSuiteName)
                .font(.system(size: AppTheme.FontSize.title3, weight: .medium))
            Text(FrameCueBrand.tagline)
                .font(.system(size: AppTheme.FontSize.sm))
                .foregroundStyle(AppTheme.Text.tertiaryColor)
        }
    }

    private var analyzeSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.sm) {
            Text("Analyze")
                .font(.system(size: AppTheme.FontSize.md, weight: .semibold))
            Text("Paste narration or caption text. Timeline caption ingest comes in a later phase.")
                .font(.system(size: AppTheme.FontSize.sm))
                .foregroundStyle(AppTheme.Text.tertiaryColor)
            TextEditor(text: $transcriptText)
                .font(.system(size: AppTheme.FontSize.sm))
                .frame(minHeight: 100, maxHeight: 160)
                .overlay(RoundedRectangle(cornerRadius: AppTheme.Radius.sm).stroke(AppTheme.Border.primaryColor))
            HStack {
                Picker("Mode", selection: $editorialMode) {
                    ForEach(editorialModes, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
                Picker("Style", selection: $stylePackId) {
                    ForEach(stylePacks) { pack in
                        Text(pack.name).tag(pack.id)
                    }
                }
                .pickerStyle(.menu)
            }
        }
    }

    private var planSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.sm) {
            Text("Plan")
                .font(.system(size: AppTheme.FontSize.md, weight: .semibold))
            Button(action: { Task { await generatePlan() } }) {
                Label(isLoading ? "Planning…" : "Generate suggestion plan", systemImage: "sparkles")
            }
            .disabled(isLoading || transcriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if let planningSource {
                Text("Source: \(planningSource)")
                    .font(.system(size: AppTheme.FontSize.xs))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            }
        }
    }

    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.sm) {
            Text("Review")
                .font(.system(size: AppTheme.FontSize.md, weight: .semibold))
            if suggestions.isEmpty {
                Text("Approve or skip suggestions after generating a plan.")
                    .font(.system(size: AppTheme.FontSize.sm))
                    .foregroundStyle(AppTheme.Text.tertiaryColor)
            } else {
                ForEach(suggestions) { suggestion in
                    suggestionRow(suggestion)
                }
            }
        }
    }

    private func suggestionRow(_ suggestion: FrameCueAPIClient.CutawaySuggestion) -> some View {
        let status = suggestionStatuses[suggestion.id] ?? suggestion.status ?? "pending"
        return VStack(alignment: .leading, spacing: AppTheme.Spacing.xxs) {
            HStack {
                Text("\(suggestion.timeIn) – \(suggestion.timeOut)")
                    .font(.system(size: AppTheme.FontSize.xs, weight: .medium))
                    .foregroundStyle(AppTheme.Text.secondaryColor)
                Spacer()
                Text(status)
                    .font(.system(size: AppTheme.FontSize.xs))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(AppTheme.Background.raisedColor)
                    .clipShape(Capsule())
            }
            Text(suggestion.suggestedConcept)
                .font(.system(size: AppTheme.FontSize.sm))
            Text(suggestion.rationale)
                .font(.system(size: AppTheme.FontSize.xs))
                .foregroundStyle(AppTheme.Text.tertiaryColor)
                .lineLimit(3)
            HStack {
                Button("Approve") { suggestionStatuses[suggestion.id] = "approved" }
                Button("Skip") { suggestionStatuses[suggestion.id] = "skipped" }
            }
            .font(.system(size: AppTheme.FontSize.sm))
        }
        .padding(AppTheme.Spacing.sm)
        .background(AppTheme.Background.raisedColor.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.sm))
    }

    private func loadBootstrap() async {
        do {
            let bootstrap = try await FrameCueAPIClient.fetchBootstrap()
            stylePacks = bootstrap.stylePacks
            if let first = stylePacks.first {
                stylePackId = first.id
            }
        } catch {
            statusMessage = "Bootstrap failed: \(error.localizedDescription). Is `npm run dev:api` running?"
        }
    }

    private func generatePlan() async {
        isLoading = true
        defer { isLoading = false }
        let projectId = editor.projectId ?? "lighttable-\(UUID().uuidString.prefix(8))"
        let segments = parseTranscript(projectId: projectId)
        do {
            let response = try await FrameCueAPIClient.createPlan(
                projectId: projectId,
                stylePackId: stylePackId,
                editorialMode: editorialMode,
                transcriptSegments: segments
            )
            suggestions = response.plan.suggestions
            suggestionStatuses = [:]
            planningSource = response.metadata?.planningSource ?? "unknown"
            statusMessage = "\(suggestions.count) suggestion(s) ready for review."
        } catch {
            statusMessage = "Plan failed: \(error.localizedDescription)"
        }
    }

    private func parseTranscript(projectId: String) -> [FrameCueAPIClient.TranscriptSegmentPayload] {
        let lines = transcriptText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.enumerated().map { index, line in
            let start = index * 5
            let end = start + 5
            return FrameCueAPIClient.TranscriptSegmentPayload(
                id: "seg_\(index + 1)",
                projectId: projectId,
                startTime: formatTime(start),
                endTime: formatTime(end),
                text: line,
                speaker: "Speaker",
                confidence: 0.9
            )
        }
    }

    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%02d:%02d", m, s)
    }
}
