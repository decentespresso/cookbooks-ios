#!/bin/bash
# Screenshot one page of the Catalyst debug build: scripts/shot.sh <site path> <out.png> [width height]
# e.g. scripts/shot.sh "/cookbooks/indian/dishes/Butter Chicken" /tmp/butter.png 430 900
# extra launch arguments in $SHOT_ARGS, e.g. SHOT_ARGS="-lang de"
set -e
cd "$(dirname "$0")/.."
APP="build/Build/Products/Debug-maccatalyst/Decent Cookbooks.app"
W=${3:-430}; H=${4:-932}
pkill -x "Decent Cookbooks" 2>/dev/null || true; sleep 0.5
"$APP/Contents/MacOS/Decent Cookbooks" -open "$1" $SHOT_ARGS >/dev/null 2>&1 &
sleep 3
osascript -e "tell application \"System Events\" to tell (first process whose name is \"Decent Cookbooks\") to set size of front window to {$W, $H}" >/dev/null 2>&1 || true
sleep 1.2
ID=$(scripts/winid "Decent Cookbooks")
screencapture -x -o -l "$ID" "$2"
echo "$2"
