import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var transcriber: Transcriber
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var micGranted = AudioRecorder.hasPermission
    @State private var axGranted = TextInserter.hasAccessibility
    @State private var practice = ""
    @FocusState private var practiceFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch step {
                case 0: welcome
                case 1: permissions
                case 2: apiKey
                default: tryIt
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step)

            HStack {
                HStack(spacing: 6) {
                    ForEach(0..<4) { i in
                        Capsule().fill(i == step ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.quaternary))
                            .frame(width: i == step ? 18 : 6, height: 6)
                    }
                }
                Spacer()
                if step > 0 { Button("Back") { withAnimation(.snappy) { step -= 1 } }.buttonStyle(.borderless) }
                Button(step == 3 ? "Start using Parley" : "Continue") {
                    if step == 3 { settings.hasOnboarded = true; dismiss() }
                    else { withAnimation(.snappy) { step += 1 } }
                }
                .buttonStyle(AccentButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(width: 620, height: 500)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            micGranted = AudioRecorder.hasPermission
            axGranted = TextInserter.hasAccessibility
        }
    }

    private var welcome: some View {
        VStack(spacing: 18) {
            AppLogo(size: 92)
            Text("Write at the speed of speech").font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Hold a key, talk, let go. Parley types clean, well-written text into whatever app you're using.\nSpeech is recognized on this Mac; only the text goes to your OpenRouter model for polishing.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 460)
        }
        .padding(30)
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Two permissions").font(.system(size: 24, weight: .bold, design: .rounded))
            Text("Parley needs these to hear you and to type for you.").foregroundStyle(.secondary)
            Card {
                SettingRow(title: "Microphone", detail: "To hear you while you hold the key.", symbol: "mic.fill") {
                    if micGranted { granted } else { Button("Allow") { Task { micGranted = await AudioRecorder.requestPermission(); if !micGranted { TextInserter.openMicrophoneSettings() } } } }
                }
            }
            Card {
                SettingRow(title: "Accessibility", detail: "To notice the dictation key in any app and to paste text where your cursor is. Turn on Parley in the list that opens.", symbol: "accessibility") {
                    if axGranted { granted } else { Button("Open Settings") { TextInserter.promptForAccessibility(); TextInserter.openAccessibilitySettings() } }
                }
            }
            Card {
                SettingRow(title: "Speech model", detail: modelText, symbol: "cpu") {
                    if transcriber.isReady { granted } else if case .downloading(let p) = transcriber.state { ProgressView(value: p).frame(width: 90) } else { ProgressView().controlSize(.small) }
                }
            }
        }
        .padding(30)
    }

    private var apiKey: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connect OpenRouter").font(.system(size: 24, weight: .bold, design: .rounded))
            Text("OpenRouter gives you access to Gemini, Claude, GPT and more through one key. Parley uses it to clean up your words and for Command Mode. You can skip this and get raw transcripts.")
                .foregroundStyle(.secondary)
            SecureField("Paste your key (sk-or-…)", text: $settings.apiKey)
                .textFieldStyle(.roundedBorder).controlSize(.large)
            Link("Create a key at openrouter.ai/keys →", destination: URL(string: "https://openrouter.ai/keys")!)
                .foregroundStyle(Theme.accentColor)
            Card {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Default models", systemImage: "sparkles").font(.headline)
                    Text("Dictation: \(settings.openRouterModel)\nCommand Mode: \(settings.commandModel)\nChange these any time in Settings.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .padding(30)
    }

    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Try it").font(.system(size: 24, weight: .bold, design: .rounded))
            HStack(spacing: 6) {
                Text("Click the box, hold")
                KeyCap(label: settings.trigger.shortLabel)
                Text("and say something like “um so I think we should meet at two, actually three, on Friday”.")
            }
            .font(.callout).foregroundStyle(.secondary)
            TextEditor(text: $practice)
                .focused($practiceFocused)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: practiceFocused ? 1.5 : 0.5))
                .frame(height: 150)
            if settings.trigger == .fn {
                Label("If fn opens the emoji picker, set System Settings › Keyboard › “Press 🌐 key to” › Do Nothing.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(30)
        .onAppear { practiceFocused = true }
    }

    private var granted: some View {
        Label("Done", systemImage: "checkmark.circle.fill").foregroundStyle(.green).labelStyle(.titleAndIcon).font(.callout.weight(.medium))
    }

    private var modelText: String {
        switch transcriber.state {
        case .ready: "Ready."
        case .downloading(let p): "Downloading once (\(Int(p * 100))%). It stays on this Mac."
        case .loading: "Loading, about a minute the first time."
        case .failed(let m): m
        case .notLoaded: "Starting…"
        }
    }
}
