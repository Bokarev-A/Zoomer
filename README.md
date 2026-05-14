# Zoom Quick Meeting

Нативное macOS-приложение, которое добавляет пункт **«Создать Zoom-встречу»** в контекстное меню (правый клик) любого текстового поля. Одно действие — готовая ссылка на встречу вставлена в нужное место.

## Возможности

- **Правый клик → Создать Zoom-встречу** — ссылка вставляется прямо в текстовое поле
- **Иконка в menu bar** — быстрый доступ без контекстного меню
- **Instant Meeting** через Zoom API (type: 1, без расписания)
- **Автообновление токена** — авторизация сохраняется, токен обновляется автоматически
- **Кастомный шаблон вставки** — только ссылка / ссылка + пароль / свой формат
- **Локализация** — русский и английский интерфейс
- **Безопасность** — токены хранятся только в Keychain (kSecAttrAccessibleWhenUnlockedThisDeviceOnly)

## Совместимость

| Приложение | Поддержка |
|-----------|-----------|
| TextEdit, Notes, Mail | ✅ Полная (NSService) |
| Telegram, Slack, Discord (native) | ✅ Полная (NSService) |
| Chrome / Safari | ⚠️ Только через menu bar (копирует в буфер) |

**Требования:** macOS 13.0 Ventura и новее · Apple Silicon и Intel

## Установка

### Из DMG (рекомендуется)

1. Скачайте `ZoomQuickMeeting.dmg` из [Releases](../../releases)
2. Откройте DMG, перетащите приложение в `/Applications`
3. Запустите — следуйте инструкциям Onboarding

### Сборка из исходников

```bash
# Зависимости
brew install xcodegen

# Клонировать
git clone https://github.com/you/zoom-quick-meeting
cd zoom-quick-meeting/ZoomQuickMeeting

# Сгенерировать Xcode-проект и открыть
xcodegen generate
open ZoomQuickMeeting.xcodeproj
```

## Настройка Zoom App

Приложение использует ваш собственный Zoom App — так нет лимитов и зависимости от чужой инфраструктуры.

1. Зайдите на [marketplace.zoom.us](https://marketplace.zoom.us)
2. **Develop → Build App → General App**
3. В разделе **Basic Information** включите тоггл **"Use Public Client OAuth"** (PKCE, без client_secret)
4. **OAuth Redirect URL:** `http://localhost:3000`
5. **Scopes:** добавьте `meeting:write:meeting`
6. Скопируйте **Public Client ID**

## Первый запуск

1. Запустите приложение — появится иконка в menu bar
2. Введите **Public Client ID** в поле настроек (или в Onboarding)
3. Нажмите **«Войти в Zoom»** — откроется браузер для авторизации
4. После авторизации следуйте инструкции активации Service:
   - **Системные настройки → Клавиатура → Сочетания клавиш → Службы → Текст**
   - Включите **«Создать Zoom-встречу»**
   - Опционально задайте горячую клавишу (например `⌘⇧Z`)

## Использование

**Через контекстное меню:**
1. Поставьте курсор в любое текстовое поле
2. Правый клик → **Службы → Создать Zoom-встречу**
3. Ссылка вставлена автоматически и скопирована в буфер

**Через menu bar:**
1. Нажмите иконку `⬤` в menu bar
2. **Создать встречу** — ссылка копируется в буфер
3. Вставьте вручную `⌘V`

## Сборка релиза

### Подготовка

```bash
# Сохраните учётные данные нотарификации
xcrun notarytool store-credentials "AC_PASSWORD" \
  --apple-id "your@email.com" \
  --team-id "XXXXXXXXXX" \
  --password "xxxx-xxxx-xxxx-xxxx"   # App-Specific Password с appleid.apple.com

# Вставьте Team ID в ExportOptions.plist
```

### Сборка

```bash
./build.sh
# Результат: build/ZoomQuickMeeting.dmg
```

Скрипт выполняет:
1. `xcodebuild archive` — сборка Release
2. `xcodebuild -exportArchive` — подписание Developer ID
3. `xcrun notarytool submit` — нотарификация Apple
4. `xcrun stapler staple` — прикрепление тикета
5. `scripts/make-dmg.sh` — упаковка в DMG

## Архитектура

```
ZoomQuickMeeting/
├── App/
│   ├── ZoomQuickMeetingApp.swift   # @main entry
│   └── AppDelegate.swift           # NSService handler + menu bar
├── Views/
│   ├── OnboardingView.swift        # Вход + активация Service
│   └── SettingsView.swift          # 4 вкладки настроек
├── Services/
│   ├── OAuthManager.swift          # PKCE OAuth 2.0 flow
│   ├── LocalCallbackServer.swift   # HTTP-сервер localhost:3000
│   ├── ZoomAPIClient.swift         # Zoom REST API v2
│   ├── KeychainManager.swift       # Хранение токенов
│   ├── TextInsertionService.swift  # CGEvent ⌘V simulation
│   └── ErrorHandler.swift          # Централизованная обработка ошибок
└── Models/
    ├── OAuthToken.swift
    ├── ZoomMeeting.swift
    └── ZoomUserProfile.swift
```

## Безопасность

- **PKCE OAuth** — без client_secret, каждый пользователь использует свой Zoom App
- **Keychain** — `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, токены не синхронизируются через iCloud
- **App Sandbox** — только `network.client` + `network.server` (для localhost OAuth)
- **Локальный OAuth-сервер** — слушает только `127.0.0.1:3000`, недоступен извне
- **Hardened Runtime** + нотарификация Apple

## Лицензия

MIT — делайте что хотите, attribution appreciated.
