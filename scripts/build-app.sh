#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
base="$root/AtollBase"
out="$root/build"
mkdir -p "$out"
stage="$(mktemp -d "${TMPDIR:-/tmp}/draggle-atoll.XXXXXXXX")"
app="$stage/Draggle.app"
dest="$out/Draggle.app"
cleanup() {
    if [[ -d "$stage/previous.app" && ! -e "$dest" ]]; then mv "$stage/previous.app" "$dest"; fi
    rm -rf "$stage"
}
trap cleanup EXIT
if [[ "${1:-source}" != source || "$#" -gt 1 ]]; then
    echo "Usage: build-app.sh [source]" >&2
    exit 2
fi
if [[ -z "${DEVELOPER_DIR:-}" && -x /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
version="${DRAGGLE_VERSION:-$(cd "$root" && python3 scripts/release-version.py)}"
xcodebuild -version
xcodebuild -project "$base/DynamicIsland.xcodeproj" -scheme DynamicIsland \
    -configuration Release -destination 'platform=macOS' -derivedDataPath "$out/DerivedData" \
    -clonedSourcePackagesDirPath "$out/SourcePackages" -skipPackageUpdates \
    -onlyUsePackageVersionsFromResolvedFile -jobs 4 MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-5}" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build
ditto --noextattr "$out/DerivedData/Build/Products/Release/Draggle.app" "$app"
plist="$app/Contents/Info.plist"
python3 - "$plist" <<'PY'
import plistlib, sys
from pathlib import Path
path = Path(sys.argv[1])
info = plistlib.loads(path.read_bytes())
info.update(CFBundleIdentifier="com.tnaumovv.draggle", CFBundleExecutable="Draggle",
            CFBundleName="Draggle", CFBundleDisplayName="Draggle", SUEnableAutomaticChecks=False,
            SUAutomaticallyUpdate=False)
for key, value in info.items():
    if key.endswith("UsageDescription"):
        info[key] = value.replace("Atoll ", "Draggle ")
path.write_bytes(plistlib.dumps(info))
PY
mkdir -p "$app/Contents/Resources/AtollNotices"
cp "$base"/{LICENSE,NOTICE,COPYRIGHT_ASSETS,TRADEMARKS,ORIGIN.md} "$app/Contents/Resources/AtollNotices/"
sed 's/$(PRODUCT_BUNDLE_IDENTIFIER)/com.tnaumovv.draggle/g' "$base/DynamicIsland/DynamicIsland.entitlements" > "$stage/entitlements.plist"
xattr -cr "$app"
codesign --force --deep --sign - "$app"
codesign --force --sign - --options runtime --entitlements "$stage/entitlements.plist" "$app"
codesign --verify --deep --strict "$app"
exec 9>"$out/.draggle-publish.lock"
lockf 9
if [[ -d "$dest" ]]; then mv "$dest" "$stage/previous.app"; fi
mv "$app" "$dest"
echo "$dest"
