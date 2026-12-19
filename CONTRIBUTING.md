# Contributing to STIG Desk

Start with a small, reproducible issue. For a format bug, describe the producing tool, its version and the expected round trip. Only share minimal synthetic or publicly redistributable examples. Review file contents, metadata and screenshots before sharing.

## Development

Open `macstig.xcodeproj` and run the macstig scheme on My Mac. Keep parsing, validation and transformations in `macstig/Formats` free of UI dependencies. The app and Swift package compile the same files. Use the system libarchive interface in CArchive for ZIP input.

Run these checks from the repository root with full Xcode selected.

```sh
xcodebuild -project macstig.xcodeproj -scheme macstig -destination 'platform=macOS' CODE_SIGN_IDENTITY=- build
xcodebuild -workspace Formats.xcworkspace -scheme FormatTests -destination 'platform=macOS' test
```

## Pull requests

- Explain the affected workflow and what changed. Include test results and any manual steps that remain.
- Cover parsing changes with round trips and malformed inputs. Preserve unknown fields and surface conversion losses.
- Check UI changes in light and dark mode with the training checklist. Include accessibility labels and keyboard behavior.
- Keep the app offline. Never execute imported text, scan hosts or apply fixes.
- Check the staged diff for personal paths, signing identities, private targets and local build files. Document fixture provenance in NOTICE.md.
