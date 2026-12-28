#!/usr/bin/env bash
set -euo pipefail

# Xcode Cloud pre-xcodebuild hook:
# Print active toolchain and fail fast on iOS archive builds if the iPhoneOS SDK is < 27
# so #if compiler(>=6.4) / iOS 27+ Duo optimizations are never silently compiled out.
xcodebuild -version
swift --version

if [ "${CI_XCODEBUILD_ACTION:-}" = "archive" ] && [ "${CI_PRODUCT_PLATFORM:-}" = "iOS" ]; then
  SDK_VER="$(xcrun --sdk iphoneos --show-sdk-version)"
  echo "iPhoneOS SDK: $SDK_VER"
  SDK_MAJOR="${SDK_VER%%.*}"
  if ! [[ "$SDK_MAJOR" =~ ^[0-9]+$ ]] || [ "$SDK_MAJOR" -lt 27 ]; then
    echo "error: iPhoneOS SDK $SDK_VER is < 27; select Xcode 27+ in Xcode Cloud workflow settings so iOS 27+ Duo optimizations are compiled into the archive." >&2
    exit 1
  fi
fi
