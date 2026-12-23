#!/bin/sh
# Removes everything install.sh set up: login item, hooks, the app and its saved settings.
set -e
APP="$HOME/Applications/Touchbar-Tierchen.app"
launchctl bootout "gui/$(id -u)/local.touchbar-tierchen" 2>/dev/null || true
pkill -x Touchbar-Tierchen 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/local.touchbar-tierchen.plist"
python3 -I "$(cd "$(dirname "$0")" && pwd)/hooks.py" remove
defaults delete local.touchbar-tierchen 2>/dev/null || true
rm -rf "$HOME/Library/Application Support/TouchbarTierchen" "$APP"
echo "Removed."
