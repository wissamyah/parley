<p align="center"><img src="docs/images/icon.png" width="128" alt="The Parley icon"></p>

<h1 align="center">Parley</h1>

<p align="center"><b>Hold a key, speak, let go. Clean text appears in any app on your Mac.</b></p>

<p align="center">
  <a href="https://github.com/wissamyah/parley/releases/latest"><img src="https://img.shields.io/github/v/release/wissamyah/parley?label=release" alt="Latest release"></a>
  <a href="https://github.com/wissamyah/parley/actions/workflows/ci.yml"><img src="https://github.com/wissamyah/parley/actions/workflows/ci.yml/badge.svg" alt="Build"></a>
  <a href="#get-started"><img src="https://img.shields.io/badge/macOS-14%2B%20%28Apple%20silicon%29-blue" alt="macOS 14 or later, Apple silicon"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://github.com/wissamyah/parley/releases/latest/download/Parley.dmg"><b>Download for Mac</b></a>
  &nbsp;|&nbsp; <a href="#get-started">Get started</a>
  &nbsp;|&nbsp; <a href="#using-it">Using it</a>
  &nbsp;|&nbsp; <a href="#privacy-what-leaves-your-mac">Privacy</a>
  &nbsp;|&nbsp; <a href="#contributing">Contributing</a>
</p>

<p align="center"><img src="docs/images/demo.gif" width="860" alt="Someone holds the fn key and says: Um, so can we move lunch to one, actually make it one thirty, and I'll, uh, book the table. The words appear in an email as they talk, then become: Can we move lunch to 1:30? I'll book the table. Then they select it, say: Make this more formal, and it is rewritten."></p>

<p align="center"><sub>The real pill, drawn by the app, with an example message. Waiting times are shortened.</sub></p>

- **Your voice stays on your Mac.** Speech recognition runs on the device. Audio is never sent anywhere.
- **It writes what you meant.** With your own [OpenRouter](https://openrouter.ai) key, an AI model fixes punctuation, drops the "um" and follows you when you change your mind. Without a key, you get the plain transcript.
- **It works where you type.** Mail, chat, documents, code editors: wherever the cursor is.

## Get started

You need a Mac with Apple silicon (M1 or later) and macOS 14 or later.

1. **[Download Parley.dmg](https://github.com/wissamyah/parley/releases/latest/download/Parley.dmg)**, open it and drag Parley onto Applications.
2. **Open it.** The app is not notarized by Apple yet, so the first time macOS says it cannot check it. Choose **Done**, open System Settings, Privacy & Security, and choose **Open Anyway** near the bottom. You do this once for each version.
3. **Allow two permissions.** The first window helps you:

   | Permission | Why |
   | --- | --- |
   | Microphone | To record while you hold the dictation key |
   | Accessibility | To detect the dictation key anywhere, type and paste the result, and read the text around your cursor |

4. **Wait for the speech model.** Parley downloads it once, about 600 MB, from Hugging Face.
5. **Add a key if you like.** An [OpenRouter key](https://openrouter.ai/keys) turns on AI cleanup and Command Mode. Give it a credit limit there.
6. **Click into any text field, hold `fn` and talk.**

To check the download, compare the output of `shasum -a 256 ~/Downloads/Parley.dmg` with the `.sha256` file on the [release page](https://github.com/wissamyah/parley/releases/latest).

### Or build it yourself

You need Xcode command line tools with Swift 6.1 or later (`xcode-select --install`).

```bash
git clone https://github.com/wissamyah/parley.git
cd parley
scripts/build.sh release --install --run
```

This builds `build/Parley.app`, copies it to `/Applications` and launches it. `swift build` alone is a quick compile check.

## Using it

| To | Do this |
| --- | --- |
| Dictate | Hold the dictation key (`fn`, or another one you choose), speak, release |
| Keep your hands free | Double-tap the key, talk, then tap once to finish |
| Change selected text | Select it, hold the key with ⌃ Control and say what you want: "make this more formal", "translate to French" |
| Write something new | Hold the key with ⌃ Control, with nothing selected, and ask for it |
| Cancel | Press Esc |

Parley also has:

- **Words as you speak.** Text appears in the field while you talk, then the polished version replaces it. Where that isn't possible (terminals, password fields, when text is selected), a live caption shows in the notch or pill. Change it or turn it off in Settings.
- **A dictionary.** Names and jargon spelled your way. Parley can learn them when you fix a word after dictating.
- **Snippets.** Say a short trigger like "my calendar link" and get the full text.
- **A tone for each app.** For example formal in email and casual in chat.
- **A choice of speech models.** NVIDIA's Parakeet through [FluidAudio](https://github.com/FluidInference/FluidAudio) by default, for English and 24 European languages. OpenAI's Whisper through [WhisperKit](https://github.com/argmaxinc/WhisperKit) covers 99, including Arabic and Asian languages.
- **History and stats**, kept on your Mac.
- **Themes.** Pick an accent colour and light or dark mode.

## Privacy: what leaves your Mac

Parley watches the keyboard only to detect its own key and Esc. It does not record or store keystrokes.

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

## Known limits

- Apple silicon only. The speech models need it.
- The default model does not know Arabic or Asian languages. Choose a Whisper model for those.
- AI cleanup can change a meaning. Read important text before you send it.
- The download has no Apple certificate, so macOS may ask for the permissions again after an update.

## For developers

### Code signing and permissions

macOS ties the Accessibility permission to the app's signature. `build.sh` signs with the first identity it finds:

1. The certificate named in the `PARLEY_SIGN_IDENTITY` environment variable, or one named **"Parley Local"** in your login keychain
2. An Apple Development or Developer ID certificate
3. Ad-hoc signing

With ad-hoc signing the signature changes on every build, so macOS asks for Accessibility again each time. To avoid that, create a self-signed certificate once: open Keychain Access, choose **Keychain Access → Certificate Assistant → Create a Certificate…**, name it `Parley Local`, and set the type to **Code Signing**. It shows as "not trusted", which is fine for local builds.

### Project layout

```
Sources/Parley/
  App/      App entry point and menu bar
  Core/     Hotkeys, recording, transcription, context, pasting
  AI/       OpenRouter client, prompts, correction learning
  Stores/   Settings, Keychain, JSON data store
  UI/       Floating pill, main window, settings, onboarding
scripts/    build.sh, make-dmg.sh (the download), make-icon.sh + clean-icon.swift (build AppIcon.icns from AppIcon.png)
Resources/  Info.plist, entitlements, app icon
```

The flow: `HotkeyManager` → `DictationController` → `AudioRecorder` → `Transcriber` → `TextPolisher` → `TextInserter`.

## Contributing

Bug reports, ideas and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md), and please follow the [code of conduct](CODE_OF_CONDUCT.md). Report security problems privately, as described in [SECURITY.md](SECURITY.md).

## License

Parley is MIT licensed. See [LICENSE](LICENSE).

It builds on open-source libraries (MIT and Apache-2.0) and downloads speech models with their own licenses: Parakeet (CC-BY-4.0, by NVIDIA, post-trained by moondream, converted by FluidInference) and Whisper (MIT, by OpenAI, converted by Argmax). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for credits and links. Built copies of the app include the full license texts under Settings › Acknowledgements.

Parley is not affiliated with OpenRouter, NVIDIA, OpenAI or Apple.
