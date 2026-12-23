#!/bin/sh
# Copies the app to ~/Applications, starts it at login and adds its hooks to the Claude Code settings.
# To undo all of it: scripts/uninstall.sh (there is a copy inside the app, under Contents/Resources).
set -e
cd "$(dirname "$0")/.."
APP="$HOME/Applications/TouchPet.app"
AGENT="$HOME/Library/LaunchAgents/local.touch-pet.plist"
# Versions 1.0 and 1.1 had another name. Their settings are taken over, and the old app goes once the new one is running.
OLD=local.touchbar-tierchen
[ -d build/TouchPet.app ] || scripts/build.sh

launchctl bootout "gui/$(id -u)/local.touch-pet" 2>/dev/null || true
pkill -x TouchPet 2>/dev/null || true
launchctl bootout "gui/$(id -u)/$OLD" 2>/dev/null || true
pkill -x Touchbar-Tierchen 2>/dev/null || true
sleep 1

if defaults read $OLD >/dev/null 2>&1 && ! defaults read local.touch-pet >/dev/null 2>&1; then
  defaults export $OLD - | defaults import local.touch-pet -
  echo "Took over the settings of Touchbar-Tierchen"
fi

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$APP.new"
cp -RX build/TouchPet.app "$APP.new"
rm -rf "$APP"
mv "$APP.new" "$APP"
codesign --verify --strict "$APP"

python3 -I "$APP/Contents/Resources/hooks.py" add "$APP/Contents/MacOS/touchpet-hook"

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>local.touch-pet</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/TouchPet</string></array>
  <key>AssociatedBundleIdentifiers</key><string>local.touch-pet</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>Crashed</key><true/></dict>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
PLIST
plutil -lint -s "$AGENT"
launchctl bootstrap "gui/$(id -u)" "$AGENT"

defaults delete $OLD 2>/dev/null || true
rm -rf "$HOME/Applications/Touchbar-Tierchen.app" "$HOME/Library/LaunchAgents/$OLD.plist" "$HOME/Library/Application Support/TouchbarTierchen"
echo "Installed $APP"
