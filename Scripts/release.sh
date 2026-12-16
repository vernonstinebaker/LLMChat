#!/usr/bin/env bash
# Release helper. Signing values come from the environment or ~/Config/Local.xcconfig
# (RELEASE_CODE_SIGN_IDENTITY, DEVELOPMENT_TEAM, NOTARIZATION_KEYCHAIN_PROFILE); the
# committed project carries placeholders only. xcconfig is parsed as text, never sourced.
#
#   Scripts/release.sh mac                 Developer ID sign + notarize + staple -> /tmp/rel-mac
#   Scripts/release.sh ios <device-udid>   build + install on a paired device
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
CFG="${HOME}/Config/Local.xcconfig"

value() { sed -n -E "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$CFG" 2>/dev/null | head -n 1 | sed -E 's/[[:space:]]+$//'; }
IDENTITY="${CODE_SIGN_IDENTITY:-$(value RELEASE_CODE_SIGN_IDENTITY)}"
TEAM="${DEVELOPMENT_TEAM:-$(value DEVELOPMENT_TEAM)}"
PROFILE="${NOTARIZATION_KEYCHAIN_PROFILE:-$(value NOTARIZATION_KEYCHAIN_PROFILE)}"
[[ -n "$TEAM" ]] || { echo "DEVELOPMENT_TEAM not set (env or $CFG)" >&2; exit 1; }

case "${1:-}" in
mac)
  [[ -n "$IDENTITY" && -n "$PROFILE" ]] || { echo "identity/notary profile missing" >&2; exit 1; }
  rm -rf /tmp/rel-mac
  xcodebuild -project LLMChat.xcodeproj -scheme LLMChat-Mac -configuration Release \
    -derivedDataPath /tmp/rel-mac CODE_SIGN_STYLE=Manual CODE_SIGNING_ALLOWED=YES \
    "CODE_SIGN_IDENTITY=$IDENTITY" "DEVELOPMENT_TEAM=$TEAM" ENABLE_HARDENED_RUNTIME=YES CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    OTHER_CODE_SIGN_FLAGS="--timestamp" build
  APP=/tmp/rel-mac/Build/Products/Release/LLMChat.app
  ditto -c -k --keepParent "$APP" /tmp/rel-mac/LLMChat.zip
  xcrun notarytool submit /tmp/rel-mac/LLMChat.zip --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$APP"
  codesign --verify --deep --strict "$APP"
  spctl --assess --type execute -v "$APP"
  ;;
ios)
  UDID="${2:?device udid required}"
  rm -rf "/tmp/rel-ios-$UDID"
  xcodebuild -project LLMChat.xcodeproj -scheme LLMChat -configuration Release \
    -destination "platform=iOS,id=$UDID" -derivedDataPath "/tmp/rel-ios-$UDID" \
    "DEVELOPMENT_TEAM=$TEAM" CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates build
  xcrun devicectl device install app --device "$UDID" \
    "/tmp/rel-ios-$UDID/Build/Products/Release-iphoneos/LLMChat.app"
  ;;
*) echo "usage: $0 mac | ios <udid>" >&2; exit 2 ;;
esac
