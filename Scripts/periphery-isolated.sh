#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

IOS_SIM="${IOS_SIM:-}"
if [[ -z "$IOS_SIM" ]]; then
  if xcrun simctl list devices available | grep -q "iPhone 18 Pro Max ("; then
    IOS_SIM="iPhone 18 Pro Max"
  elif xcrun simctl list devices available | grep -q "iPhone 17 Pro Max ("; then
    IOS_SIM="iPhone 17 Pro Max"
  else
    IOS_SIM="$(xcrun simctl list devices available | sed -n 's/^[[:space:]]*\(iPhone[^(]*\) (.*/\1/p' | head -n 1 | xargs)"
  fi
fi

if [[ -z "$IOS_SIM" ]]; then
  echo "error: no available iPhone simulator found" >&2
  exit 1
fi

IOS_DD="${IOS_DD:-/tmp/llmchat-dd}"
MAC_DD="${MAC_DD:-/tmp/llmchat-mac-dd}"

echo "Building iOS test index ($IOS_SIM)..."
xcodebuild build-for-testing \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination "platform=iOS Simulator,name=$IOS_SIM" \
  -derivedDataPath "$IOS_DD" \
  COMPILER_INDEX_STORE_ENABLE="YES" \
  -quiet

echo "Building macOS test index..."
xcodebuild build-for-testing \
  -project LLMChat.xcodeproj \
  -scheme LLMChat-Mac \
  -destination 'platform=macOS' \
  -derivedDataPath "$MAC_DD" \
  COMPILER_INDEX_STORE_ENABLE="YES" \
  -quiet

TMP_CFG="$(mktemp /tmp/llmchat-periphery.XXXXXX.yml)"
TMP_PROJ="$(mktemp /tmp/llmchat-periphery-proj.XXXXXX.json)"
trap 'rm -f "$TMP_CFG" "$TMP_PROJ"' EXIT

cat > "$TMP_CFG" <<'YAML'
retain_public: true
retain_codable_properties: true
retain_assign_only_properties: true
external_encodable_protocols:
  - Swift.Codable
  - Swift.Encodable
  - Swift.Decodable
report_exclude:
  - "**/LLMChatTests/**"
  - "**/LLMChat.xcodeproj/**"
YAML

cat > "$TMP_PROJ" <<JSON
{
  "indexstores": [
    "$IOS_DD/Index.noindex/DataStore",
    "$MAC_DD/Index.noindex/DataStore"
  ],
  "targets": {
    "LLMChat": ["LLMChatApp"],
    "LLMChatKit": ["LLMChatKit/Sources"]
  },
  "testTargets": [],
  "plists": [],
  "xibs": [],
  "xcdatamodels": [],
  "xcmappingmodels": []
}
JSON

echo "Running Periphery scan..."
periphery scan \
  --config "$TMP_CFG" \
  --generic-project-config "$TMP_PROJ" \
  --skip-build
