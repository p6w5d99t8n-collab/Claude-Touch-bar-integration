#!/bin/sh
# Copies the app to ~/Applications, starts it at login and adds its hooks to the Claude Code settings.
# To undo all of it: scripts/uninstall.sh (there is a copy inside the app, under Contents/Resources).
set -e
cd "$(dirname "$0")/.."
APP="$HOME/Applications/Touchbar-Tierchen.app"
AGENT="$HOME/Library/LaunchAgents/local.touchbar-tierchen.plist"
[ -d build/Touchbar-Tierchen.app ] || scripts/build.sh

launchctl bootout "gui/$(id -u)/local.touchbar-tierchen" 2>/dev/null || true
pkill -x Touchbar-Tierchen 2>/dev/null || true
sleep 1

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$APP.new"
cp -RX build/Touchbar-Tierchen.app "$APP.new"
rm -rf "$APP"
mv "$APP.new" "$APP"
codesign --verify --strict "$APP"

python3 -I "$APP/Contents/Resources/hooks.py" add "$APP/Contents/MacOS/tierchen-hook"

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>local.touchbar-tierchen</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/Touchbar-Tierchen</string></array>
  <key>AssociatedBundleIdentifiers</key><string>local.touchbar-tierchen</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>Crashed</key><true/></dict>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
PLIST
plutil -lint -s "$AGENT"
launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "Installed $APP"
