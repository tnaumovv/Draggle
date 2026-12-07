#!/bin/bash
set -euo pipefail

compiler="$(xcrun --find swiftc)"
clt_swift="/Library/Developer/CommandLineTools/usr/include/swift"
old_map="$clt_swift/module.modulemap"
new_map="$clt_swift/bridging.modulemap"

# Some CLT 16.2 upgrades leave a second definition of SwiftBridging.
# Ignore the extra module map only when it duplicates the installed one.
if [[ "$compiler" != /Library/Developer/CommandLineTools/usr/bin/swiftc ||
      ! -f "$old_map" || ! -f "$new_map" ]] ||
   ! grep -q '^module SwiftBridging {' "$new_map" ||
   ! cmp -s <(sed '/^\/\/ Copyright (c) /d' "$old_map") \
             <(sed '/^\/\/ Copyright (c) /d' "$new_map"); then
    exec "$compiler" "$@"
fi

overlay_dir="$(mktemp -d /tmp/draggle-swift.XXXXXXXX)"
trap 'rm -rf "$overlay_dir"' EXIT

touch "$overlay_dir/empty.modulemap"
cat > "$overlay_dir/overlay.yaml" <<EOF
{
    "version": 0,
    "case-sensitive": false,
    "roots": [{
        "type": "file",
        "name": "$old_map",
        "external-contents": "$overlay_dir/empty.modulemap"
    }]
}
EOF

"$compiler" -vfsoverlay "$overlay_dir/overlay.yaml" "$@"
