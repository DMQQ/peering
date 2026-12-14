#!/bin/bash
# Draws every Home Screen widget at its iPhone size into PNGs, from the widget's own layouts and sample data, so a
# widget change can be looked at before it ships. Runs inside a booted simulator, where SwiftUI can draw it.
#
#   Tools/render-widgets.sh <output folder> [wallpaper image ...]
#
# Wallpapers stand in for the Macs' own; without them the Mac widgets draw their no-picture look.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:?usage: Tools/render-widgets.sh <output folder> [wallpaper image ...]}"
shift
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
SIMULATOR="${SIMULATOR_ID:-booted}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

SOURCES=()
while IFS= read -r file; do SOURCES+=("$file"); done < <(
    find PeeringWidget Shared -name '*.swift' ! -name PeeringWidgetBundle.swift ! -name LiveActivityPreviews.swift
)
SOURCES+=(Tools/WidgetRender/main.swift)

xcrun --sdk iphonesimulator swiftc -swift-version 6 \
    -target arm64-apple-ios18.0-simulator -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
    "${SOURCES[@]}" -o "$WORK/render-widgets"
xcrun simctl spawn "$SIMULATOR" "$WORK/render-widgets" "$OUT" "$@"
ls "$OUT"/*.png
