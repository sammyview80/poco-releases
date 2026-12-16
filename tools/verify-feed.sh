#!/usr/bin/env bash
# Verifies the live update feed: signature, then APK size and sha256.
set -euo pipefail
BASE="https://raw.githubusercontent.com/sammyview80/poco-releases/main"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PUB="$ROOT/poco-update.pub.pem"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
curl -fsSL -H 'Cache-Control: no-cache' "$BASE/latest.json?t=$(date +%s)" -o "$T/latest.json"
curl -fsSL -H 'Cache-Control: no-cache' "$BASE/latest.json.sig?t=$(date +%s)" -o "$T/latest.json.sig"
base64 -d "$T/latest.json.sig" > "$T/sig.bin"
[ "$(stat -c %s "$T/sig.bin")" -eq 64 ] || { echo "FAIL: signature is not 64 bytes" >&2; exit 1; }
openssl pkeyutl -verify -rawin -pubin -inkey "$PUB" -in "$T/latest.json" -sigfile "$T/sig.bin"
echo "OK: signature valid"
read -r URL SHA SIZE VN < <(python3 -I -c '
import json,sys
a=json.load(open(sys.argv[1]))["android"]
print(a["url"],a["sha256"],a["size"],a["versionName"])' "$T/latest.json")
case "$URL" in https://github.com/sammyview80/poco-releases/releases/download/*) echo "OK: url prefix pinned";; *) echo "FAIL: url prefix" >&2; exit 1;; esac
curl -fsSL "$URL" -o "$T/app.apk"
[ "$(stat -c %s "$T/app.apk")" -eq "$SIZE" ] || { echo "FAIL: size mismatch" >&2; exit 1; }
echo "OK: size $SIZE"
[ "$(sha256sum "$T/app.apk" | cut -d' ' -f1)" = "$SHA" ] || { echo "FAIL: sha256 mismatch" >&2; exit 1; }
echo "OK: sha256 $SHA"
echo "Feed OK: android $VN"
