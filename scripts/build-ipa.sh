#!/usr/bin/env bash
#
# Builds an .ipa of the Unblu demo app. iOS requires code signing to install, so two paths:
#
#   SIGNED export (needs an Apple Developer team ID):
#     ./build-ipa.sh --method development --team ABCDE12345  # only UDIDs in the provisioning profile
#     ./build-ipa.sh --method ad-hoc      --team ABCDE12345  # only UDIDs in the provisioning profile
#     ./build-ipa.sh --method enterprise  --team ABCDE12345  # any device; needs Enterprise Program cert
#     ./build-ipa.sh --method app-store   --team ABCDE12345  # TestFlight/App Store upload, not direct install
#
#   UNSIGNED ipa (no account needed): ./build-ipa.sh --unsigned
#     CANNOT be installed directly - re-sign with AltStore/Sideloadly/Apple Configurator/MDM.
#     NOTE: free Apple IDs cannot sign the push entitlement or app extensions; some tools drop the
#     NotificationServiceDecoder extension, so push may be unavailable - chat itself still works.
#
# Output: dist/UnbluDemoApp[-unsigned].ipa

set -euo pipefail

cd "$(dirname "$0")/.."   # repo root

WORKSPACE="UnbluDemoApp/UnbluDemoApp.xcworkspace"
SCHEME="UnbluDemoApp"
CONFIGURATION="Release"
DIST_DIR="$PWD/dist"
BUILD_DIR="$PWD/build"
METHOD=""
TEAM_ID="${DEVELOPMENT_TEAM:-}"
UNSIGNED=0

usage() { sed -n '2,16p' "$0"; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --method)   METHOD="$2"; shift 2 ;;
    --team)     TEAM_ID="$2"; shift 2 ;;
    --unsigned) UNSIGNED=1; shift ;;
    -h|--help)  usage ;;
    *) echo "Unknown argument: $1"; usage ;;
  esac
done

mkdir -p "$DIST_DIR" "$BUILD_DIR"

if [[ "$UNSIGNED" == 1 ]]; then
  echo "==> Building UNSIGNED device binary ($CONFIGURATION)"
  xcodebuild build \
    -workspace "$WORKSPACE" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$BUILD_DIR/DerivedData" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" \
    | grep -E "error:|warning: Could not|BUILD" || true

  APP="$BUILD_DIR/DerivedData/Build/Products/$CONFIGURATION-iphoneos/UnbluDemoApp.app"
  [[ -d "$APP" ]] || { echo "ERROR: $APP not found — build failed."; exit 1; }

  echo "==> Packaging unsigned ipa"
  rm -rf "$BUILD_DIR/Payload" && mkdir "$BUILD_DIR/Payload"
  cp -R "$APP" "$BUILD_DIR/Payload/"
  (cd "$BUILD_DIR" && zip -qry "$DIST_DIR/UnbluDemoApp-unsigned.ipa" Payload)
  rm -rf "$BUILD_DIR/Payload"
  echo "OK: $DIST_DIR/UnbluDemoApp-unsigned.ipa (re-sign with AltStore/Sideloadly/MDM to install)"
  exit 0
fi

[[ -n "$METHOD" ]]  || { echo "ERROR: --method required (development|ad-hoc|enterprise|app-store), or use --unsigned."; exit 1; }
[[ -n "$TEAM_ID" ]] || { echo "ERROR: --team <TEAM_ID> required for signed exports (or set DEVELOPMENT_TEAM)."; exit 1; }
case "$METHOD" in development|ad-hoc|enterprise|app-store) ;; *) echo "ERROR: invalid method '$METHOD'"; exit 1 ;; esac

# app-store-connect is the modern exportOptions name for app-store
EXPORT_METHOD="$METHOD"
[[ "$METHOD" == "app-store" ]] && EXPORT_METHOD="app-store-connect"
[[ "$METHOD" == "ad-hoc" ]] && EXPORT_METHOD="release-testing"

ARCHIVE="$BUILD_DIR/UnbluDemoApp.xcarchive"
EXPORT_PLIST="$BUILD_DIR/ExportOptions.plist"

cat > "$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>$EXPORT_METHOD</string>
    <key>teamID</key><string>$TEAM_ID</string>
    <key>signingStyle</key><string>automatic</string>
    <key>stripSwiftSymbols</key><true/>
    <key>compileBitcode</key><false/>
    <key>thinning</key><string>&lt;none&gt;</string>
</dict>
</plist>
PLIST

echo "==> Archiving ($CONFIGURATION, team $TEAM_ID)"
xcodebuild archive \
  -workspace "$WORKSPACE" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID"

echo "==> Exporting ipa ($EXPORT_METHOD)"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$DIST_DIR" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  -allowProvisioningUpdates

echo "OK: $(ls "$DIST_DIR"/*.ipa | tail -1)"
