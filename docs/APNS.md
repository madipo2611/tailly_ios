# APNs: каркас и следующие шаги

## Статус

На 2026-12-31 в iOS-приложении добавлен клиентский каркас APNs, но push-уведомления ещё не работают:

- реализованы permission flow, `UNUserNotificationCenter` delegate, регистрация APNs и хранение токена в Keychain;
- добавлены разбор payload и переход в чат/уведомления, а также раздел «Уведомления» в настройках;
- `Push Notifications` capability и `aps-environment` в сборку **не подключены**: есть только шаблон `Config/Tailly.entitlements` и комментарий в `project.yml`;
- токен пока не отправляется на backend: mutation регистрации отсутствует;
- backend не хранит push-токены, не имеет mutation для них и не отправляет запросы в APNs;
- в Android `1.8.0` push-уведомлений нет, то есть это не часть паритета.

Без Apple Developer Program, Team ID и APNs Auth Key невозможно включить capability, получить production-токен и проверить доставку. Без серверной части приложение может показать разрешение и APNs-токен, но уведомления не будут приходить.

## Реализованный iOS-каркас

- `Tailly/App/AppDelegate.swift`: `UIApplicationDelegate`, установка delegate для `UNUserNotificationCenter`, приём device token и ошибок регистрации.
- `Tailly/Core/Notifications/PushNotificationManager.swift`: запрос разрешения, `registerForRemoteNotifications()`, hex-преобразование токена, хранение в Keychain, статусы и ошибки для UI.
- `Tailly/Core/Notifications/PushNotificationRouter.swift`: разбор payload и маршрутизация нажатий.
- `Tailly/Features/Profile/SettingsView.swift`: раздел «Уведомления» с состоянием разрешения, кнопкой регистрации/настройками и честной пометкой, что серверная доставка пока не подключена.
- `Tailly/App/MainTabView.swift`: переход по отложенному маршруту после входа/запуска.
- `Config/Tailly.entitlements`: шаблон capability, пока не подключён к target.
- XCTest: `testPushNotificationRouting` проверяет payload → маршрут.

Поддерживаемый payload:

```json
{
  "aps": { "alert": { "title": "Tailly", "body": "Новое сообщение" }, "sound": "default" },
  "type": "message",
  "chatId": 123
}
```

`type=message` + `chatId` открывает чат; `type=follow`, `like`, `reaction`, `story_reaction`, `reply`, `notification` открывают экран уведомлений. Остальные payload просто открывают приложение.

## Что ещё нужно на iOS

1. Подключить `CODE_SIGN_ENTITLEMENTS: Config/Tailly.entitlements` после получения Apple Developer и переключить `aps-environment` на `production` для TestFlight/App Store.
2. Добавить GraphQL-операции регистрации/снятия токена и вызывать их после входа и при получении/изменении токена; при выходе снимать привязку.
3. Передавать в backend `environment` (`sandbox`/`production`) и версию приложения.
4. При необходимости расширить маршрутизацию: пост, клип, история, профиль.
5. Обновить privacy manifest/App Store privacy answers, если APNs-токен будет классифицирован как собираемые данные.

## Предлагаемая серверная часть

### Хранение и API

Нужна отдельная таблица токенов, не связанная с `Device` из сессий:

- `id`, `user_id`, `token`, `platform` (`ios`), `environment` (`sandbox`/`production`), `created_at`, `updated_at`;
- уникальность по `(platform, environment, token)`, чтобы один токен не дублировался и переходил к актуальному пользователю при новом входе;
- удаление при выходе из аккаунта или при ответе APNs `410 Gone` / `BadDeviceToken`;
- чистка токенов, которые не обновлялись заданное время.

Предлагаемый контракт GraphQL (нужно утвердить перед реализацией):

```graphql
enum PushEnvironment {
  SANDBOX
  PRODUCTION
}

mutation RegisterPushToken($token: String!, $environment: PushEnvironment!) {
  registerPushToken(token: $token, environment: $environment): Boolean!
}

mutation UnregisterPushToken($token: String!) {
  unregisterPushToken(token: $token): Boolean!
}
```

Обе операции должны быть доступны только аутентифицированному пользователю. Отправка push не должна возвращать чувствительные данные в GraphQL-ответе.

### APNs provider

- Token-based authentication (ES256): Team ID, Key ID, `.p8` private key, bundle ID `ru.tailly.ios`;
- HTTP/2, заголовки `apns-push-type: alert`, `apns-topic`, `apns-priority`, `apns-expiration`;
- sandbox `api.sandbox.push.apple.com` для DEBUG и production `api.push.apple.com` для TestFlight/App Store;
- проверка ответов APNs и удаление невалидных токенов;
- ключ и Team ID только в секретах деплоя, не в репозитории и не в Kubernetes-манифестах;
- флаг включения, чтобы можно было выкатить storage и клиент до появления ключей.

Триггеры минимум: новое сообщение, новый подписчик, новый лайк. Для сообщений лучше не отправлять текст в payload — достаточно «Новое сообщение» и `chatId`; содержимое остаётся в приложении.

## Что нужно от пользователя для включения

- Apple Developer Program: Team ID, APNs Auth Key (`.p8`), Key ID, доступ к App Store Connect;
- решение, можно ли менять Go-backend и применять миграцию БД;
- подписанная сборка для проверки APNs на реальном устройстве.

GitHub-репозиторий уже используется для CI и unsigned IPA; этого достаточно для проверки кода, но не для APNs: capability и доставка требуют Apple Developer и серверной части.
