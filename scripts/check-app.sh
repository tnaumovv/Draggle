#!/bin/bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
check_dir="$(mktemp -d "${TMPDIR:-/tmp}/draggle-checks.XXXXXXXX")"
trap 'rm -rf "$check_dir"' EXIT
output="${1:-$check_dir/screens}"
design="$project_dir/replica/design"

scripts/swiftc.sh -warnings-as-errors -swift-version 6 -parse-as-library \
    -sdk "$(xcrun --show-sdk-path)" -target "$(uname -m)-apple-macosx15.0" \
    Tests/OverlayChecks.swift Sources/Draggle/{OverlayState,PanelController,PowerSourceMonitor}.swift \
    Sources/Draggle/{AppleMusicClient,PlaybackController}.swift \
    "$project_dir/ThirdParty/Atoll/NotchShape.swift" \
    "$design"/native/{DraggleGlyph,DragglePrimitives,DraggleTokens}.swift \
    -o "$check_dir/overlay-checks"
"$check_dir/overlay-checks" "$design/tokens.json" "$output"
