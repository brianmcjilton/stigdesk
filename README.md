# STIG Desk

**An offline STIG viewer and checklist editor for macOS.** Browse DISA Security Technical Implementation Guides (STIGs), document findings for an asset, and exchange checklists without sending assessment data to a service.

Built with SwiftUI and Swift Charts. Runs on macOS 14 or later. Independent project, unaffiliated with DISA. STIG Desk reads assessment results and never runs checks or remediation commands.

![Checklist rules with four review statuses in light and dark mode](Examples/Rule-status.png)

## Build and run

This is a source distribution. The project was tested on Apple silicon with **Xcode 27.3**. Use a version of Xcode that supports the included `project.xcproj` format. No package downloads are required.

```sh
git clone https://github.com/brianmcjilton/stigdesk.git
cd stigdesk
open macstig.xcodeproj
```

Choose the **macstig** scheme and **My Mac**, then press **⌘R**. The built app is named **STIG Desk**. For a local Release build from Terminal, run the following from the repository root.

```sh
xcodebuild -project macstig.xcodeproj -scheme macstig -configuration Release \
  -destination 'platform=macOS' -derivedDataPath .build/Xcode CODE_SIGN_IDENTITY=- build
open ".build/Xcode/Build/Products/Release/STIG Desk.app"
```

## Try a checklist

1. Press **⌘O** and select [Training-strict.cklb](Examples/Training-strict.cklb). It contains 20 rules across two truncated benchmarks.
2. Right-click a rule and choose a status. Add multiline evidence under **Finding Details** and **Comments**. Click a chart legend entry to filter the rules.
3. Press **⌘S** and choose a new location outside the repository. Reopen the file to inspect your edits.
4. To create your own checklist, import the [sample ZIP](Tests/Data/Library.zip) with **⌘I**, then press **⌘N** and select your benchmarks.

![Example status chart showing counts for all four review states](Examples/Checklist-status.png)

## What works

| Workflow | Support |
| --- | --- |
| Library | Import manual XCCDF XML and STIG ZIPs. Search, sort and filter rules. Read checks, fixes, discussion and CCIs. |
| Checklists | Edit multiple benchmarks for one asset, bulk edit filtered rules, and review severity overrides. |
| Exchange | Save CKLB, validate a separate CKLB 1.0 export, convert legacy CKL, import and export Viewer CSV, and print HTML reports. |
| Updates | Preview XCCDF results, merge checklist data and migrate findings between revisions. Inspect ambiguous matches and potential losses before applying. |
| Applicability | Build a local asset tree and export mapped documents as text or HTML. Collection JSON is specific to STIG Desk. |

**Keep the working copy.** Save retains extensions that DISA’s published schema can exclude, including STIG-level version data. Validated export lists omissions before writing. Use separate filenames and test the receiving tool with synthetic data first.

Official Viewer and STIG Manager interoperability still needs manual verification. Genuine SCC and OpenSCAP outputs need additional testing. CMRS XML and DISA collection interchange are pending. See the [acceptance matrix](Acceptance.md) for test coverage and limitations.

## Privacy and development

The sandboxed app uses local files and has no network entitlements. The library persists in the app container. Choose a non-synced destination for sensitive files. Never post real assessments, screenshots of production systems or credentials to GitHub.

Run `swift test` for the format suite. The optional official Viewer fixture test skips when no qualifying file is present. The [format code](macstig/Formats) is separate from SwiftUI.

[User guide](Guide.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md) · [Third-party notices](NOTICE.md)

## License

STIG Desk’s original code is licensed under the [Apache License 2.0](LICENSE). See [NOTICE.md](NOTICE.md) for the sources and terms of bundled data and test fixtures.
