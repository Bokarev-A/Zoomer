# ТЗ: Zoom Quick Meeting для macOS

## 1. Общее описание

Нативное macOS-приложение, которое добавляет в системное контекстное меню (правый клик / двухпальцевый клик на трекпаде) пункт **«Создать Zoom-встречу»**. При клике приложение:

1. Создаёт новую Zoom-конференцию через REST API
2. Автоматически вставляет ссылку на конференцию в активное текстовое поле
3. Копирует ссылку в буфер обмена (как fallback)

**Цель:** одно действие пользователя = готовая ссылка на встречу в нужном поле.

---

## 2. Технологический стек

- **Язык:** Swift 5.9+
- **UI Framework:** SwiftUI (для окна настроек) + AppKit (для Service Extension)
- **Минимальная версия macOS:** 13.0 (Ventura)
- **Архитектура:** Universal Binary (Apple Silicon + Intel)
- **IDE:** Xcode 15+
- **Зависимости:** только стандартные Apple Frameworks, никаких CocoaPods/SPM-зависимостей если возможно

---

## 3. Структура проекта

```
ZoomQuickMeeting/
├── ZoomQuickMeeting.xcodeproj
├── ZoomQuickMeeting/                    # Главное приложение
│   ├── App/
│   │   ├── ZoomQuickMeetingApp.swift    # Entry point SwiftUI
│   │   └── AppDelegate.swift            # NSApplicationDelegate
│   ├── Views/
│   │   ├── SettingsView.swift           # Окно настроек
│   │   └── OnboardingView.swift         # Первый запуск + OAuth
│   ├── Services/
│   │   ├── ZoomAPIClient.swift          # Работа с Zoom REST API
│   │   ├── OAuthManager.swift           # OAuth 2.0 PKCE flow
│   │   ├── LocalCallbackServer.swift    # Временный HTTP-сервер для OAuth редиректа
│   │   ├── KeychainManager.swift        # Хранение токенов
│   │   └── TextInsertionService.swift   # Вставка текста в активное поле
│   ├── Models/
│   │   ├── ZoomMeeting.swift
│   │   └── OAuthToken.swift
│   └── Resources/
│       ├── Info.plist                   # Регистрация Service
│       └── Assets.xcassets
└── ZoomQuickMeetingService/             # Service Extension (опционально, см. п. 5)
    └── ServiceHandler.swift
```

---

## 4. OAuth-авторизация Zoom

### 4.1. Регистрация приложения в Zoom Marketplace

Перед разработкой пользователь (разработчик) должен:

1. Зайти на https://marketplace.zoom.us/
2. Создать **General App** (тип: User-managed app)
3. В разделе **Basic Information** включить тоггл **"Use Public Client OAuth"** — это активирует PKCE flow без client_secret
4. Получить `Client ID` и `Public Client ID`
5. Прокрутить вниз до раздела **OAuth Information** → поле **OAuth Redirect URL** → указать: `http://localhost:3000`
6. Запросить scope: `meeting:write:meeting` (раздел **Scopes** в левом меню)

> ⚠️ **Важно:** Zoom не принимает кастомные URL schemes (`zoomquickmeeting://`) в General App без Meeting SDK. Используем `http://localhost:3000` — стандартный подход для desktop OAuth (RFC 8252).

### 4.2. Реализация OAuth flow

Использовать **localhost redirect** — приложение поднимает временный HTTP-сервер на порту 3000, принимает редирект от Zoom и сразу останавливается. Для пользователя это незаметно.

**Последовательность:**

1. При первом запуске показать `OnboardingView` с кнопкой «Войти в Zoom»
2. Сгенерировать PKCE `code_verifier` и `code_challenge` (SHA-256)
3. Запустить локальный HTTP-сервер на `http://localhost:3000`
4. Открыть в браузере:
   ```
   https://zoom.us/oauth/authorize
     ?response_type=code
     &client_id={PUBLIC_CLIENT_ID}
     &redirect_uri=http://localhost:3000
     &code_challenge={code_challenge}
     &code_challenge_method=S256
   ```
5. После авторизации Zoom редиректит на `http://localhost:3000?code=XXX`
6. Локальный сервер перехватывает запрос, извлекает `code`, останавливается
7. Обменять `code` на токены через:
   ```
   POST https://zoom.us/oauth/token
     ?grant_type=authorization_code
     &code={code}
     &redirect_uri=http://localhost:3000
     &code_verifier={code_verifier}
     &client_id={PUBLIC_CLIENT_ID}
   ```
   *(без client_secret — PKCE flow)*
8. Сохранить `access_token` + `refresh_token` в **Keychain**
9. Реализовать автообновление токена через `refresh_token` (срок жизни access_token — 1 час)

**Реализация локального сервера** — через стандартный `Network` framework (NWListener) или простой `URLSessionWebSocketTask`. Слушать только `127.0.0.1:3000`, не `0.0.0.0`.

### 4.3. ХранениеCredentials

- **Public Client ID** — публичный, можно зашить в код или попросить пользователя вводить в настройках
- **Client Secret не используется** — PKCE flow не требует его для авторизации
- **access_token и refresh_token** — только в Keychain, никогда в UserDefaults или файлах

Для open source: каждый пользователь создаёт свой General App на своём аккаунте Zoom и вводит свой Public Client ID в настройках приложения. Это снимает проблему лимитов и зависимости от чужой инфраструктуры.

---

## 5. Интеграция с контекстным меню macOS

### 5.1. Механизм: macOS Services

Использовать **NSServices** — официальный API Apple для расширения контекстного меню.

В `Info.plist` главного приложения добавить **только** регистрацию NSServices (кастомный URL scheme не нужен — OAuth использует localhost):

```xml
<key>NSServices</key>
<array>
    <dict>
        <key>NSMenuItem</key>
        <dict>
            <key>default</key>
            <string>Создать Zoom-встречу</string>
        </dict>
        <key>NSMessage</key>
        <string>createZoomMeeting</string>
        <key>NSPortName</key>
        <string>ZoomQuickMeeting</string>
        <key>NSSendTypes</key>
        <array>
            <string>NSStringPboardType</string>
        </array>
        <key>NSReturnTypes</key>
        <array>
            <string>NSStringPboardType</string>
        </array>
        <key>NSRequiredContext</key>
        <dict>
            <key>NSTextContent</key>
            <string>Editable</string>
        </dict>
    </dict>
</array>
```

### 5.2. Обработчик Service

В `AppDelegate` зарегистрировать обработчик:

```swift
NSApp.servicesProvider = self

@objc func createZoomMeeting(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
    // 1. Создать встречу через Zoom API
    // 2. Положить join_url в pasteboard
    // 3. macOS сам вставит текст в поле
}
```

### 5.3. Активация Service в системе

После установки приложения пользователь должен включить Service:
- **Системные настройки → Клавиатура → Сочетания клавиш → Службы**
- Включить «Создать Zoom-встречу»
- Опционально: задать горячую клавишу (например, `⌘⇧Z`)

**Показать инструкцию в Onboarding** с кнопкой «Открыть настройки Служб» (deep link: `x-apple.systempreferences:com.apple.preference.keyboard?Shortcuts`)

---

## 6. Zoom API: создание встречи

### 6.1. Endpoint

```
POST https://api.zoom.us/v2/users/me/meetings
Authorization: Bearer {access_token}
Content-Type: application/json
```

### 6.2. Тело запроса (минимальное)

```json
{
    "topic": "Быстрая встреча",
    "type": 1,
    "settings": {
        "join_before_host": true,
        "waiting_room": false,
        "approval_type": 2
    }
}
```

`type: 1` = Instant Meeting (мгновенная встреча, без расписания).

### 6.3. Ответ

```json
{
    "id": 123456789,
    "join_url": "https://zoom.us/j/123456789?pwd=...",
    "password": "abc123",
    "start_url": "https://zoom.us/s/123456789?zak=..."
}
```

Использовать `join_url` для вставки.

### 6.4. Настройки встречи в UI

В окне настроек дать пользователю выбрать:
- ☑️ Включить зал ожидания
- ☑️ Разрешить присоединение до хоста
- ☑️ Требовать пароль
- 📝 Шаблон названия встречи (по умолчанию «Быстрая встреча»)
- 📝 Формат вставки: только ссылка / ссылка + пароль / кастомный шаблон

Пример кастомного шаблона:
```
Zoom-конференция: {join_url}
Идентификатор: {meeting_id}
Пароль: {password}
```

---

## 7. Вставка текста в активное поле

### 7.1. Основной способ (через Services API)

Когда Service вызывается через контекстное меню, macOS **автоматически** заменяет выделенный текст или вставляет результат в активное поле. Достаточно положить `join_url` в `NSPasteboard`, переданный в обработчик:

```swift
pboard.clearContents()
pboard.setString(joinURL, forType: .string)
```

### 7.2. Резервный способ (для горячих клавиш / меню-бара)

Если пользователь вызывает функцию не через контекстное меню, а через хоткей или иконку в menu bar:

1. Скопировать `join_url` в общий буфер обмена через `NSPasteboard.general`
2. Симулировать нажатие `⌘V` через `CGEvent`:

```swift
let source = CGEventSource(stateID: .hidSystemState)
let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
keyDown?.flags = .maskCommand
keyDown?.post(tap: .cghidEventTap)
```

⚠️ Для симуляции клавиш нужно разрешение **Accessibility** в System Settings → Privacy & Security → Accessibility.

---

## 8. UI: окно настроек

### 8.1. Вкладки

1. **Учётная запись**
   - Отображение email авторизованного пользователя Zoom
   - Кнопка «Выйти»
   - Кнопка «Войти заново»

2. **Параметры встречи**
   - Все настройки из п. 6.4

3. **Формат вставки**
   - Текстовое поле для шаблона
   - Превью с примером

4. **О программе**
   - Версия, ссылка на GitHub, лицензия

### 8.2. Menu Bar Icon

Добавить иконку в меню-бар (NSStatusItem) с пунктами:
- «Создать встречу и скопировать» (быстрый доступ без контекстного меню)
- «Настройки…»
- «Выйти»

---

## 9. Обработка ошибок

| Ошибка | Поведение |
|--------|-----------|
| Нет интернета | Показать NSAlert с текстом ошибки, скопировать в буфер сообщение «Не удалось создать встречу» |
| `access_token` истёк | Автоматически обновить через `refresh_token`, повторить запрос |
| `refresh_token` истёк | Показать NSAlert «Требуется повторная авторизация», открыть OAuth-flow |
| Zoom API вернул 429 (rate limit) | Показать уведомление, не пытаться повторить автоматически |
| Zoom API вернул 5xx | Показать NSAlert с предложением попробовать позже |
| Service вызван без авторизации | Показать NSAlert, открыть главное окно для логина |

Все уведомления — через `UNUserNotificationCenter` (системные нотификации), чтобы не блокировать рабочий поток пользователя.

---

## 10. Безопасность

- Токены **только в Keychain** (`kSecClassGenericPassword`, accessibility `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`)
- Все запросы к API — только HTTPS, с проверкой сертификата (по умолчанию URLSession)
- Использовать **PKCE** для OAuth flow (без client_secret)
- Локальный OAuth-сервер слушает только `127.0.0.1:3000`, не `0.0.0.0` — недоступен извне
- Sandbox: включить App Sandbox в `.entitlements`:
  - `com.apple.security.network.client = YES`
  - `com.apple.security.network.server = YES` (для локального OAuth-сервера)
  - `com.apple.security.app-sandbox = YES`
- Для симуляции клавиш — запросить Accessibility через `AXIsProcessTrustedWithOptions`

---

## 11. Подписание и нотарификация

- Подписать приложение через **Developer ID Application** сертификат
- Пройти **notarization** через `notarytool`
- Сборка через `xcodebuild archive` + `xcodebuild -exportArchive`
- Распространение: DMG-файл (создать через `create-dmg` или вручную)

Скрипт `build.sh` для CI:
```bash
xcodebuild archive -scheme ZoomQuickMeeting -archivePath ./build/app.xcarchive
xcodebuild -exportArchive -archivePath ./build/app.xcarchive -exportPath ./build/ -exportOptionsPlist ExportOptions.plist
xcrun notarytool submit ./build/ZoomQuickMeeting.app --wait --keychain-profile "AC_PASSWORD"
xcrun stapler staple ./build/ZoomQuickMeeting.app
```

---

## 12. Этапы разработки

### Этап 1: Базовый каркас (MVP)
- [ ] Создать Xcode-проект
- [ ] Настроить SwiftUI App + AppDelegate
- [ ] Реализовать `KeychainManager`
- [ ] Реализовать `LocalCallbackServer` (HTTP-сервер на localhost:3000)
- [ ] Реализовать `OAuthManager` с PKCE + localhost redirect
- [ ] Тест: успешная авторизация и сохранение токена

### Этап 2: Zoom API
- [ ] Реализовать `ZoomAPIClient.createMeeting()`
- [ ] Реализовать автообновление токена
- [ ] Тест: успешное создание встречи через API

### Этап 3: Service Extension
- [ ] Зарегистрировать NSServices в Info.plist
- [ ] Реализовать обработчик `createZoomMeeting`
- [ ] Тест: вставка ссылки в TextEdit, Mail, Notes

### Этап 4: UI настроек
- [ ] Окно настроек (SwiftUI)
- [ ] Onboarding с инструкцией активации Service
- [ ] Menu bar icon

### Этап 5: Полировка
- [ ] Обработка ошибок + уведомления
- [ ] Кастомный шаблон вставки
- [ ] Локализация (ru/en)

### Этап 6: Релиз
- [ ] Подписание + нотарификация
- [ ] Сборка DMG
- [ ] README + скриншоты

---

## 13. Критерии приёмки

1. ✅ В TextEdit вызов правого клика → «Службы» → «Создать Zoom-встречу» вставляет рабочую ссылку
2. ✅ Ссылка реально открывает Zoom-конференцию
3. ✅ После перезапуска приложения авторизация сохраняется
4. ✅ Через 1 час токен автоматически обновляется без участия пользователя
5. ✅ Работает в: TextEdit, Mail, Notes, Telegram (macOS native), Slack (native), Discord
6. ⚠️ В Chrome/Safari — работает через копирование в буфер + ручная вставка (или через хоткей)
7. ✅ Приложение проходит нотарификацию Apple

---

## 14. Что НЕ входит в MVP

- Расписание встреч (только instant meetings)
- Поддержка нескольких аккаунтов Zoom
- Поддержка Яндекс Телемоста (нет API)
- Расширения для браузеров
- Виджеты macOS
- Поддержка macOS < 13

---

## 15. Документация для Claude Code

При работе над проектом Claude Code должен:

1. **Перед началом любого этапа** — прочитать соответствующий раздел этого ТЗ
2. **При создании Swift-файлов** — следовать структуре из п. 3
3. **При работе с Keychain** — использовать только `Security` framework, без сторонних библиотек
4. **При работе с сетью** — использовать `URLSession` + `async/await`
5. **При сомнениях в Zoom API** — проверять актуальную документацию: https://developers.zoom.us/docs/api/
6. **Коммиты** — после каждого этапа из п. 12 делать отдельный коммит с осмысленным сообщением
7. **Тесты** — писать unit-тесты для `ZoomAPIClient`, `OAuthManager`, `KeychainManager` (через `XCTest`)

### Полезные ссылки

- Zoom API: https://developers.zoom.us/docs/api/meetings/
- Zoom OAuth (PKCE): https://developers.zoom.us/docs/integrations/oauth/
- RFC 8252 — OAuth для desktop apps (localhost redirect): https://datatracker.ietf.org/doc/html/rfc8252
- NSServices: https://developer.apple.com/documentation/foundation/nsservicesmenurequestor
- Keychain Services: https://developer.apple.com/documentation/security/keychain_services
- PKCE: https://datatracker.ietf.org/doc/html/rfc7636
- NWListener (локальный сервер): https://developer.apple.com/documentation/network/nwlistener
