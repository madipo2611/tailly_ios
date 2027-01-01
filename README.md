# Tailly iOS

Нативный SwiftUI-клиент Tailly для iPhone (iOS 17+). Проект собирается через XcodeGen и не тянет сторонних SDK: сеть, медиа, камера, видео и хранение токенов используют системные фреймворки Apple.

Актуальное состояние работ, контракт API, ограничения и следующие шаги: [docs/STATUS.md](docs/STATUS.md).

## Что уже есть

- Авторизация, регистрация, восстановление сессии, Keychain и refresh JWT.
- Лента: меню профиля/настроек/выхода, колокольчик уведомлений, «Ваша история», кольца историй, рекомендации пользователей, посты, лайки, комментарии и обновление ленты.
- Истории: полноэкранный просмотр фото/видео, пауза удержанием, реакции, ответы, просмотры и удаление своих историй.
- «Интересное»: сетка рекомендаций, `view`/`interested`/`not_interested`, полноэкранный просмотр поста или клипа.
- Клипы: вертикальный pager, AVPlayer, лайки, комментарии, удаление своих клипов, модерация и обновление ленты.
- Сообщения: список диалогов с поиском, чат с историей, отправка, статусы доставки/прочтения и WebSocket-подписка.
- Уведомления: фильтры «Все / Подписки / Лайки», объединение, отметка прочитанными и обновление.
- Профиль: публикации, клипы, коллекции, статистика, подписчики/подписки, настройки, загрузка аватара и смена пароля.
- Профиль другого пользователя: подписка/отписка, «Написать», сетки, коллекции и истории.
- Создание контента: история/пост/клип, кастомная AVFoundation-камера или галерея, превью, подпись и presigned-загрузка в S3.
- Камера: фронтальная/задняя, фонарик, фокус по тапу, зум жестом, фото и видео по удержанию, лимит 30 секунд, переключение режимов без выхода из камеры.
- APNs: разрешение на уведомления, `AppDelegate`/`UNUserNotificationCenter`, регистрация и хранение APNs-токена в Keychain, синхронизация токена с backend через GraphQL, разбор payload для перехода в чат/уведомления и раздел настроек.
- Коллекции: создание и добавление архивных историй, обложка из первой выбранной истории.
- Blobmoji: 25 кастомных эмодзи с inline-рендером в сообщениях, комментариях, подписях и уведомлениях и inline-пикером в композерах.

## Сборка на Mac

Требуются macOS, Xcode с iOS 17 SDK и [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
open Tailly.xcodeproj
```

Для запуска на симуляторе выберите схему `Tailly`. Для установки на iPhone задайте `DEVELOPMENT_TEAM` в `project.yml` или подпишите проект в Xcode. Версия приложения: `1.8.0 (13)`.

Запуск тестов из консоли:

```bash
xcodebuild test \
  -project Tailly.xcodeproj \
  -scheme Tailly \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

## CI

Workflow [.github/workflows/ios.yml](.github/workflows/ios.yml) поднимает `macos-15`, выбирает Xcode 16.4, генерирует проект и запускает XCTest. Он рассчитан на репозиторий, в корне которого лежит этот iOS-проект. Тестовый job не отключает code signing, чтобы Keychain-тесты работали с подписанным test host на симуляторе.

Важно: это GitHub Actions с macOS-раннером. В Gitea без собственного macOS-раннера этот workflow не даст полноценную сборку iOS. Бесплатный облачный macOS-раннер доступен в GitHub Actions; для приватных репозиториев действуют лимиты минут.

Workflow [.github/workflows/ios-unsigned.yml](.github/workflows/ios-unsigned.yml) собирает неподписанный IPA на macOS-раннере при push в `main`/`ios-1.8-parity` и вручную. Такой IPA нельзя установить на обычный iPhone напрямую и нельзя загрузить в TestFlight — он предназначен для переподписи через AltStore/SideStore или для дальнейшей подписанной сборки.

## iPhone без Mac

Локально на Linux собрать iOS-приложение нельзя: нужен Xcode. Практические варианты:

1. **GitHub Actions + TestFlight.** Запушить проект в GitHub, добавить Apple Developer account, Team ID и подпись/App Store Connect API key в Secrets, затем собирать подписанный архив в macOS-джобе. Это основной путь для установки на iPhone.
2. **Облачный Mac.** Запустить Xcode на арендованном Mac или macOS-раннере и установить приложение по USB/через TestFlight.
3. **AltStore/SideStore.** Собери неподписанный IPA через ручной GitHub Actions workflow `iOS unsigned IPA`, затем переподпиши его через AltStore/SideStore. Потребуется компьютер с AltServer для первичной установки. Это обходной путь для бесплатного Apple ID; он не заменяет TestFlight и требует отдельной настройки.

Только iPhone без Mac и без облачной macOS-сборки недостаточно для сборки подписанного IPA.

## API и безопасность

- Публичный endpoint: `https://tailly.ru/query`, WebSocket: `wss://tailly.ru/ws`.
- Access/refresh JWT хранятся только в Keychain с `WhenUnlockedThisDeviceOnly`; при выходе очищаются.
- WebSocket авторизуется `Authorization: Bearer` в handshake, не query-параметром.
- Медиа загружается по presigned URL только на `s3.regru.cloud` по HTTPS, без redirects и с повторной проверкой хоста ответа. Фото нормализуются в JPEG; HEIC/HEIF и WebM не отправляются.
- Включены ATS без исключений, privacy manifest, отключены file sharing/backup-export, лимиты 20 МБ для изображений и 100 МБ для видео.

Клиентская синхронизация APNs-токена и backend API готовы, но доставка пока не включена: capability `aps-environment` не подключена без Apple Developer, поэтому устройство не может зарегистрироваться в APNs. Статус и ограничения — в [docs/APNS.md](docs/APNS.md).

## Документация

- [docs/STATUS.md](docs/STATUS.md) — детальный статус, проверки, ограничения и план.
- [docs/APNS.md](docs/APNS.md) — реализованный iOS-каркас APNs, что осталось и что нужно для серверной части.
- `Tailly/Core/Networking/GraphQLOperations.swift` — все GraphQL-операции, сверенные со схемой backend.
- `TaillyTests/` — XCTest для транспорта, валидации, моделей, Keychain, политики камеры и APNs-маршрутизации.
