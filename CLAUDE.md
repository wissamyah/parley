# Parley

Local macOS voice dictation app (SwiftUI, Swift Package, macOS 14+, Apple Silicon).

- Speech-to-text runs on-device (`Core/Transcriber.swift`): Parakeet Ultra via FluidAudio by default, or Whisper via WhisperKit. Models download to `~/Library/Application Support/Parley/Models`.
- Text cleanup and Command Mode use OpenRouter (`AI/OpenRouterClient.swift`, prompts in `AI/TextPolisher.swift`). The key is kept in the Keychain.
- Flow: `HotkeyManager` → `DictationController` → `AudioRecorder` → `Transcriber` → `TextPolisher` → `TextInserter` (paste with ⌘V, then restore the clipboard).
- Live text while speaking: `Core/LivePreview.swift` re-transcribes the recent audio a few times a second; `Core/LiveField.swift` types the settled words into the focused field and later swaps them for the final text. It must only change text it typed and has just verified through Accessibility; otherwise the caption in the notch/pill is used. The final text always comes from a fresh pass over the full recording.
- UI: floating pill `UI/Pill.swift`, main window `UI/MainView.swift` with one view per sidebar section.
- Colours come from `UI/Theme.swift`: use `Theme.accent` / `Theme.accentColor` (or `@Environment(\.accentTheme)` where a `Color` is needed), never hardcoded accent colours. New windows need `.themed()` at their root.
- Third-party licenses: list new dependencies or models in `THIRD_PARTY_NOTICES.md`; `build.sh` bundles their license texts into the app.
- Data lives as JSON in `~/Library/Application Support/Parley`; settings in UserDefaults (`Stores/Settings.swift`).

## Build and run

    scripts/build.sh release --install --run   # builds build/Parley.app, copies to /Applications, launches
    swift build                                 # quick compile check
    scripts/make-dmg.sh                         # builds build/Parley.dmg for sharing (Apple silicon, no certificate)
    swift run Parley --render docs/images       # redraws the README demo (UI/Demo.swift); keep only demo.gif
    scripts/make-icon.sh                        # rebuilds Resources/AppIcon.icns from Resources/AppIcon.png

Builds are signed with a self-signed "Parley Local" certificate in the login keychain, or the identity named in
`PARLEY_SIGN_IDENTITY` (it shows as "not trusted", which is fine). Its signature stays the same between builds, so Accessibility permission sticks.
If that certificate is missing, build.sh falls back to ad-hoc signing and permissions reset on every rebuild.

## Release

To release: update the version in `Resources/Info.plist` and `CHANGELOG.md`, then push a tag such as `v0.1.0`.
`.github/workflows/release.yml` builds the download and makes a draft release. The download needs Xcode 27 or later. `build.sh` puts Apple's
`libswiftCompatibilitySpan.dylib` in the app for macOS 14 and 15: never sign that file again, or it won't load.
