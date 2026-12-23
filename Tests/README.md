# Acceptance checks

Run ./test.sh from the repository root in a signed-in macOS session. The harness writes evidence under artifacts/ (ignored). Only the explicitly synthetic showcase is suitable for the public documentation.

Failure cases to check before shipping:

- A fresh launch follows the system locale instead of English. Switching languages resets the stream, loses selection, touches the clipboard, or fails to survive relaunch. Chinese labels or errors appear in English.
- PID reuse, concurrent requests, an intervening metadata check, mismatched generation, unrelated pasteboard or a missing path causes a misattribution. A format check counts as a read.
- Text and images with the same size trigger the same sample marker. A blind test exposes the answer early. Either locale breaks the 12 / 36 byte reference lengths.
- The UI clips with long paths, small windows, a dark appearance or larger counts. A missing log produces a false negative. Results from a file mix with live observations.
- A test leaks a process, touches the general pasteboard, or includes real clipboard data in the published screenshots. Always use random named boards and check helper process cleanup.
