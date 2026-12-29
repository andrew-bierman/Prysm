<p align="center"><img src="AppIcon.png" width="128" alt="Prysm icon"></p>

# Prysm

Prysm is a private AI chat app powered by Apple Intelligence on iPhone, iPad, and Mac. No account, no API key, no cloud server — your conversations stay on your device.

[![Download on the App Store](https://img.shields.io/badge/App%20Store-Download-blue.svg)](https://apps.apple.com/us/app/prysm-ai/id6754121721)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

## What's in it

- Streaming chat with custom instructions.
- Every chat is kept on your device until you delete it. Search, rename and reopen chats, or share one as a Markdown document.
- Follows the system's text size, and works with VoiceOver.
- Structured generators: recipes, books, travel plans, stories, business ideas, emails, and product reviews.
- Long conversations are kept in context with a sliding window and automatic summaries.
- Model settings: temperature and max tokens.

## Requirements

- Xcode 26 or later (Swift 6.0)
- Device with Apple Intelligence support
- Deployment targets: iOS / iPadOS 26.0+, macOS 26.0+, visionOS 26.0+

## Build

```sh
git clone https://github.com/andrew-bierman/Prysm.git
cd Prysm
open Prysm.xcodeproj
```

Pick a destination in Xcode and run (`⌘R`), or build from the command line:

```sh
./build.sh iOS      # or macOS | visionOS | all
```

Architecture notes: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## License

MIT — see [LICENSE](LICENSE).
