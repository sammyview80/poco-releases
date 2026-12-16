#!/usr/bin/env bash
# Usage: tools/publish-ios.sh [--dry-run] <path-to.ipa> <version> "<notes>"
# --dry-run prints altstore.json to stdout and touches nothing remote or local.
set -euo pipefail
export PATH="$PATH:/config/.local/bin"
REPO="sammyview80/poco-releases"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY=0
if [ "${1:-}" = "--dry-run" ]; then DRY=1; shift; fi
[ $# -eq 3 ] || { echo "usage: $0 [--dry-run] <app.ipa> <version> \"<notes>\"" >&2; exit 2; }
IPA="$1"; VER="$2"; NOTES="$3"
[ -f "$IPA" ] || { echo "IPA not found: $IPA" >&2; exit 1; }
cd "$ROOT"
SIZE="$(stat -c %s "$IPA")"
TAG="ios-v$VER"; ASSET="Poco-$VER.ipa"
URL="https://github.com/$REPO/releases/download/$TAG/$ASSET"
ICON=""; [ -f icon.png ] && ICON="https://raw.githubusercontent.com/$REPO/main/icon.png"

gen() {
  VER="$VER" NOTES="$NOTES" SIZE="$SIZE" URL="$URL" ICON="$ICON" python3 -I - <<'PY'
import json, os, datetime
e = os.environ
try:
    d = json.load(open("altstore.json"))
except FileNotFoundError:
    d = {}
app = None
for a in d.get("apps", []):
    if a.get("bundleIdentifier") == "com.sumx.poco":
        app = a
if app is None:
    app = {"name": "Poco", "bundleIdentifier": "com.sumx.poco", "developerName": "SumX",
           "localizedDescription": "Poco by SumX.", "versions": []}
if e["ICON"]:
    app["iconURL"] = e["ICON"]
ver = {"version": e["VER"],
       "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
       "size": int(e["SIZE"]), "downloadURL": e["URL"], "minOSVersion": "17.0",
       "localizedDescription": e["NOTES"]}
vs = [v for v in app.get("versions", []) if v.get("version") != e["VER"]]
app["versions"] = [ver] + vs
out = {"name": "Poco", "identifier": "com.sumx.poco.source", "apps": [app]}
print(json.dumps(out, indent=2, ensure_ascii=False))
PY
}

if [ "$DRY" -eq 1 ]; then gen; exit 0; fi

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
git pull --ff-only origin main 2>/dev/null || true
cp "$IPA" "$T/$ASSET"
gh release create "$TAG" "$T/$ASSET" --repo "$REPO" --target main --title "Poco iOS $VER" --notes "$NOTES" --latest=false
gen > "$T/altstore.json"
cp "$T/altstore.json" altstore.json
git add altstore.json
git -c user.name=Claude -c user.email=noreply@anthropic.com commit -q -m "iOS $VER

Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
git push origin HEAD:main
echo "published ios $VER"
