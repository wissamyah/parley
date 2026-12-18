import SwiftUI
import Combine

/// The card at the bottom of the sidebar: which speech and AI models are in use, with quick menus to switch them,
/// and a strip showing whether Parley has the permissions it needs.
struct EngineFooter: View {
    @Binding var section: Section
    @EnvironmentObject var transcriber: Transcriber
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var controller: DictationController
    @State private var axGranted = TextInserter.hasAccessibility
    @State private var micGranted = AudioRecorder.hasPermission
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 2) {
                speechRow
                aiRow
            }
            .padding(4)

            Rectangle().fill(.separator.opacity(0.5)).frame(height: 0.5)

            permissionStrip
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
        }
        .frame(maxWidth: .infinity)
        .background(.background.opacity(0.35), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.separator.opacity(0.5), lineWidth: 0.5))
        .onReceive(timer) { _ in
            axGranted = TextInserter.hasAccessibility
            micGranted = AudioRecorder.hasPermission
        }
    }

    // MARK: Speech

    private var speechRow: some View {
        Menu {
            Picker("Speech model", selection: $settings.whisperModel) {
                ForEach(Transcriber.models) { m in
                    Text("\(m.title)  ·  \(m.size)").tag(m.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            if case .failed = transcriber.state {
                Button("Retry Loading Model", systemImage: "arrow.clockwise") { Task { await transcriber.load() } }
            }
            Button("Speech Settings…", systemImage: "gearshape") { section = .settings }
        } label: {
            EngineRow(symbol: "waveform",
                      label: "Speech",
                      value: speechTitle,
                      status: speechStatus,
                      tone: speechTone,
                      progress: downloadProgress)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help(Transcriber.models.first { $0.id == settings.whisperModel }?.detail ?? "")
    }

    private var speechTitle: String {
        Transcriber.models.first { $0.id == settings.whisperModel }?.title ?? settings.whisperModel
    }

    private var speechStatus: String {
        switch transcriber.state {
        case .ready: "Ready"
        case .downloading(let p): "\(Int(p * 100))%"
        case .loading: "Loading…"
        case .failed: "Failed"
        case .notLoaded: "Not loaded"
        }
    }

    private var speechTone: EngineRow.Tone {
        switch transcriber.state {
        case .ready: .ok
        case .downloading, .loading: .busy
        case .failed, .notLoaded: .warning
        }
    }

    private var downloadProgress: Double? {
        if case .downloading(let p) = transcriber.state { return p }
        return nil
    }

    // MARK: AI

    private var aiRow: some View {
        Menu {
            Toggle("AI Polishing", isOn: $settings.aiEnabled)
            Divider()
            modelSection("Dictation", selection: $settings.openRouterModel, suggestions: ModelPicker.fast)
            modelSection("Command Mode", selection: $settings.commandModel, suggestions: ModelPicker.smart)
            Divider()
            Button(settings.apiKey.isEmpty ? "Add OpenRouter Key…" : "More Models…", systemImage: "gearshape") { section = .settings }
        } label: {
            EngineRow(symbol: "sparkles",
                      label: "AI",
                      value: settings.aiEnabled ? Self.displayName(settings.openRouterModel) : "Off",
                      status: aiStatus,
                      tone: aiTone)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help("Dictation: \(settings.openRouterModel)\nCommand Mode: \(settings.commandModel)")
    }

    /// A checkable list of suggested models, plus the current one if it was picked from the full list in Settings.
    @ViewBuilder
    private func modelSection(_ title: String, selection: Binding<String>, suggestions: [String]) -> some View {
        let ids = suggestions.contains(selection.wrappedValue) ? suggestions : [selection.wrappedValue] + suggestions
        SwiftUI.Section(title) {
            Picker(title, selection: selection) {
                ForEach(ids, id: \.self) { id in Text(Self.displayName(id)).tag(id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
        .disabled(!settings.aiEnabled)
    }

    private var aiStatus: String {
        if !settings.aiEnabled { return "Raw text" }
        if settings.apiKey.isEmpty { return "No key" }
        if controller.lastAIError != nil { return "Error" }
        return "Connected"
    }

    private var aiTone: EngineRow.Tone {
        if !settings.aiEnabled { return .idle }
        if settings.apiKey.isEmpty || controller.lastAIError != nil { return .warning }
        return .ok
    }

    /// "google/gemini-3.8-flash" → "Gemini 3.8 Flash", without waiting for the OpenRouter model list.
    static func displayName(_ id: String) -> String {
        let base = id.split(separator: "/").last.map(String.init) ?? id
        let acronyms = ["gpt": "GPT", "glm": "GLM", "llama": "Llama", "o3": "o3", "o4": "o4"]
        return base.split(separator: ":").first.map(String.init)!
            .split(separator: "-")
            .map { w in acronyms[w.lowercased()] ?? (w.first.map { $0.uppercased() + w.dropFirst() } ?? "") }
            .joined(separator: " ")
    }

    // MARK: Permissions

    private var permissionStrip: some View {
        HStack(spacing: 6) {
            PermissionChip(title: "Mic", symbol: "mic.fill", granted: micGranted) {
                Task {
                    micGranted = await AudioRecorder.requestPermission()
                    if !micGranted { TextInserter.openMicrophoneSettings() }
                }
            }
            PermissionChip(title: "Accessibility", symbol: "accessibility", granted: axGranted) {
                TextInserter.promptForAccessibility()
                TextInserter.openAccessibilitySettings()
            }
            Spacer(minLength: 0)
        }
    }
}

/// One tappable model row: icon tile with a status dot, a small label, the model name and its status.
private struct EngineRow: View {
    enum Tone { case ok, busy, warning, idle }

    let symbol: String
    let label: String
    let value: String
    let status: String
    let tone: Tone
    var progress: Double? = nil
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tone == .idle ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tone == .idle ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Theme.accent)))
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().strokeBorder(.background, lineWidth: 1.5))
                        .offset(x: 2, y: 2)
                }

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(label.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(.tertiary)
                    Text("· " + status)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(tone == .warning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                }
                Text(value)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .truncationMode(.tail)
                if let progress {
                    ProgressView(value: progress).controlSize(.mini).tint(Theme.accentColor)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
                .opacity(hovering ? 1 : 0.6)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.quaternary.opacity(hovering ? 0.6 : 0)))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }

    private var dotColor: Color {
        switch tone {
        case .ok: .green
        case .busy: .yellow
        case .warning: .orange
        case .idle: .gray
        }
    }
}

/// A small capsule showing one permission; tapping it asks for the permission when it's missing.
private struct PermissionChip: View {
    let title: String
    let symbol: String
    let granted: Bool
    let fix: () -> Void

    var body: some View {
        Button { if !granted { fix() } } label: {
            HStack(spacing: 4) {
                Image(systemName: granted ? "checkmark" : "exclamationmark")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(granted ? Color.green : Color.orange)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(granted ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(granted ? AnyShapeStyle(.quaternary.opacity(0.5)) : AnyShapeStyle(Color.orange.opacity(0.14))))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(granted ? "\(title) permission granted" : "Click to grant \(title) permission")
        .accessibilityLabel("\(title) \(granted ? "granted" : "needed")")
    }
}
