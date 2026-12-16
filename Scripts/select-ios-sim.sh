#!/usr/bin/env bash
set -euo pipefail

if xcrun simctl list devices available | grep -q "iPhone 18 Pro Max ("; then
  echo "iPhone 18 Pro Max"
elif xcrun simctl list devices available | grep -q "iPhone 17 Pro Max ("; then
  echo "iPhone 17 Pro Max"
else
  xcrun simctl list devices available | sed -n 's/^[[:space:]]*\(iPhone[^(]*\) (.*/\1/p' | head -n 1 | xargs
fi
