# APNs: iOS-интеграция и включение

## Статус

На 2026-12-31 клиентская синхронизация APNs-токена с backend реализована, но доставка push-уведомлений на устройства ещё не включена:

- реализованы permission flow, `UNUserNotificationCenter` delegate, регистрация APNs и хранение токена в Keychain;
- добавлены разбор payload и переход в чат/уведомления, а также раздел «Уведомления» в настройках;
- `PushTokenCoordinator` регистрирует токен после входа/восстановления сессии, при получении нового APNs-токена, на foreground и по действию в настройках; перед пользовательским выходом токен снимается с ограниченным таймаутом;
- `Push Notifications` capability и `aps-environment` в сборку **не подключены**: есть только шаблон `Config/Tailly.entitlements` и комментарий в `project.yml`;
- backend API `registerPushToken`/`unregisterPushToken` реализован в `tailly_back_v2` (ветка `feature/apns`); отправка в APNs зависит от серверных ключей и выкатка;
- в Android `1.8.0` push-уведомлений нет, то есть это не часть паритета.

Без Apple Developer Program, Team ID и APNs Auth Key невозможно включить capability, получить APNs-токен и проверить доставку. Пока capability не подключена, permission можно запросить, но `registerForRemoteNotifications()` завершится ошибкой и токен получен не будет.

## Реализованная iOS-часть

- `Tailly/App/AppDelegate.swift`: `UIApplicationDelegate`, установка delegate для `UNUserNotificationCenter`, приём device token и ошибок регистрации.
- `Tailly/Core/Notifications/PushNotificationManager.swift`: запрос разрешения, `registerForRemoteNotifications()`, hex-преобразование токена, хранение в Keychain, статусы и ошибки для UI; на foreground APNs перерегистрируется только при уже выданном разрешении.
- `Tailly/Core/Notifications/PushTokenCoordinator.swift`: сериализованная регистрация/снятие токена, дедупликация по сессии, токену, environment и версии, ожидание входа и bounded unregister перед logout.
- `Tailly/Core/Networking/GraphQLOperations.swift` и `GraphQLClient+API.swift`: authenticated-мутации `registerPushToken` и `unregisterPushToken`.
- `Tailly/Core/Notifications/PushNotificationRouter.swift`: разбор payload и маршрутизация нажатий.
- `Tailly/Features/Profile/SettingsView.swift`: раздел «Уведомления» с состоянием разрешения и серверной регистрации, кнопкой APNs-регистрации и повтором отправки токена.
- `Tailly/App/MainTabView.swift`: переход по отложенному маршруту после входа/запуска.
- `project.yml` и `Info.plist`: `APNS_ENVIRONMENT` (`Debug=development`, `Release=production`) передаётся в приложение как `APNSEnvironment`; environment токена должен совпадать с подписью сборки.
- `Config/Tailly.entitlements`: шаблон capability, пока не подключён к target.
- XCTest: проверяются payload → маршрут, разбор environment, GraphQL-мутации и сценарии координатора.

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
2. Передавать version/build в backend, если это понадобится для диагностики (сейчас версия участвует только в клиентской дедупликации).
3. При необходимости расширить маршрутизацию: пост, клип, история, профиль.
4. Обновить privacy manifest/App Store privacy answers, если APNs-токен будет классифицирован как собираемые данные.
5. Следить, чтобы Release-сборка всегда подписывалась distribution-профилем. Release-сборка с development-профилем получит sandbox-токен, но отправит на backend `PRODUCTION`.

## Backend

Серверная часть реализована в `tailly_back_v2` в ветке `feature/apns`; описание
эксплуатации и ограничений — в `tailly_back_v2/docs/apns.md`.

### Хранение и API

Добавлена отдельная таблица `push_tokens`, не связанная с `Device` из сессий:

- `id`, `user_id`, `token`, `platform` (`ios`), `environment` (`sandbox`/`production`), `created_at`, `updated_at`;
- уникальность по `(platform, environment, token)`, чтобы один токен не дублировался и переходил к актуальному пользователю при новом входе;
- удаление при выходе из аккаунта через `unregisterPushToken`, при ответе APNs `410 Gone` / `BadDeviceToken` и каскадом при удалении пользователя;
- автоматическая чистка давно не обновлявшихся токенов пока не реализована; токен также перепривязывается к новому пользователю при входе.

Утверждённый контракт GraphQL (реализован в backend, ветка `feature/apns`):

```graphql
enum PushEnvironment {
  SANDBOX
  PRODUCTION
}

mutation RegisterPushToken($token: String!, $environment: PushEnvironment!) {
  registerPushToken(token: $token, environment: $environment)
}

mutation UnregisterPushToken($token: String!, $environment: PushEnvironment!) {
  unregisterPushToken(token: $token, environment: $environment)
}
```

Обе операции требуют JWT, environment обязателен в обеих. register идемпотентен и перепривязывает токен к текущему пользователю. Отправка push не должна возвращать чувствительные данные в GraphQL-ответе.

### APNs provider

- token-based authentication (ES256): Team ID, Key ID, `.p8` private key, bundle ID `ru.tailly.ios`;
- HTTP/2, заголовки `apns-push-type: alert`, `apns-topic`, `apns-priority`;
- sandbox `api.sandbox.push.apple.com` для Debug и production `api.push.apple.com` для TestFlight/App Store;
- проверка ответов APNs и удаление невалидных токенов при `410`/`BadDeviceToken`;
- ключ и Team ID задаются через секреты окружения backend, не в репозитории;
- `APNS_ENABLED=false` по умолчанию: хранение токенов и GraphQL-мутации работают, отправка включается после настройки ключей.

Триггеры: новое сообщение, новый подписчик, новый лайк. Payload не содержит
текста сообщений, имён и названий постов.

## Что нужно для включения реальной доставки

- Apple Developer Program: Team ID, APNs Auth Key (`.p8`), Key ID, доступ к App Store Connect;
- применить миграцию `0009_push_tokens` на backend-контуре;
- задать `APNS_ENABLED=true`, `APNS_TEAM_ID`, `APNS_KEY_ID`, `APNS_KEY_PEM`/`APNS_KEY_PATH`
  и `APNS_BUNDLE_ID=ru.tailly.ios` в окружении `tailly_back_v2`;
- подключить Push Notifications capability и подписанный provisioning profile;
- подписанная сборка и реальное устройство для проверки доставки.

GitHub-репозиторий уже используется для CI и unsigned IPA; этого достаточно для
проверки компиляции, но не для APNs: capability и доставка требуют Apple
Developer, подписи и настроенного backend.
