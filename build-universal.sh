#!/usr/bin/env bash
# 构建 Universal（arm64 + x86_64）版本的 MiTempMonitor.app
#
# 与 build.sh 的区别:
#   build.sh            —— 用当前机器的原生架构编译(arm64 Mac 上就是 arm64)
#   build-universal.sh  —— 同时编译 arm64 和 x86_64 并用 lipo 合成一个通用二进制
#
# 生成的 App 可在 Apple Silicon 和 Intel Mac 上直接运行。
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="MiTempMonitor"
APP_BUNDLE="${ROOT_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
MODULE_CACHE="/tmp/mitemp_swift_module_cache"

DEPLOY_TARGET="13.0"
ARCHES=(arm64 x86_64)

trap 'rm -rf "${MODULE_CACHE}"' EXIT

mkdir -p "${MODULE_CACHE}"
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

echo "1/5 Generating app icon..."
swift -module-cache-path "${MODULE_CACHE}" "${ROOT_DIR}/Resources/generate_icon.swift" "${RESOURCES_DIR}/AppIcon.icns"

echo "2/5 Compiling Swift sources for ${ARCHES[*]}..."
for ARCH in "${ARCHES[@]}"; do
    if [ "${ARCH}" = "x86_64" ]; then
        TARGET="x86_64-apple-macosx${DEPLOY_TARGET}"
    else
        TARGET="${ARCH}-apple-macos${DEPLOY_TARGET}"
    fi
    echo "    -> ${TARGET}"
    swiftc \
        -swift-version 5 \
        -O \
        -target "${TARGET}" \
        -module-cache-path "${MODULE_CACHE}" \
        -framework Foundation \
        -framework CoreBluetooth \
        -framework AppKit \
        -framework SwiftUI \
        "${ROOT_DIR}/Sources/Models.swift" \
        "${ROOT_DIR}/Sources/BLEManager.swift" \
        "${ROOT_DIR}/Sources/ContentView.swift" \
        "${ROOT_DIR}/Sources/main.swift" \
        -o "${MACOS_DIR}/${APP_NAME}.${ARCH}"
done

echo "3/5 Creating universal binary..."
lipo -create \
    "${MACOS_DIR}/${APP_NAME}.arm64" \
    "${MACOS_DIR}/${APP_NAME}.x86_64" \
    -output "${MACOS_DIR}/${APP_NAME}"
rm -f "${MACOS_DIR}/${APP_NAME}.arm64" "${MACOS_DIR}/${APP_NAME}.x86_64"
lipo -info "${MACOS_DIR}/${APP_NAME}"

echo "4/5 Copying Info.plist..."
cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"

echo "5/5 Ad-hoc signing ${APP_NAME}.app..."
codesign --force --deep --sign - "${APP_BUNDLE}"

echo "Done: ${APP_BUNDLE}"
