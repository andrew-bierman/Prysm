#!/bin/bash

# Build script for Prysm app
# Supports iOS, macOS, and visionOS platforms

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "🌈 Building Prysm..."
echo ""

# Default to iOS if no platform specified
PLATFORM=${1:-iOS}
SCRIPT_PATH="${BASH_SOURCE[0]}"

run_xcodebuild() {
    local description="$1"
    shift
    echo "$description"
    local status=0
    xcodebuild "$@" || status=$?
    if [ "$status" -ne 0 ]; then
        echo ""
        echo -e "${RED}❌ Build failed${NC}"
        exit "$status"
    fi
}

case $PLATFORM in
    iOS|ios)
        run_xcodebuild "📱 Building for iOS Simulator..." \
            -project Prysm.xcodeproj \
            -scheme Prysm \
            -destination 'platform=iOS Simulator,name=iPhone 15 Pro' \
            clean build
        ;;
    macOS|macos|mac)
        run_xcodebuild "💻 Building for macOS..." \
            -project Prysm.xcodeproj \
            -scheme Prysm \
            -destination 'platform=macOS' \
            clean build
        ;;
    visionOS|visionos|vision)
        run_xcodebuild "🥽 Building for visionOS Simulator..." \
            -project Prysm.xcodeproj \
            -scheme Prysm \
            -destination 'platform=visionOS Simulator,name=Apple Vision Pro' \
            clean build
        ;;
    all)
        echo "🚀 Building for all platforms..."
        "${SCRIPT_PATH}" iOS
        "${SCRIPT_PATH}" macOS
        "${SCRIPT_PATH}" visionOS
        ;;
    *)
        echo -e "${RED}Error: Unknown platform '$PLATFORM'${NC}"
        echo "Usage: ./build.sh [iOS|macOS|visionOS|all]"
        exit 1
        ;;
esac

echo ""
echo -e "${GREEN}✅ Build successful!${NC}"
