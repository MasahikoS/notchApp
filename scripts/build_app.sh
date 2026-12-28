#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${REPO_ROOT}/build"
APP_NAME="MacNoPocket"
APP_DIR="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

cd "${REPO_ROOT}"

echo "==> Building ${APP_NAME} (release) with SwiftPM..."
swift build -c release --product "${APP_NAME}"

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
if [[ ! -x "${BIN_PATH}" ]]; then
    echo "ERROR: Built executable not found at ${BIN_PATH}" >&2
    exit 1
fi

echo "==> Assembling app bundle under ${APP_DIR} (isolated from ~/Downloads)..."
rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"
cp "${REPO_ROOT}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"

echo "==> Validating Info.plist..."
plutil -lint "${CONTENTS_DIR}/Info.plist"

if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
    echo "==> Signing with identity: ${CODESIGN_IDENTITY}"
    codesign --force --deep --options runtime --sign "${CODESIGN_IDENTITY}" "${APP_DIR}"
else
    echo "==> Signing ad-hoc (-). NOTE: Ad-hoc rebuilds change cdhash and reset TCC permissions."
    echo "    See README.md to create a persistent self-signed Keychain certificate and pass CODESIGN_IDENTITY."
    codesign --force --deep --sign - "${APP_DIR}"
fi

echo "==> Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "${APP_DIR}"

echo "==> Done: ${APP_DIR}"
