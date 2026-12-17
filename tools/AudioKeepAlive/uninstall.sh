#!/bin/bash
set -euo pipefail

UID_NUM="$(id -u)"
launchctl bootout "gui/$UID_NUM/com.local.audiokeepalive" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/com.local.audiokeepalive.plist" "$HOME/.local/bin/AudioKeepAlive"

echo "AudioKeepAlive stopped and uninstalled."
