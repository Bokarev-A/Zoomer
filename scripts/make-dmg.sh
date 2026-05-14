#!/usr/bin/env bash
# make-dmg.sh — создание DMG с drag-and-drop установкой
# Использует create-dmg если доступен, иначе hdiutil (встроенный).
#
# Использование: make-dmg.sh <путь к .app> <путь к выходному .dmg>

set -euo pipefail

APP_PATH="${1:?Укажите путь к .app}"
DMG_PATH="${2:?Укажите путь к выходному .dmg}"
APP_NAME="$(basename "$APP_PATH" .app)"
VOLUME_NAME="$APP_NAME"

if command -v create-dmg &>/dev/null; then
    # ── Способ 1: create-dmg (brew install create-dmg) ──────────────────────
    create-dmg \
        --volname "$VOLUME_NAME" \
        --volicon "$APP_PATH/Contents/Resources/AppIcon.icns" \
        --window-pos 200 120 \
        --window-size 600 400 \
        --icon-size 128 \
        --icon "$APP_NAME.app" 150 180 \
        --hide-extension "$APP_NAME.app" \
        --app-drop-link 450 180 \
        --no-internet-enable \
        "$DMG_PATH" \
        "$APP_PATH"
else
    # ── Способ 2: hdiutil (встроен в macOS) ─────────────────────────────────
    STAGING_DIR="$(mktemp -d)"
    trap 'rm -rf "$STAGING_DIR"' EXIT

    cp -R "$APP_PATH" "$STAGING_DIR/"
    # Симлинк на /Applications для drag-and-drop
    ln -s /Applications "$STAGING_DIR/Applications"

    TEMP_DMG="$(mktemp -u).dmg"
    hdiutil create \
        -volname "$VOLUME_NAME" \
        -srcfolder "$STAGING_DIR" \
        -ov \
        -format UDRW \
        "$TEMP_DMG"

    # Конвертируем в сжатый read-only DMG
    hdiutil convert "$TEMP_DMG" \
        -format UDZO \
        -imagekey zlib-level=9 \
        -o "$DMG_PATH"

    rm -f "$TEMP_DMG"
fi

echo "DMG создан: $DMG_PATH ($(du -sh "$DMG_PATH" | cut -f1))"
