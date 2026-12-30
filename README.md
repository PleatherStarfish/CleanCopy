# Clean Copy

Clean Copy 1.5 is a macOS menu bar app that removes known tracking parameters from links copied while a selected browser is active. It handles standalone URLs, Markdown, paragraphs and HTML links.

For example, `[Read](https://example.org/page?id=42&utm_source=news#intro)` becomes `[Read](https://example.org/page?id=42#intro)`. The cleaner keeps unknown parameters and skips URLs with recognized signature fields.

## Choose browsers

Click the link icon in the menu bar and open **Browsers**. Check individual browsers, or enable **All Browsers**. Turn it off to restore your previous choices. Chrome and its release channels are selected by default. Unchecking every browser stops cleaning. Preferences survive restarts.

Clean Copy uses macOS web handlers, known browser IDs and HTML file support to identify browsers. Open the Browsers menu after installing a new browser to refresh the list. All Browsers covers the displayed list. The active app is checked when the clipboard changes.

## Build and run

Use macOS 13 or later with recent Apple Command Line Tools or Xcode and the macOS 15.4 SDK or newer. From this folder run the following commands.

```sh
bash build.sh test
bash build.sh
open "build/Clean Copy.app"
```

To install, quit the running copy, drag the built app into Applications and launch it there. Allow clipboard access if prompted. Use the link icon to pause, quit or enable Open at Login. A checkmark flashes after a successful edit.

Run `bash build.sh dmg` to produce a universal Intel and Apple silicon disk image in `build/`. The app is ad hoc signed and has no Apple notarization. macOS may block downloaded copies.

## Privacy and limitations

Clean Copy stops polling outside selected browsers, while paused and when the display sleeps. In a selected browser it checks every 125 ms, switching to 20 ms when it detects Command held or a recent clipboard change. It also checks once when leaving a selected browser. It reads new eligible clipboard items when a selected browser is frontmost and processes them locally without logging or uploading them. Tests use a private pasteboard.

An immediate paste or a clipboard manager may see the original. Switching apps quickly can cause a missed change. The cleaner skips multiple items and common file, image and confidential types. When it edits an item it rewrites plain text, URL and HTML representations, which can discard other formats such as RTF. Tracking rules are defined in CleanCopy.swift.

For a formatted paste into Google Docs, copy the selection and wait for the checkmark. If unsure, choose Clean Clipboard Now from the link menu before pasting. This checks the current clipboard once, even when paused or outside the selected browsers. It can drop app-specific formats when standard HTML links are present. Check the destination in Docs with Edit link. Cleaning the clipboard does not change existing documents.
