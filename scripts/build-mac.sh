#!/bin/bash
# The Mac Catalyst debug build, signed for this Mac only (no team needed): build/Build/Products/Debug-maccatalyst
cd "$(dirname "$0")/.."
xcodebuild -project Cookbooks.xcodeproj -scheme Cookbooks -destination 'platform=macOS,variant=Mac Catalyst' \
	-derivedDataPath build CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual build 2>&1 | grep -E 'error:|BUILD' | sort -u
