#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
mkdir -p artifacts
work=$(mktemp -d /private/tmp/clipboard-lens-test.XXXXXX)
trap 'for item in "$work"/*; do if [[ -f "$item" ]]; then unlink "$item"; fi; done; rmdir "$work"' EXIT
sources=()
for src in Sources/*.swift; do
  if [[ "$src" != "Sources/App.swift" ]]; then sources+=("$src"); fi
done
if [[ $# -eq 0 ]]; then set -- Interface Processes Check HistoryCheck; fi
for test in "$@"; do
  case "$test" in Interface|Processes|Check|HistoryCheck) ;; *) echo "Unknown test: $test" >&2; exit 2;; esac
  exe="$work/Lens$test"
  swiftc -swift-version 5 -parse-as-library -D LENS_TESTS "${sources[@]}" "Tests/$test.swift" -o "$exe"
  if [[ "$test" == "Processes" ]]; then
    cp "$exe" "$work/ReaderOne"
    cp "$exe" "$work/ReaderTwo"
  fi
  "$exe" "$PWD/artifacts" | tee "artifacts/$test.txt"
done
