#!/usr/bin/env bash
# build.sh — полный pipeline: сборка → подписание → нотарификация → staple → DMG
#
# Перед запуском настройте:
#   1. ExportOptions.plist — вставьте ваш Team ID
#   2. Сохраните учётные данные нотарификации:
#      xcrun notarytool store-credentials "AC_PASSWORD" \
#        --apple-id "your@email.com" \
#        --team-id "XXXXXXXXXX" \
#        --password "xxxx-xxxx-xxxx-xxxx"   # App-Specific Password с appleid.apple.com
#   3. Убедитесь что xcode-select указывает на Xcode.app:
#      sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
#
# Переменные окружения (можно переопределить):
#   SCHEME          — схема Xcode (по умолчанию ZoomQuickMeeting)
#   NOTARY_PROFILE  — имя профиля в Keychain (по умолчанию AC_PASSWORD)
#   BUILD_DIR       — папка для артефактов (по умолчанию ./build)

set -euo pipefail

SCHEME="${SCHEME:-ZoomQuickMeeting}"
NOTARY_PROFILE="${NOTARY_PROFILE:-AC_PASSWORD}"
BUILD_DIR="${BUILD_DIR:-./build}"
ARCHIVE_PATH="$BUILD_DIR/app.xcarchive"
EXPORT_PATH="$BUILD_DIR/export"
APP_PATH="$EXPORT_PATH/ZoomQuickMeeting.app"
DMG_PATH="$BUILD_DIR/ZoomQuickMeeting.dmg"
PROJECT_DIR="$(cd "$(dirname "$0")/ZoomQuickMeeting" && pwd)"

log() { echo "▶ $*"; }

# ─── Подготовка ───────────────────────────────────────────────────────────────
log "Cleaning build directory..."
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

# ─── Шаг 1: Регенерация Xcode-проекта ────────────────────────────────────────
log "Generating Xcode project..."
(cd "$PROJECT_DIR" && xcodegen generate --quiet)

# ─── Шаг 2: Archive ──────────────────────────────────────────────────────────
log "Archiving $SCHEME..."
xcodebuild archive \
    -project "$PROJECT_DIR/ZoomQuickMeeting.xcodeproj" \
    -scheme "$SCHEME" \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    -destination "platform=macOS" \
    CODE_SIGN_STYLE=Automatic \
    ENABLE_HARDENED_RUNTIME=YES \
    | xcpretty 2>/dev/null || true

if [ ! -d "$ARCHIVE_PATH" ]; then
    echo "❌ Archive failed: $ARCHIVE_PATH not found"
    exit 1
fi
log "Archive created: $ARCHIVE_PATH"

# ─── Шаг 3: Export (подписание Developer ID) ─────────────────────────────────
log "Exporting signed app..."
xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_PATH" \
    -exportOptionsPlist "$(dirname "$0")/ExportOptions.plist" \
    | xcpretty 2>/dev/null || true

if [ ! -d "$APP_PATH" ]; then
    echo "❌ Export failed: $APP_PATH not found"
    exit 1
fi
log "Signed app: $APP_PATH"

# ─── Шаг 4: Нотарификация ────────────────────────────────────────────────────
log "Zipping app for notarization..."
ZIP_PATH="$BUILD_DIR/ZoomQuickMeeting.zip"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

log "Submitting for notarization (this may take a few minutes)..."
xcrun notarytool submit "$ZIP_PATH" \
    --keychain-profile "$NOTARY_PROFILE" \
    --wait \
    --timeout 600

# ─── Шаг 5: Staple ───────────────────────────────────────────────────────────
log "Stapling notarization ticket..."
xcrun stapler staple "$APP_PATH"
xcrun stapler validate "$APP_PATH"
log "✅ Notarization successful"

# ─── Шаг 6: DMG ──────────────────────────────────────────────────────────────
log "Creating DMG..."
"$(dirname "$0")/scripts/make-dmg.sh" "$APP_PATH" "$DMG_PATH"

log ""
log "✅ Build complete!"
log "   App:  $APP_PATH"
log "   DMG:  $DMG_PATH"
