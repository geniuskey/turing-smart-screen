#!/bin/sh
# Build and install (or update) the LaunchAgent so the dashboard starts at login.
set -eu
cd "$(dirname "$0")"
label=com.geniuskey.turing-dashboard
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

swift build -c release
mkdir -p "$HOME/Library/LaunchAgents"
sed "s|__DIR__|$PWD|g" "$label.plist" > "$plist"
plutil -lint "$plist"

launchctl bootout "$domain/$label" 2>/dev/null || true
while launchctl print "$domain/$label" >/dev/null 2>&1; do sleep 0.5; done  # bootout is asynchronous
launchctl bootstrap "$domain" "$plist"
echo "started; log: $PWD/dashboard.log"
