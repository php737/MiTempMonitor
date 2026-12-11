#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="MiTempMonitor"
APP_BUNDLE="${ROOT_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
MODULE_CACHE="/tmp/mitemp_swift_module_cache"

trap 'rm -rf "${MODULE_CACHE}"' EXIT

mkdir -p "${MODULE_CACHE}"
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

echo "1/4 Generating app icon..."
swift -module-cache-path "${MODULE_CACHE}" "${ROOT_DIR}/Resources/generate_icon.swift" "${RESOURCES_DIR}/AppIcon.icns"

echo "2/4 Compiling Swift sources..."
swiftc \
    -swift-version 5 \
    -O \
    -module-cache-path "${MODULE_CACHE}" \
    -framework Foundation \
    -framework CoreBluetooth \
    -framework AppKit \
    -framework SwiftUI \
    "${ROOT_DIR}/Sources/Models.swift" \
    "${ROOT_DIR}/Sources/BLEManager.swift" \
    "${ROOT_DIR}/Sources/ContentView.swift" \
    "${ROOT_DIR}/Sources/main.swift" \
    -o "${MACOS_DIR}/${APP_NAME}"

echo "3/4 Copying Info.plist..."
cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"

echo "4/4 Ad-hoc signing ${APP_NAME}.app..."
codesign --force --deep --sign - "${APP_BUNDLE}"

echo "Done: ${APP_BUNDLE}"
