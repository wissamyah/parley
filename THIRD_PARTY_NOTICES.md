# Third-party notices

Parley is MIT licensed (see [LICENSE](LICENSE)). It is built on the open-source work below.
Built copies of the app include the full license and NOTICE texts of every library in
`Parley.app/Contents/Resources/ThirdPartyLicenses.txt` (Settings › Acknowledgements).

## Libraries

Fetched by Swift Package Manager and compiled into the app.

| Library | License | Source |
| --- | --- | --- |
| WhisperKit | MIT | https://github.com/argmaxinc/WhisperKit |
| FluidAudio | Apache-2.0 | https://github.com/FluidInference/FluidAudio |
| swift-transformers | Apache-2.0 | https://github.com/huggingface/swift-transformers |
| swift-jinja | Apache-2.0 | https://github.com/huggingface/swift-jinja |
| swift-argument-parser | Apache-2.0 | https://github.com/apple/swift-argument-parser |
| swift-asn1 | Apache-2.0 | https://github.com/apple/swift-asn1 |
| swift-collections | Apache-2.0 | https://github.com/apple/swift-collections |
| swift-crypto | Apache-2.0 | https://github.com/apple/swift-crypto |
| yyjson | MIT | https://github.com/ibireme/yyjson |

The app also includes a small part of the Swift runtime (`libswiftCompatibilitySpan.dylib`) for macOS versions
before 26. License: Apache-2.0 with Runtime Library Exception, https://github.com/swiftlang/swift

## Speech models

Not part of this repository or the app. Parley downloads the model you choose from Hugging Face
on first use, into `~/Library/Application Support/Parley/Models`.

**Parakeet Ultra** (the default)
- Core ML conversion: [FluidInference/parakeet-ultra-coreml](https://huggingface.co/FluidInference/parakeet-ultra-coreml)
- Post-trained by moondream: [moondream/parakeet-ultra](https://huggingface.co/moondream/parakeet-ultra)
- Based on Parakeet TDT 0.6B v3 by NVIDIA: [nvidia/parakeet-tdt-0.6b-v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3)
- License: [Creative Commons Attribution 4.0 (CC-BY-4.0)](https://creativecommons.org/licenses/by/4.0/). Parley uses the model unmodified.

**Whisper** (Large v3 Turbo, Small, Base, Tiny)
- Core ML conversions: [argmaxinc/whisperkit-coreml](https://huggingface.co/argmaxinc/whisperkit-coreml), MIT
- Original models by OpenAI: [openai/whisper](https://github.com/openai/whisper), MIT

## Services and trademarks

Text cleanup and Command Mode use [OpenRouter](https://openrouter.ai) with the user's own API key.
Parley is not affiliated with or endorsed by OpenRouter, NVIDIA, OpenAI, Apple, Argmax or any model
provider. Product and model names are trademarks of their owners and are used only to identify them.
