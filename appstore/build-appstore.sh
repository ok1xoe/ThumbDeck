#!/bin/bash
# Mac App Store build: sandboxed archive from project.yml and a signed .pkg.
#
#   appstore/build-appstore.sh                 archive + export to build/appstore/
#   appstore/build-appstore.sh --upload        the same and upload to App Store Connect
#   appstore/build-appstore.sh --version 1.0.1 --build 42
#
# Signing, profile and certificates are handled by Xcode (Xcode › Settings › Accounts, team GN8G426WK4).
# The build number must grow with every upload; the default is the number of commits.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$HERE")"

TEAM="GN8G426WK4"
VERSION="1.0.0"   # always MAJOR.MINOR.PATCH
BUILD="$(git -C "$ROOT" rev-list --count HEAD)"
UPLOAD=0
while [ $# -gt 0 ]; do
    case "$1" in
        --version) VERSION="${2:-}"; shift 2 ;;
        --build)   BUILD="${2:-}"; shift 2 ;;
        --upload)  UPLOAD=1; shift ;;
        -h|--help) awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must be MAJOR.MINOR.PATCH" >&2; exit 2; }

# Without an Xcode account, sign through an App Store Connect API key (~/.config/appstore/config.json:
# key_path, key_id, issuer_id) – Xcode then creates the certificate and profile itself.
AUTH=()
ASC_CONFIG="$HOME/.config/appstore/config.json"
if [ -f "$ASC_CONFIG" ]; then
    read -r KEY_PATH KEY_ID ISSUER < <(python3 -c 'import json,os,sys; c=json.load(open(sys.argv[1])); print(os.path.expanduser(c["key_path"]), c["key_id"], c["issuer_id"])' "$ASC_CONFIG")
    AUTH=(-authenticationKeyPath "$KEY_PATH" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER")
fi

STAGE="$ROOT/build/appstore-work"
OUT="$ROOT/build/appstore"
ARCHIVE="$STAGE/ThumbDeck.xcarchive"
rm -rf "$STAGE" "$OUT"; mkdir -p "$STAGE" "$OUT"

(cd "$HERE" && xcodegen generate --quiet)
echo "== archive: version $VERSION ($BUILD) =="
xcodebuild -project "$HERE/ThumbDeck.xcodeproj" -scheme ThumbDeck \
    -configuration Release -destination 'generic/platform=macOS' \
    -archivePath "$ARCHIVE" DEVELOPMENT_TEAM="$TEAM" \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
    -allowProvisioningUpdates "${AUTH[@]}" archive -quiet

APP="$ARCHIVE/Products/Applications/ThumbDeck.app"
echo "== checks =="
lipo -archs "$APP/Contents/MacOS/ThumbDeck"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -q app-sandbox || { echo "app is not sandboxed" >&2; exit 1; }
test -f "$APP/Contents/Resources/Languages/en.json" || { echo "languages missing" >&2; exit 1; }

OPTS="$STAGE/export.plist"
cp "$HERE/ExportOptions.plist" "$OPTS"
if [ "$UPLOAD" = 1 ]; then
    /usr/libexec/PlistBuddy -c "Set :destination upload" "$OPTS"
    echo "== export and upload to App Store Connect =="
else
    echo "== export =="
fi
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OPTS" \
    -exportPath "$OUT" -allowProvisioningUpdates "${AUTH[@]}"

if [ "$UPLOAD" = 1 ]; then
    echo; echo "Uploaded. Processing in App Store Connect takes a few minutes."
else
    echo; echo "Done: $OUT/ThumbDeck.pkg – upload with Transporter, or run again with --upload"
fi
