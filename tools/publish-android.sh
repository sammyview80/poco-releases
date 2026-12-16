#!/usr/bin/env bash
# Usage: tools/publish-android.sh [--force] <signed.apk> "<release notes>"
set -euo pipefail
export PATH="$PATH:/config/.local/bin"

REPO="sammyview80/poco-releases"
AAPT2="${AAPT2:-/config/.local/android/build-tools/37.0.0/aapt2}"
KEY="${POCO_UPDATE_KEY:-/config/.local/keys/poco-update.pem}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PUB="$ROOT/poco-update.pub.pem"

FORCE=0
if [ "${1:-}" = "--force" ]; then FORCE=1; shift; fi
[ $# -eq 2 ] || { echo "usage: $0 [--force] <signed.apk> \"<notes>\"" >&2; exit 2; }
APK="$1"; NOTES="$2"
[ -f "$APK" ] || { echo "APK not found: $APK" >&2; exit 1; }
[ -f "$KEY" ] || { echo "signing key missing" >&2; exit 1; }

cd "$ROOT"
git pull --ff-only origin main 2>/dev/null || true

BADGING="$("$AAPT2" dump badging "$APK")"
VCODE="$(sed -n "s/^package:.* versionCode='\([0-9]*\)'.*/\1/p" <<<"$BADGING" | head -1)"
VNAME="$(sed -n "s/^package:.* versionName='\([^']*\)'.*/\1/p" <<<"$BADGING" | head -1)"
MINSDK="$(sed -n "s/^sdkVersion:'\([0-9]*\)'.*/\1/p;s/^minSdkVersion:'\([0-9]*\)'.*/\1/p" <<<"$BADGING" | head -1)"
[ -n "$VCODE" ] && [ -n "$VNAME" ] && [ -n "$MINSDK" ] || { echo "could not read APK metadata" >&2; exit 1; }
echo "APK: versionCode=$VCODE versionName=$VNAME minSdk=$MINSDK"

CUR=0
if [ -f latest.json ]; then
  CUR="$(python3 -I -c 'import json,sys; d=json.load(open("latest.json")); print(d.get("android",{}).get("versionCode",0))')"
fi
if [ "$VCODE" -le "$CUR" ] && [ "$FORCE" -ne 1 ]; then
  echo "REFUSING: versionCode $VCODE is not greater than published $CUR (use --force to override)" >&2
  exit 1
fi

SIZE="$(stat -c %s "$APK")"
SHA="$(sha256sum "$APK" | cut -d' ' -f1)"
TAG="android-v$VNAME"
ASSET="poco-$VNAME.apk"
URL="https://github.com/$REPO/releases/download/$TAG/$ASSET"
echo "size=$SIZE sha256=$SHA tag=$TAG"

# 1. Upload the asset first so the feed never points at a missing file.
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
cp "$APK" "$TMP/$ASSET"
gh release create "$TAG" "$TMP/$ASSET" --repo "$REPO" --target main --title "Poco Android $VNAME" --notes "$NOTES" --latest=false
echo "release $TAG created"

# 2. Write manifest (keeps any existing ios block).
VCODE="$VCODE" VNAME="$VNAME" MINSDK="$MINSDK" URL="$URL" SHA="$SHA" SIZE="$SIZE" NOTES="$NOTES" \
python3 -I - <<'PY'
import json, os, datetime
d = {}
try:
    d = json.load(open("latest.json"))
except FileNotFoundError:
    pass
e = os.environ
out = {"schema": 1, "android": {
    "versionCode": int(e["VCODE"]), "versionName": e["VNAME"], "minSdk": int(e["MINSDK"]),
    "url": e["URL"], "sha256": e["SHA"], "size": int(e["SIZE"]), "notes": e["NOTES"],
    "published": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}}
if "ios" in d:
    out["ios"] = d["ios"]
with open("latest.json", "w") as f:
    json.dump(out, f, indent=2, ensure_ascii=False)
    f.write("\n")
PY

# 3. Sign the exact bytes, verify, commit, push.
openssl pkeyutl -sign -rawin -inkey "$KEY" -in latest.json -out "$TMP/sig.bin"
[ "$(stat -c %s "$TMP/sig.bin")" -eq 64 ] || { echo "bad signature length" >&2; exit 1; }
openssl pkeyutl -verify -rawin -pubin -inkey "$PUB" -in latest.json -sigfile "$TMP/sig.bin"
base64 -w0 "$TMP/sig.bin" > latest.json.sig; echo >> latest.json.sig
git add latest.json latest.json.sig
git -c user.name=Claude -c user.email=noreply@anthropic.com commit -q -m "Android $VNAME ($VCODE)

Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
git push origin HEAD:main
echo "published android $VNAME ($VCODE)"
