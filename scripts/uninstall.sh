#!/bin/sh
# Removes everything install.sh set up: login item, hooks, the app and its saved settings.
set -e
APP="$HOME/Applications/TouchPet.app"
launchctl bootout "gui/$(id -u)/local.touch-pet" 2>/dev/null || true
pkill -x TouchPet 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/local.touch-pet.plist"
python3 -I "$(cd "$(dirname "$0")" && pwd)/hooks.py" remove
defaults delete local.touch-pet 2>/dev/null || true
rm -rf "$HOME/Library/Application Support/TouchPet" "$APP"
echo "Removed."
