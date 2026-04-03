#!/bin/bash
# Helper script to verify Xcode is configured correctly.
set -euo pipefail

echo "Checking requirements..."

# Check Swift version
swift_version=$(swift --version | head -1)
echo "Swift: $swift_version"

# Check Xcode
if ! xcode-select -p >/dev/null 2>&1; then
    echo "ERROR: Xcode command line tools not installed."
    echo "Run: xcode-select --install"
    exit 1
fi

# Check supported terminals
for cmd in wezterm tmux; do
    if command -v "$cmd" &>/dev/null; then
        echo "✓ Found: $cmd ($(which $cmd))"
    else
        echo "✗ Not found: $cmd (optional)"
    fi
done

echo ""
echo "Setup complete. Open Xcode and build!"
