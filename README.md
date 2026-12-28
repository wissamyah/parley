# Parley

Voice dictation for macOS. Hold a key, speak, let go, and the text appears at your cursor in any app.

Speech recognition runs on your Mac, with NVIDIA's Parakeet model through [FluidAudio](https://github.com/FluidInference/FluidAudio) by default, or OpenAI's Whisper through [WhisperKit](https://github.com/argmaxinc/WhisperKit). Your audio never leaves the machine. If you add an [OpenRouter](https://openrouter.ai) API key, an AI model also cleans up the text: punctuation, filler words, self-corrections, lists, and a tone that suits the app you're typing into. Without a key, Parley types the raw transcript.

## Features

- **Push-to-talk:** hold the dictation key, speak, release.
- **Hands-free:** double-tap the key to keep recording, tap again to finish. Esc cancels.
- **Words as you speak:** text appears in the field while you talk, then the polished version replaces it. Where that isn't possible (terminals, password fields, when text is selected), a live caption shows in the notch or pill. Change or turn it off in Settings.
- **Command Mode:** hold the key with ⌃ Control to rewrite the selected text ("make this more formal", "translate to French") or to write something new.
- **Dictionary:** names and jargon spelled your way. Parley can learn them when you fix a word after dictating.
- **Snippets:** say a short trigger like "my calendar link" and get the full text.
- **Tone per app:** for example formal in email and casual in chat.
- **History and stats**, kept on your Mac.
- **Themes:** pick an accent colour and light or dark mode in Settings.

## Requirements

- macOS 14 or later
- Apple Silicon (M1 or later)
- Xcode command line tools with Swift 6 (`xcode-select --install`)
- Optional: an OpenRouter API key, for AI cleanup and Command Mode

## Build and run

```bash
git clone https://github.com/wissamyah/parley.git
cd parley
scripts/build.sh release --install --run
```

This builds `build/Parley.app`, copies it to `/Applications` and launches it. `swift build` alone is a quick compile check.

On first launch Parley downloads the speech model (Parakeet Ultra, about 600 MB) from Hugging Face to `~/Library/Application Support/Parley/Models`. You can switch to a Whisper model in Settings.

### Code signing and permissions

macOS ties the Accessibility permission to the app's signature. `build.sh` signs with the first identity it finds:

1. The certificate named in the `PARLEY_SIGN_IDENTITY` environment variable, or one named **"Parley Local"** in your login keychain
2. An Apple Development or Developer ID certificate
3. Ad-hoc signing

With ad-hoc signing the signature changes on every build, so macOS asks for Accessibility again each time. To avoid that, create a self-signed certificate once: open Keychain Access, choose **Keychain Access → Certificate Assistant → Create a Certificate…**, name it `Parley Local`, and set the type to **Code Signing**. It shows as "not trusted", which is fine for local builds.

## Permissions

| Permission | Why |
| --- | --- |
| Microphone | To record while you hold the dictation key. |
| Accessibility | To detect the dictation key anywhere, type and paste the result, and read the text around your cursor. |

Parley watches the keyboard only to detect its own key and Esc. It does not record or store keystrokes.

## Privacy: what leaves your Mac

**Never sent:** your audio. Transcription happens on-device.

**Sent to OpenRouter, only if you add a key:**

- The transcript of what you said
- The name of the app you're typing into
- Your dictionary words and custom instructions
- In Command Mode, the selected text you asked it to change
- If **Settings → Use text around the cursor** is on (the default), up to 400 characters before your cursor for dictation and up to 1,500 for Command Mode. This can include anything on screen in that field, for example in a terminal. Turn it off if that matters to you.

OpenRouter passes the request to the model you picked. Their privacy policies apply to that data.

**Stored on your Mac:**

- History, dictionary and snippets as plain JSON files in `~/Library/Application Support/Parley`. History keeps up to 5,000 dictations and can be turned off in Settings.
- Your OpenRouter key in the macOS Keychain.
- Settings in UserDefaults.

When **Dictionary → Learn from my corrections** is on (the default), Parley rereads the field you dictated into 6 and 15 seconds afterwards to spot words you corrected.

While you speak, live text is transcribed on-device too. The app you're dictating into can see those provisional words before you finish, for example a site that saves drafts or shows typing indicators. Choose **In the notch or pill** in Settings to avoid that.

## Project layout

```
Sources/Parley/
  App/      App entry point and menu bar
  Core/     Hotkeys, recording, transcription, context, pasting
  AI/       OpenRouter client, prompts, correction learning
  Stores/   Settings, Keychain, JSON data store
  UI/       Floating pill, main window, settings, onboarding
scripts/    build.sh, make-icon.sh + clean-icon.swift (build AppIcon.icns from AppIcon.png)
Resources/  Info.plist, entitlements, app icon
```

The flow: `HotkeyManager` → `DictationController` → `AudioRecorder` → `Transcriber` → `TextPolisher` → `TextInserter`.

## License

Parley is MIT licensed. See [LICENSE](LICENSE).

It builds on open-source libraries (MIT and Apache-2.0) and downloads speech models with their own licenses: Parakeet (CC-BY-4.0, by NVIDIA, post-trained by moondream, converted by FluidInference) and Whisper (MIT, by OpenAI, converted by Argmax). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for credits and links. Built copies of the app include the full license texts under Settings › Acknowledgements.

Parley is not affiliated with OpenRouter, NVIDIA, OpenAI or Apple.
