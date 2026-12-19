#!/bin/bash
# Builds PDFPresenter and assembles a double-clickable .app bundle.
set -euo pipefail
cd "$(dirname "$0")"

# CommandLineTools alone can compile the app, but does not ship XCTest on some
# macOS installations. Prefer the full Xcode toolchain when it is available so
# local builds and the documented verification commands use the same SDK.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

CONFIG="${1:-release}"
APP="${APP_BUNDLE:-PDFPresenter-DisplayMemory.app}"
APP_PARENT="$(cd "$(dirname "${APP}")" && pwd -P)"
if [[ "${APP_PARENT}" == "/Applications" || "${APP_PARENT}" == /Applications/* ]]; then
    echo "Refusing to overwrite an installed app in /Applications: ${APP}" >&2
    exit 2
fi
APP="${APP_PARENT}/$(basename "${APP}")"

echo "Building (${CONFIG})..."
swift build -c "${CONFIG}"
BIN="$(swift build -c "${CONFIG}" --show-bin-path)/PDFPresenter"

echo "Assembling ${APP}..."
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp "${BIN}" "${APP}/Contents/MacOS/PDFPresenter"
cp Resources/Info.plist "${APP}/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "${APP}/Contents/Resources/AppIcon.icns"

echo "Applying ad-hoc signature to the complete app bundle..."
codesign --force --sign - --timestamp=none "${APP}/Contents/MacOS/PDFPresenter"
codesign --force --deep --sign - --timestamp=none "${APP}"

echo "Verifying code signature..."
codesign --verify --deep --strict --all-architectures --verbose=2 "${APP}"

echo "Done -> ${APP}"
echo "Run with:  open ${APP} --args /path/to/slides.pdf"
echo "Or:        open ${APP}   (then Cmd-O)"
