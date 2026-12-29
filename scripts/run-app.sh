#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
swift build

app_path="$PWD/.build/ArcDock.app"
contents_path="$app_path/Contents"
resources_path="$contents_path/Resources"

rm -rf "$app_path"
mkdir -p "$contents_path/MacOS" "$resources_path"
cp .build/debug/ArcDock "$contents_path/MacOS/ArcDock"
cp Info.plist "$contents_path/Info.plist"
cp -R .build/debug/ArcDock_ArcDockApp.bundle "$app_path/ArcDock_ArcDockApp.bundle"
open "$app_path"
