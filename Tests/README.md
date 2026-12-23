# Acceptance checks

Run ./test.sh from the repository root in a signed-in macOS session. The harness writes evidence under artifacts/ (ignored). Only the explicitly synthetic showcase is suitable for the public documentation.

Failure cases to check before shipping:

- A fresh launch follows the system locale instead of English. Switching languages resets the stream, loses selection, touches the clipboard, or fails to survive relaunch. Chinese labels or errors appear in English.
- PID reuse, concurrent requests, an intervening metadata check, mismatched generation, unrelated pasteboard or a missing path causes a misattribution. A format check counts as a read.
- Text and images with the same size trigger the same sample marker. A blind test exposes the answer early. Either locale breaks the 12 / 36 byte reference lengths.
- The UI clips with long paths, small windows, a dark appearance or larger counts. A missing log produces a false negative. Results from a file mix with live observations.
- A test leaks a process, touches the general pasteboard, or includes real clipboard data in the published screenshots. Always use random named boards and check helper process cleanup.
- Self-check can report success from an unrelated event, a stale child, or a successful exit alone. A check may leak into live results or history, overwrite a sample, start twice, open a second window, or leave a reader after a pause. An unavailable log must be inconclusive.
- A pasted version such as #184 returns nothing, includes nearby versions, or ignores existing filters. Cancelling an open dialog can switch views. Clearing history could delete an imported file or reset live results.
- A release can omit the MIT text, include stale resources, lose its executable bit or signature in transit, have only one architecture, or ship a checksum that cannot be verified from the download directory.

Run ./Tests/verify-package.sh after ./build.sh --universal. It unpacks the local archive, verifies both architecture slices, compares the embedded license to the repository and checks the signed files and checksum.

In the packaged app, choose Clipboard Lens → MIT License. Verify the copyright, first grant and last disclaimer are visible or reachable by scrolling. Check that Done and Escape return to the original view and that the same live session remains active.

### Public release

Before publishing, check that the ZIP contains exactly one app, matches the current version and license, has both CPU architectures, and passes Developer ID, timestamp, hardened runtime, stapled ticket and Gatekeeper checks. The ad hoc developer archive must fail this check. A GitHub source archive cannot serve as the installable app.

Run `./Tests/verify-release.sh /path/to/Clipboard-Lens.zip` on a release candidate from a trusted workspace. To test the published installation path, download the ZIP using the README link, compare the SHA-256 value with the release, then run the check on that copy. Open the extracted app on the Mac and run its self-check.
