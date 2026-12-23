#!/bin/bash
# Sourced by the build and test scripts. Prefer the selected installation's
# default SDK over a newer beta left alongside Command Line Tools.
if [[ -z "${SDKROOT:-}" || "$SDKROOT" == macosx ]]; then
    developer="${DEVELOPER_DIR:-$(xcode-select -p)}"
    if [[ -d "$developer/SDKs/MacOSX.sdk" ]]; then
        SDKROOT="$developer/SDKs/MacOSX.sdk"
    else
        SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
    fi
fi
if [[ ! -d "$SDKROOT/System/Library/Frameworks/AppKit.framework" ]]; then
    echo "No macOS SDK at $SDKROOT. Select Xcode or set SDKROOT to a macOS SDK." >&2
    exit 1
fi
export SDKROOT
