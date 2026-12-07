#!/bin/bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
build_dir="$project_dir/build"
app="$build_dir/Draggle.app"
design="$project_dir/replica/design"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
architecture="$(uname -m)"

mkdir -p "$build_dir"
stage="$(mktemp -d "${TMPDIR:-/tmp}/draggle-build.XXXXXXXX")"
previous_app="$stage/Draggle.previous.app"
cleanup() {
    if [[ -e "$previous_app" || -L "$previous_app" ]] &&
       [[ ! -e "$app" && ! -L "$app" ]]; then
        if ! mv -h "$previous_app" "$app"; then
            printf 'Не удалось восстановить предыдущую сборку из %s\n' "$previous_app" >&2
            return 1
        fi
    fi
    rm -rf "$stage"
}
trap cleanup EXIT

staged_app="$stage/Draggle.app"
contents="$staged_app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp "$project_dir/Resources/Info.plist" "$contents/Info.plist"
cp "$design/tokens.json" "$design/native/Lucide-LICENSE.txt" "$contents/Resources/"

"$project_dir/scripts/swiftc.sh" \
    -swift-version 6 -parse-as-library -O \
    -module-name Draggle \
    -sdk "$sdk" -target "$architecture-apple-macosx15.0" \
    "$project_dir"/Sources/Draggle/*.swift \
    "$design/native/DraggleTokens.swift" \
    "$design/native/DraggleGlyph.swift" \
    "$design/native/DragglePrimitives.swift" \
    -o "$contents/MacOS/Draggle"

plutil -lint "$contents/Info.plist" "$project_dir/Resources/Draggle.entitlements"
xattr -cr "$staged_app"
codesign --force --sign - --options runtime --timestamp=none \
    --entitlements "$project_dir/Resources/Draggle.entitlements" "$staged_app"
codesign --verify --strict --verbose=2 "$staged_app"

# Install only a complete, verified bundle. Serialize concurrent rebuilds.
exec 9>"$build_dir/.draggle-publish.lock"
lockf 9
if [[ -e "$app" || -L "$app" ]]; then
    mv -h "$app" "$previous_app"
fi
mv -h "$staged_app" "$app"
printf '%s\n' "$app"
