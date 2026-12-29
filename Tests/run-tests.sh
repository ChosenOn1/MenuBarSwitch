#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/MenuBarSwitch-tests.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 5 -warnings-as-errors Shared/MenuBarState.swift App/MenuBarWriter.swift \
  Tests/MenuBarTests.swift -o "$tmp/MenuBarTests"
"$tmp/MenuBarTests"
swiftc -swift-version 5 -warnings-as-errors Shared/MenuBarState.swift App/MenuBarWriter.swift \
  App/MenuBarController.swift Tests/SyncTests.swift -o "$tmp/SyncTests"
"$tmp/SyncTests"
swiftc -swift-version 5 -warnings-as-errors -D HOST_APP Shared/SetMenuBarIntent.swift \
  Tests/IntentTests.swift -o "$tmp/IntentTests"
"$tmp/IntentTests"
swiftc -swift-version 5 -warnings-as-errors -D CONTROL_EXTENSION -application-extension \
  -typecheck Shared/*.swift Control/*.swift
echo "PASS: control extension type check"
