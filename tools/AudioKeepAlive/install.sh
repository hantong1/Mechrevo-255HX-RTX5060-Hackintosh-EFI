#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$SCRIPT_DIR/AudioKeepAlive.swift"
BIN_DIR="$HOME/.local/bin"
BIN="$BIN_DIR/AudioKeepAlive"
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST="$PLIST_DIR/com.local.audiokeepalive.plist"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "Error: swiftc not found. Please install Xcode Command Line Tools first: xcode-select --install"
  exit 1
fi

mkdir -p "$BIN_DIR" "$PLIST_DIR"

echo "Compiling AudioKeepAlive..."
swiftc -O "$SRC" -o "$BIN" -framework Cocoa -framework CoreAudio -framework AudioToolbox

cat << EOF > "$PLIST"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>com.local.audiokeepalive</string>
	<key>ProgramArguments</key>
	<array>
		<string>$BIN</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
</dict>
</plist>
EOF

plutil -lint "$PLIST" >/dev/null

UID_NUM="$(id -u)"
launchctl bootout "gui/$UID_NUM/com.local.audiokeepalive" 2>/dev/null || true
launchctl bootstrap "gui/$UID_NUM" "$PLIST"

echo "AudioKeepAlive installed and started successfully."
echo "Binary: $BIN"
echo "LaunchAgent: $PLIST"
