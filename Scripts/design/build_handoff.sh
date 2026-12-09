#!/bin/zsh
# Rebuilds the design handoff from docs/design/canvas:
#   docs/design/html/*.html     standalone boards
#   docs/design/screens/*.png   boards rendered at 2x with headless Google Chrome
#   docs/design/design-tokens.json and the color sets in Sources/Resources/Assets.xcassets
# Optional: pass --zip to also write shellbridge-design-handoff.zip to the current directory.
set -euo pipefail

root=${0:A:h:h:h}
design=$root/docs/design
chrome=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}

node "$root/Scripts/design/export_tokens.js"
node "$root/Scripts/design/render_boards.js" "$design/canvas" "$design/html"

mkdir -p "$design/screens"
boards=$(python3 -c '
import json, sys
c = json.load(open(sys.argv[1]))
for f in c["order"]:
    b = c["boards"][f]
    print(f.replace(".dc.html", ""), b["w"], b["h"])
' "$design/canvas/canvas.json")

profiles=$(mktemp -d)
trap 'rm -rf "$profiles"' EXIT
print -r -- "$boards" | while read -r name w h; do
  # A separate profile per board: a headless Chrome that lingers keeps its profile locked.
  "$chrome" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=2 \
    --user-data-dir="$profiles/$name" --window-size="$w,$h" \
    --screenshot="$design/screens/$name.png" "file://$design/html/$name.html" </dev/null >/dev/null 2>&1
  [[ -s $design/screens/$name.png ]] || { print -u2 "screenshot failed: $name"; exit 1; }
  print "screens/$name.png"
done
pkill -f "user-data-dir=$profiles" 2>/dev/null || true

if [[ ${1:-} == --zip ]]; then
  out=$PWD/shellbridge-design-handoff.zip
  rm -f "$out"
  (cd "$root" && zip -rqX "$out" docs/design Sources/Resources/Assets.xcassets -x '*.DS_Store' -x 'Sources/Resources/Assets.xcassets/AppIcon.appiconset/*')
  print "wrote $out"
fi
