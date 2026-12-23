# Clipboard Lens

[简体中文](README.zh-CN.md)

**See which macOS processes read your clipboard.** Clipboard Lens pairs system log events to show the app, process, time, data format and size of each observed read. It runs locally and does not collect the clipboard contents.

![Clipboard Lens showing an example timeline of clipboard reads](docs/activity.png)

*Illustrative session with synthetic events. No personal logs are included.*

## Build and run

Requires macOS 14 or later and an Apple Swift toolchain (Xcode or Command Line Tools). The app uses SwiftUI and AppKit with no external dependencies.

```sh
git clone https://github.com/tianlelyd/clipboard-lens.git
cd clipboard-lens
./build.sh
open "dist/Clipboard Lens.app"
```

The script builds for the current Mac, generates the icon and signs the app locally. You can also open `Package.swift` in Xcode. English is the default, including on a Mac configured in Chinese. Use the globe in the window or **Language** in the menu bar to switch to Simplified Chinese. The selection is saved locally.

## Try a 10-second check

1. Open the app. A 30-minute session starts automatically. Pick **… → Next session** to change the duration for your next start.
2. Copy a harmless phrase and wait five seconds without pasting. Look for background readers in **Activity**.
3. Paste into a blank TextEdit document. Select the TextEdit event and choose **Same version** to see which other processes read that clipboard version.

Use the test tube for built-in 12-byte and 36-byte samples or a randomized voice test. Copying a sample replaces the current clipboard and clears the scratch field. Save anything you need first.

## Read the results

| View | What it shows |
| --- | --- |
| Activity | Individual successful reads, newest first. Select a row for the executable path, exact bytes, thread, type identifier and cache status. |
| Processes | Read count per executable path and PID, with details of the latest read. |
| History | The last 30 minutes of retained macOS logs, or a trusted local `.ndjson` or `.jsonl` log up to 4 MB. History is separate from live data. |

**A version is a clipboard change number.** For example, a dictation tool may put a transcript on the clipboard, paste it into an editor, then restore the previous item. These writes can create two different versions within a fraction of a second. Compare versions before concluding that two apps received the same data.

Search by name, PID or path. Filter by format or version. Use ⌘1, ⌘2 and ⌘3 to switch views, ⌘F to search, ⇧⌘R to pause or resume, and ⌘O to open a log.

## Privacy and limits

- The monitor uses `/usr/bin/log` to match a `CopyData` request for the general pasteboard with a successful, nonempty result on the same process path, PID and thread within three seconds. Known generations must agree. Cache hits count. Format checks, writes and other pasteboards are excluded.
- macOS may redact, drop or expire events. Log formats may change. A missing row cannot prove there was no read. The process may be a helper. A read alone cannot prove intent, retention or upload.
- Each view of live or historical data keeps up to 1,000 recent records in memory. Clipboard Lens has no network client, background service or automatic event export. Closing the window quits the app. Anything you manually paste into a field is visible there.
- Sample matching uses the text type, change number and byte count. The app does not compare clipboard text. Imported files are unverified and may contain private metadata. Only open files you trust.

## Development

Run `./test.sh` in a logged-in macOS desktop session. The checks use isolated named pasteboards, separate reader processes and synthetic UI examples. Local results go into `artifacts/`, which Git ignores. See [acceptance checks](Tests/README.md).
