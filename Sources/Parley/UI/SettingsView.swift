import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var transcriber: Transcriber
    @EnvironmentObject var controller: DictationController
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var keyStatus: KeyStatus = .unknown
    @State private var models: [OpenRouterClient.ModelInfo] = []
    @State private var mics = AudioRecorder.availableMics()
    @State private var axGranted = TextInserter.hasAccessibility
    @State private var micGranted = AudioRecorder.hasPermission
    @State private var showKey = false

    enum KeyStatus: Equatable { case unknown, checking, ok(Double?), bad(String) }

    var body: some View {
        Page(title: "Settings", subtitle: "Parley works in every app. Tune how it listens and writes.") {
            group("Permissions", symbol: "lock.shield") {
                SettingRow(title: "Microphone", detail: micGranted ? "Parley can hear you while you hold the key." : "Needed to hear you.", symbol: "mic.fill") {
                    PermissionControl(granted: micGranted) {
                        Task {
                            micGranted = await AudioRecorder.requestPermission()
                            if !micGranted { TextInserter.openMicrophoneSettings() }
                        }
                    }
                }
                Divider()
                SettingRow(title: "Accessibility",
                           detail: axGranted ? "Parley can see the dictation key and type into apps."
                                             : "Needed for the dictation key and to type into other apps. Turn Parley on in the list that opens.",
                           symbol: "accessibility") {
                    PermissionControl(granted: axGranted) {
                        TextInserter.promptForAccessibility()
                        TextInserter.openAccessibilitySettings()
                    }
                }
            }

            group("Shortcut", symbol: "keyboard") {
                SettingRow(title: "Dictation key", detail: "Hold to talk. Add \(settings.trigger == .controlOption ? "⇧" : "⌃") for Command Mode.", symbol: "keyboard") {
                    Dropdown(selection: $settings.trigger, options: DictationTrigger.allCases.map { ($0, $0.title) })
                }
                if settings.trigger == .fn {
                    Tip(text: "In System Settings › Keyboard, set “Press 🌐 key to” to “Do Nothing” so fn doesn't open the emoji picker.")
                }
                Divider()
                SettingRow(title: "Double-tap for hands-free", detail: "Tap the key twice to keep listening without holding it.", symbol: "hand.raised") {
                    Toggle("", isOn: $settings.doubleTapHandsFree).labelsHidden().toggleStyle(.switch)
                }
            }

            group("AI", symbol: "sparkles") {
                SettingRow(title: "AI polishing", detail: "Removes filler words, fixes punctuation, applies your style and dictionary. Off types the raw transcript.", symbol: "sparkles") {
                    Toggle("", isOn: $settings.aiEnabled).labelsHidden().toggleStyle(.switch)
                }
                if let err = controller.lastAIError, settings.aiEnabled {
                    Tip(text: "Last dictation was typed without polishing: \(err)", warning: true)
                }
                Divider()
                SettingRow(title: "OpenRouter key", detail: keyDetail, symbol: "key.fill") {
                    HStack(spacing: 8) {
                        KeyField(text: $settings.apiKey, reveal: $showKey)
                        Button(keyStatus == .checking ? "Checking…" : "Verify") { Task { await checkKey() } }
                            .buttonStyle(.pill)
                            .disabled(settings.apiKey.isEmpty || keyStatus == .checking)
                    }
                }
                HStack {
                    Spacer().frame(width: 40)
                    Link(destination: URL(string: "https://openrouter.ai/keys")!) {
                        Label("Get a key at openrouter.ai", systemImage: "arrow.up.forward.square")
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.accentColor)
                }
                Divider()
                SettingRow(title: "Dictation model", detail: "Runs on every dictation. Pick something fast.", symbol: "bolt.fill") {
                    ModelPicker(selection: $settings.openRouterModel, models: models, suggestions: ModelPicker.fast)
                }
                SettingRow(title: "Command Mode model", detail: "Rewrites selections and writes on request. Pick something smart.", symbol: "brain") {
                    ModelPicker(selection: $settings.commandModel, models: models, suggestions: ModelPicker.smart)
                }
                Divider()
                SettingRow(title: "Remove filler words", detail: "um, uh, like, you know…", symbol: "scissors") {
                    Toggle("", isOn: $settings.removeFillers).labelsHidden().toggleStyle(.switch)
                }
                SettingRow(title: "Skip AI for short phrases", detail: "Quick replies like “Sounds good, see you tomorrow” are typed right away, cleaned up on your Mac.", symbol: "hare.fill") {
                    Toggle("", isOn: $settings.skipAIForShortPhrases).labelsHidden().toggleStyle(.switch)
                }
                SettingRow(title: "Use text around the cursor", detail: "Reads the text just before your cursor so new text continues it. Only text is sent, never audio.", symbol: "text.cursor") {
                    Toggle("", isOn: $settings.useScreenContext).labelsHidden().toggleStyle(.switch)
                }
            }

            group("Speech recognition", symbol: "waveform") {
                SettingRow(title: "Speech model", detail: modelDetail, symbol: "cpu") {
                    Dropdown(selection: $settings.whisperModel,
                             options: Transcriber.models.map { ($0.id, "\($0.title) · \($0.size)") })
                }
                if case .downloading(let p) = transcriber.state {
                    HStack(spacing: 10) {
                        ProgressView(value: p).tint(Theme.accentColor)
                        Text("\(Int(p * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(.leading, 40)
                }
                if case .failed(let msg) = transcriber.state {
                    HStack {
                        Tip(text: msg, warning: true)
                        Button("Retry") { Task { await transcriber.load() } }.buttonStyle(.pill)
                    }
                }
                Divider()
                SettingRow(title: "Language", detail: "Auto-detect handles switching between languages.", symbol: "globe") {
                    Dropdown(selection: $settings.language, options: Languages.all.map { ($0.code, $0.name) })
                }
                SettingRow(title: "Microphone", detail: "Which input Parley listens to.", symbol: "mic") {
                    Dropdown(selection: $settings.microphoneID, options: [("", "System default")] + mics.map { ($0.id, $0.name) })
                }
            }

            group("Behaviour", symbol: "slider.horizontal.3") {
                SettingRow(title: "Sounds", detail: "Short chime when dictation starts and stops.", symbol: "speaker.wave.2.fill") {
                    Toggle("", isOn: $settings.playSounds).labelsHidden().toggleStyle(.switch)
                }
                SettingRow(title: "Mute audio while dictating", detail: "Silences music and videos while you speak.", symbol: "speaker.slash.fill") {
                    Toggle("", isOn: $settings.muteMediaWhileDictating).labelsHidden().toggleStyle(.switch)
                }
                SettingRow(title: "Show words as you speak", detail: liveTextDetail, symbol: "text.word.spacing") {
                    Dropdown(selection: $settings.liveText, options: LiveTextMode.allCases.map { ($0, $0.title) })
                }
                SettingRow(title: "Status indicator", detail: "Grows out of the MacBook notch. Screens without one use the pill.", symbol: "rectangle.topthird.inset.filled") {
                    Dropdown(selection: $settings.indicatorStyle, options: IndicatorStyle.allCases.map { ($0, $0.title) })
                }
                SettingRow(title: settings.indicatorStyle == .notch ? "Click to start when idle" : "Show pill when idle",
                           detail: settings.indicatorStyle == .notch
                               ? "Hover the notch (or the pill on screens without one) and click to dictate."
                               : "A small bar at the bottom of the screen. Click it to start.",
                           symbol: "capsule.fill") {
                    Toggle("", isOn: $settings.showPillWhenIdle).labelsHidden().toggleStyle(.switch)
                }
                SettingRow(title: "Restore clipboard after pasting", detail: "Puts back whatever you had copied.", symbol: "doc.on.clipboard") {
                    Toggle("", isOn: $settings.restoreClipboard).labelsHidden().toggleStyle(.switch)
                }
                SettingRow(title: "Keep history", detail: "Saved on this Mac only.", symbol: "clock.fill") {
                    Toggle("", isOn: $settings.keepHistory).labelsHidden().toggleStyle(.switch)
                }
                SettingRow(title: "Open at login", symbol: "power") {
                    Toggle("", isOn: $launchAtLogin).labelsHidden().toggleStyle(.switch)
                        .onChange(of: launchAtLogin) { _, on in LaunchAtLogin.set(on) }
                }
            }

            group("Appearance", symbol: "paintpalette") {
                SettingRow(title: "Accent colour", detail: "Used for buttons, highlights and Command Mode.", symbol: "paintpalette.fill") {
                    EmptyView()
                }
                AccentPicker(selection: $settings.accentTheme)
                    .padding(.leading, 40)
                    .padding(.bottom, 4)
                Divider()
                SettingRow(title: "Appearance", detail: "Light, dark, or match your Mac.", symbol: "circle.lefthalf.filled") {
                    Picker("", selection: $settings.appearance) {
                        ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 220)
                }
            }

            HStack(spacing: 10) {
                Button("Show Onboarding", systemImage: "sparkles.rectangle.stack") { settings.hasOnboarded = false }
                    .buttonStyle(.pill)
                Button("Open Data Folder", systemImage: "folder") { NSWorkspace.shared.open(DataStore.folder) }
                    .buttonStyle(.pill)
                if let licenses = Bundle.main.url(forResource: "ThirdPartyLicenses", withExtension: "txt") {
                    Button("Acknowledgements", systemImage: "doc.text") { NSWorkspace.shared.open(licenses) }
                        .buttonStyle(.pill)
                        .help("Licenses of the open-source libraries and speech models Parley uses")
                }
                Spacer()
                Text("Parley \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                    .font(.caption).foregroundStyle(.tertiary)
            }
        }
        .task { models = (try? await OpenRouterClient.listModels()) ?? [] }
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            axGranted = TextInserter.hasAccessibility
            micGranted = AudioRecorder.hasPermission
        }
    }

    private var keyDetail: String {
        switch keyStatus {
        case .unknown: settings.apiKey.isEmpty ? "Not set. Dictation will type raw transcripts." : "Stored in your Keychain."
        case .checking: "Checking with OpenRouter…"
        case .ok(let credit): credit.map { "Key works · $\(String(format: "%.2f", $0)) credit left" } ?? "Key works."
        case .bad(let m): m
        }
    }

    private var liveTextDetail: String {
        switch settings.liveText {
        case .field: "Typed where your cursor is, then replaced by the polished text. Terminals and some apps use the notch or pill."
        case .indicator: "A live caption. Only the polished text goes into the app."
        case .off: "Text appears once you finish speaking."
        }
    }

    private var modelDetail: String { Transcriber.models.first { $0.id == settings.whisperModel }?.detail ?? "" }

    private func checkKey() async {
        keyStatus = .checking
        do { keyStatus = .ok(try await OpenRouterClient(apiKey: settings.apiKey).verifyKey()) }
        catch { keyStatus = .bad(error.localizedDescription) }
    }

    private func group<C: View>(_ title: String, symbol: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            Card { VStack(alignment: .leading, spacing: 10) { content() } }
        }
    }
}

private struct Tip: View {
    let text: String
    var warning = false
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: warning ? "exclamationmark.triangle.fill" : "lightbulb.fill")
                .font(.system(size: 11))
                .foregroundStyle(warning ? AnyShapeStyle(.orange) : AnyShapeStyle(Theme.accent))
            Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(warning ? AnyShapeStyle(Color.orange.opacity(0.08)) : AnyShapeStyle(Theme.accentColor.opacity(0.08)),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(.leading, 40)
    }
}

/// A row of accent swatches; the chosen one gets a ring and a checkmark.
private struct AccentPicker: View {
    @Binding var selection: AccentTheme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AccentTheme.allCases) { theme in
                Swatch(theme: theme, selected: theme == selection) {
                    withAnimation(.easeInOut(duration: 0.25)) { selection = theme }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private struct Swatch: View {
        let theme: AccentTheme
        let selected: Bool
        let action: () -> Void
        @State private var hovering = false

        var body: some View {
            Button(action: action) {
                VStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .strokeBorder(selected ? theme.color : .clear, lineWidth: 2)
                            .frame(width: 38, height: 38)
                        Circle()
                            .fill(theme.gradient)
                            .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                            .frame(width: 28, height: 28)
                            .shadow(color: theme.color.opacity(hovering || selected ? 0.4 : 0), radius: 5, y: 2)
                        if selected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(.white)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .scaleEffect(hovering && !selected ? 1.06 : 1)
                    Text(theme.title)
                        .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? .primary : .secondary)
                }
                .frame(width: 58)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(theme == .system ? "Follow the accent colour in System Settings" : theme.title)
            .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
            .accessibilityLabel("\(theme.title) accent")
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

/// The API key field with a built-in show/hide toggle, styled like the search field.
private struct KeyField: View {
    @Binding var text: String
    @Binding var reveal: Bool
    @FocusState private var focused: Bool
    @State private var hoveringEye = false
    @Environment(\.accentTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "key.horizontal.fill")
                .font(.system(size: 11))
                .foregroundStyle(focused ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary))
            Group {
                if reveal { TextField("sk-or-…", text: $text) } else { SecureField("sk-or-…", text: $text) }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 12.5, design: .monospaced))
            .focused($focused)

            Button { reveal.toggle() } label: {
                Image(systemName: reveal ? "eye.slash.fill" : "eye.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(hoveringEye ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .frame(width: 24, height: 22)
                    .background(hoveringEye ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentShape(Rectangle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .help(reveal ? "Hide key" : "Show key")
            .onHover { hoveringEye = $0 }
        }
        .padding(.leading, 11).padding(.trailing, 4)
        .frame(width: 250, height: 32)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(focused ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.separator.opacity(0.7)), lineWidth: focused ? 1.5 : 0.75))
        .shadow(color: theme.color.opacity(focused ? 0.18 : 0), radius: 10, y: 3)
        .animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// A searchable OpenRouter model picker with curated suggestions on top.
struct ModelPicker: View {
    @Binding var selection: String
    let models: [OpenRouterClient.ModelInfo]
    let suggestions: [String]
    @State private var open = false
    @State private var query = ""
    @State private var hovering = false

    static let fast = ["google/gemini-3.8-flash", "google/gemini-3.5-flash-lite", "anthropic/claude-haiku-5.5", "openai/gpt-4.1-mini", "meta-llama/llama-3.3-70b-instruct"]
    static let smart = ["anthropic/claude-sonnet-5.5", "anthropic/claude-opus-5.5", "openai/gpt-6.2-sol", "google/gemini-3.1-pro-preview", "openai/gpt-5"]

    /// False once the live list has loaded and doesn't contain the current choice.
    private var isAvailable: Bool { models.isEmpty || models.contains { $0.id == selection } }

    var body: some View {
        Button { open.toggle() } label: {
            DropdownLabel(title: models.first { $0.id == selection }?.name ?? selection,
                          symbol: isAvailable ? nil : "exclamationmark.triangle.fill",
                          hovering: hovering, width: 220)
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
        .help(isAvailable ? selection : "\(selection) is not available on OpenRouter any more. Pick another model.")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                SearchPill(text: $query, placeholder: "Search models or paste an ID", width: nil, shortcut: false)
                    .onSubmit { if !query.isEmpty { selection = query; open = false } }
                List {
                    if query.isEmpty {
                        SwiftUI.Section("Suggested") {
                            ForEach(suggestions.filter { id in models.isEmpty || models.contains { $0.id == id } }, id: \.self) { id in
                                let m = models.first { $0.id == id }
                                row(id: id, name: m?.name, price: m?.promptPricePerMillion)
                            }
                        }
                    }
                    SwiftUI.Section(query.isEmpty ? "All models" : "Results") {
                        ForEach(filtered) { m in row(id: m.id, name: m.name, price: m.promptPricePerMillion) }
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
            .padding(12)
            .frame(width: 400, height: 440)
        }
    }

    private var filtered: [OpenRouterClient.ModelInfo] {
        let base = models.filter { !$0.id.hasSuffix(":batch") }
        return query.isEmpty ? base : base.filter { $0.id.localizedCaseInsensitiveContains(query) || $0.name.localizedCaseInsensitiveContains(query) }
    }

    private func row(id: String, name: String?, price: Double?) -> some View {
        Button { selection = id; open = false } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name ?? id).font(.system(size: 12.5, weight: .medium))
                    Text(id).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
                }
                Spacer()
                if let price {
                    Text(price == 0 ? "free" : String(format: "$%.2f/M", price))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.quaternary.opacity(0.6), in: Capsule())
                }
                if id == selection { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
