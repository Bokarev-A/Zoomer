# Zoomer

Нативное macOS-приложение для мгновенного создания Zoom-встреч. Правый клик в любом текстовом поле → **Службы → Создать Zoom-встречу** — ссылка вставляется автоматически.

## Возможности

- **Правый клик → Создать Zoom-встречу** — ссылка вставляется прямо в текстовое поле
- **Иконка в menu bar** — быстрый доступ без контекстного меню
- **Instant Meeting** через Zoom API (type: 1, без расписания)
- **Автообновление токена** — авторизация сохраняется, токен обновляется автоматически
- **Кастомный шаблон вставки** — только ссылка / ссылка + пароль / свой формат
- **Локализация** — русский и английский интерфейс
- **Безопасность** — токены хранятся только в Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`)

## Совместимость

| Приложение | Поддержка |
|-----------|-----------|
| TextEdit, Notes, Mail | ✅ Полная (NSService) |
| Telegram, Slack, Discord (native) | ✅ Полная (NSService) |
| Chrome / Safari | ⚠️ Только через menu bar (копирует в буфер) |

**Требования:** macOS 13.0 Ventura и новее · Apple Silicon и Intel (Universal Binary)

## Установка

### Из DMG (рекомендуется)

1. Скачайте `Zoomer.dmg` из [Releases](../../releases)
2. Откройте DMG, перетащите приложение в `/Applications`
3. Запустите → войдите в Zoom

### Сборка из исходников

```bash
brew install xcodegen

git clone https://github.com/Bokarev-A/Zoomer.git
cd Zoomer/ZoomQuickMeeting

xcodegen generate
open ZoomQuickMeeting.xcodeproj
```

## Первый запуск

1. Запустите приложение — появится иконка **Z** в menu bar
2. Нажмите **«Войти в Zoom»** — откроется браузер для авторизации
3. После авторизации включите Service в системных настройках:
   - **Системные настройки → Клавиатура → Сочетания клавиш → Службы → Текст**
   - Включите **«Создать Zoom-встречу»**

## Использование

**Через контекстное меню:**
1. Поставьте курсор в любое текстовое поле
2. Правый клик → **Службы → Создать Zoom-встречу**
3. Ссылка вставлена автоматически

**Через menu bar:**
1. Нажмите иконку **Z** в menu bar
2. **Создать встречу** — ссылка копируется в буфер обмена

## Архитектура

```
ZoomQuickMeeting/
├── App/
│   ├── ZoomQuickMeetingApp.swift   # @main entry
│   └── AppDelegate.swift           # NSService handler + menu bar
├── Views/
│   └── SettingsView.swift          # Настройки
├── Services/
│   ├── OAuthManager.swift          # PKCE OAuth 2.0 flow
│   ├── LocalCallbackServer.swift   # HTTP-сервер localhost:3000
│   ├── ZoomAPIClient.swift         # Zoom REST API v2
│   ├── KeychainManager.swift       # Хранение токенов
│   └── ErrorHandler.swift          # Обработка ошибок
└── Models/
    ├── OAuthToken.swift
    ├── ZoomMeeting.swift
    └── ZoomUserProfile.swift
```

## Безопасность

- **PKCE OAuth 2.0** — без client_secret, авторизация напрямую с zoom.us
- **Keychain** — `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, токены не синхронизируются через iCloud
- **App Sandbox** — только `network.client` + `network.server` (для localhost OAuth)
- **Локальный OAuth-сервер** — слушает только `127.0.0.1:3000`, недоступен из сети

## Сборка релиза

Требуется Developer ID (Apple Developer Program) и настроенный `notarytool`:

```bash
./build.sh
# Результат: build/ZoomQuickMeeting.dmg (подписан + нотаризован)
```

## Лицензия

MIT
