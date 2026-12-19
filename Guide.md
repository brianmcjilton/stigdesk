# STIG Desk user guide

Native offline SwiftUI viewer and checklist editor for macOS 14 and later. The project was tested on Apple silicon. Its sandbox permits user-selected files and does not request network access. It never executes check or fix text.

## Try it

1. Launch **STIG Desk.app**. Use **Open** (⌘O) and select [the training CKLB](Examples/Training-strict.cklb) for a two-benchmark checklist. The first rule has an Open finding with a multiline detail and Unicode comment.
2. To start from source, use **Import STIGs** (⌘I) with [Library.zip](Tests/Data/Library.zip). Review and confirm the two truncated training benchmarks. Importing adds definitions to the local library, separate from the current checklist. Choose Rule Library to see all of them. Control-click a STIG to remove it.
3. Choose **New Checklist** (⌘N), supply a host, and select one revision per benchmark. Search by ID, CCI or text, filter by severity and status, and edit the detail pane. Bulk Edit acts on all filtered rules. Narrow the search to one rule for a single severity override.
4. **Save** (⌘S) prompts for a CKLB destination each time. Save before closing. Only the rule library persists automatically in the sandbox’s Application Support/macstig/Library.json. No cloud service, background scanner, automatic remediation or telemetry is involved.
5. **Export → Validated CKLB 1.0** writes a separate schema-checked projection. Inspect every omission and choose a different filename. Export leaves the working checklist unchanged. Use **Update** for results, merge, CSV or migration. Review the destination asset and proposed changes carefully. Use the compass for the Applicability Guide.

## Checklist notes

Press Return to insert a line break in Finding Details or Comments, including in Bulk Edit. Both editors use JetBrainsMonoNL-Regular when available and the system monospace font otherwise. Longer notes scroll within the editor.

## Checklist status

Right-click any checklist rule and choose a status under **Set Status**. The green check means Not A Finding, the charcoal slash means Not Applicable, the gray ring means Not Reviewed and the red exclamation mark means Open. If a status filter is active, changing the status can remove that row from view.

The sidebar chart counts the entire checklist when the asset is selected, or just one STIG when you select it. The total stays fixed during searches and filtering. Click a status in the legend to filter the rules and click it again to clear that filter. Edits update the counts immediately. If an imported file has an unsupported status, it appears separately as Unrecognized.

## Working files and exchange files

Save retains JSON properties, including fields unknown to this app. It preserves semantic content, not byte layout, JSON duplicate keys or arbitrary precision numbers. A working save can contain properties outside DISA’s published schema. In particular, public examples carry a STIG-level `version` that the schema’s closed STIG object excludes. The schema export omits such extensions and incompatible optional nulls with their JSON paths. Other invalid types, UUIDs, enum values and missing required properties block export. A schema pass alone does not establish compatibility with a particular receiver.

CKL opens with the original XML embedded as a working extension. Keep that save for CKL re-export. Strict export and revision migration can remove the template. CKL conversion retains supported legacy fields and warns about unmapped categories. XML formatting, comments outside the root, and leading or trailing whitespace can change. Retain originals for provenance. Reports and applicability exports are one-way views. CSV preserves text verbatim, including spreadsheet formula prefixes. Import columns as text in spreadsheet software.

The app handles one active checklist and one local library. Only use local destinations for offline work. ZIPs are streamed in memory with limits of 5,000 entries, 64 MiB per extracted XML or ZIP, 200 MiB cumulative expansion and three nested ZIP levels. XML input is UTF-8 without DTDs. Very large imports or searches can block the UI. Test with public or synthetic data before operational use.

## Build and test

Open **macstig.xcodeproj** in Xcode 27.3. Select macstig and My Mac. The separate **Formats.xcworkspace** exposes the FormatTests scheme. Run from this directory with full Xcode selected.

```sh
xcodebuild -project macstig.xcodeproj -scheme macstig -configuration Release -destination 'platform=macOS' CODE_SIGN_IDENTITY=- build
xcodebuild -workspace Formats.xcworkspace -scheme FormatTests -destination 'platform=macOS' test
```

The same XCTest suite also runs with `swift test`. No package downloads are required. Swift sources in [Formats](macstig/Formats) depend on Foundation and the system libarchive via CArchive. The SwiftUI app and test package compile those same sources. The app code handles dialogs, selection, persistence and printing through HTML. The bundled validator implements the keywords used by the pinned schema only.

See [milestones and acceptance tests](Acceptance.md) for results, limitations and external checks.
