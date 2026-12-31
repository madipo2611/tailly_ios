# APNs: план и текущие ограничения

## Статус

На 2026-12-31 APNs в iOS-приложении не включён. Причины:

- в Android `1.8.0` push-уведомлений нет, то есть это не часть паритета;
- backend не хранит APNs-токены, не имеет mutation для их регистрации и не отправляет запросы в APNs;
- у проекта пока нет Apple Developer Program, Team ID, APNs Auth Key и подписанной сборки. Без них нельзя включить Push Notifications capability и получить production-токен;
- APNs-токен из развития (sandbox) не подходит для TestFlight/App Store, поэтому нужны две среды и корректная подстановка окружения.

Добавлять `aps-environment` в текущую сборку без Apple Developer не стоит: это может сломать подпись и нынешний unsigned-IPA/AltStore путь, не дав работающих уведомлений.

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

Пример payload:

```json
{
  "aps": {
    "alert": { "title": "Tailly", "body": "Новое сообщение" },
    "sound": "default"
  },
  "type": "message",
  "chatId": 123
}
```

Для лайков/подписчиков можно отправлять `type=like`/`type=follow` и id объекта. Для перехода по уведомлению нужен универсальный parser в приложении.

## Предлагаемая iOS-часть

1. Добавить capability Push Notifications и entitlement `aps-environment` для подписанных сборок; для симулятора и unsigned IPA оставить возможность собирать без capability.
2. Добавить `UIApplicationDelegate`/`UNUserNotificationCenterDelegate`:
   - запрос разрешения на уведомления в понятный момент (после входа или в настройках, не на первом запуске до авторизации);
   - `registerForRemoteNotifications()` после разрешения;
   - conversion `Data` token → hex, хранение в Keychain;
   - регистрация токена через `registerPushToken` после входа и при смене токена;
   - снятие токена при выходе;
   - обработка APNs payload и tap: чат, уведомления, профиль/пост;
   - foreground-presentation и badge.
3. Добавить в настройки экран/строку «Уведомления» с состоянием разрешения и кнопкой открытия системных настроек.
4. Обновить privacy manifest/App Store privacy answers, если токен или push-контент будут классифицированы как собираемые данные.
5. Добавить тесты парсера payload/маршрутизации и регистрации токена (сеть — через существующий URLProtocol-стаб).

## Что нужно от пользователя для реализации

- Apple Developer Program: Team ID, APNs Auth Key (`.p8`), Key ID, доступ к App Store Connect;
- решение, можно ли менять Go-backend и применять миграцию БД;
- GitHub-репозиторий или macOS-раннер для подписанной сборки и проверки APNs на устройстве.

До получения этих данных iOS-клиент и backend намеренно не меняются: иначе получится неработающая настройка, которая вводит пользователя в заблуждение.
