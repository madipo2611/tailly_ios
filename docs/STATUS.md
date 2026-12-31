# Tailly iOS — статус и план продолжения

Обновлено: 2026-12-31. Версия приложения: `1.8.0 (11)`, iOS 17+, только iPhone.

## Состояние

Проект переработан из минимального SwiftUI-каркаса в функциональный клиент Tailly, ориентированный на паритет с Android `1.8.0`.

Реализовано:

- **Оболочка:** один корневой `NavigationStack`, пять вкладок (`Лента`, `Интересное`, `Клипы`, `Сообщения`, `Профиль`), плавающая кнопка создания, скрытие вкладок на вложенных маршрутах.
- **Авторизация:** вход/регистрация, восстановление сессии, Keychain, refresh JWT, понятные ошибки, защита от ложного выхода при неверном логине.
- **Лента:** меню, колокольчик, «Ваша история», кольца историй, рекомендации с `FollowButton`, посты, лайки, комментарии, удаление своих постов, 30-секундное обновление и пагинация.
- **Истории:** просмотр фото/видео, прогресс, тапы влево/вправо, удержание с паузой, реакции, ответы, просмотры, удаление своих историй, передача `markStoriesSeen` с фактической длительностью.
- **Интересное:** 30 рекомендаций, сетка 2×2, `view`/`interested`/`not_interested`, полноэкранные просмотрщики поста и клипа.
- **Клипы:** вертикальный pager, AVPlayer/AVPlayerLooper, лайки, комментарии (с паузой), удаление своих, модерация, обновление раз в 30 секунд.
- **Сообщения:** список с поиском, 6-секундное обновление, чат, история, отправка, статусы, автопрокрутка и `graphql-transport-ws` подписка с Bearer-заголовком и Origin.
- **Уведомления:** фильтры, объединение, сортировка, отметка прочитанными, 8-секундное обновление.
- **Профиль:** собственный и чужой, баннер, аватар с кольцом историй, статистика, вкладки `ПУБЛИКАЦИИ / КЛИПЫ / КОЛЛЕКЦИИ`, сетки, подписка/отписка, «Написать», настройки, загрузка аватара, смена пароля.
- **Коллекции:** сетка, создание, добавление архивных историй, обложка из первой выбранной истории.
- **Создание:** режимы история/пост/клип, системная камера iOS или PHPicker, превью, подпись, presigned S3-загрузка, модерация клипов.
- **Blobmoji:** 25 ассетов, парсер shortcode/алиасов, inline-рендер в сообщениях, комментариях, подписях, ленте и уведомлениях, inline-пикер в композерах.

## API-контракт

Источник истины: `tailly_back_v2/internal/http/graph/schema.graphql`.

Все 63 строковые GraphQL-операции в `Tailly/Core/Networking/GraphQLOperations.swift` проверены Node-валидатором `graphql` по актуальной схеме backend: ошибок нет.

Покрыты:

- `login`, `register`, `refreshTokens`, `me`, `updateProfile`, `uploadAvatar`, `changePassword`;
- посты, комментарии, лайки, удаление;
- presigned upload: `createMediaUpload`, `createPostFromUpload`, `createClip`, `createStory`;
- истории, просмотры, реакции, ответы, удаление, коллекции;
- клипы, комментарии, лайки, удаление;
- `exploreFeed`, `recordExploreInteraction`;
- чаты, сообщения, статусы, `messageStream`;
- уведомления и отметка прочитанными;
- подписки, подписчики, профили пользователей.

## Безопасность

- JWT только в Keychain; service-ключ и `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`; миграция старых токенов без service; очистка при выходе.
- Авторизация WebSocket в `Authorization`-заголовке, токен не попадает в URL.
- Presigned S3: HTTPS, точный allowlist `s3.regru.cloud`, порт 443 или отсутствует, без userinfo, без redirects, повторная проверка host ответа; токены не отправляются в S3.
- Лимиты 20/100 МБ и MIME-проверки до запроса; изображения нормализуются в JPEG; HEIC/HEIF и WebM отклоняются.
- ATS без исключений; `allowBackup`-аналог — отключённый file sharing и privacy manifest; лимиты камеры 30 секунд.
- Временные видео имеют file protection и удаляются при уходе/успехе/отмене.
- Сессия очищается при невалидном refresh; после выхода RootView возвращает экран входа.

## Проверки в этой среде

- `tree-sitter-swift`: 42 Swift-файла, 0 синтаксических ошибок.
- GraphQL-валидатор: 63 операции, 0 ошибок по схеме.
- `project.yml`, `.github/workflows/ios.yml`, Info.plist, privacy manifest и JSON ассетов разобраны валидаторами без ошибок.
- Реальный Swift 6.4.4 `swiftc -typecheck` (Linux, Fedora-тулчейн + локальные glibc-заголовки) прошёл для `Models.swift`, `GraphQLOperations.swift`, `JSONValue.swift`, `GraphQLClient.swift`, `GraphQLClient+API.swift`, `GraphQLSubscriptionClient.swift`, `UploadEndpointValidator.swift`, `TaillyValidation.swift`, `TaillyDateFormat.swift`, `Blobmoji.swift` — 0 ошибок. Для Linux-проверки использованы заглушки `SessionStore`/`AppConfiguration` и убрана SwiftUI-зависимость environment key.
- Запуск скомпилированных pure-logic проверок не выполнен: для линковки Linux-раннера не хватает полного GCC/runtime sysroot; typecheck при этом успешен.
- **Не выполнено:** `xcodebuild`, XCTest в iOS Simulator, установка на iPhone. В среде нет macOS/Xcode и подключённого устройства.

## Известные ограничения и отличия

- Камера использует системный `UIImagePickerController`, а не кастомный Android-подобный overlay с зумом/вспышкой/кольцом записи. Галерея и превью/публикация уже в стиле приложения.
- VK-реклама из Android не перенесена: нет iOS SDK и решения по рекламному контракту.
- Нет APNs/push-уведомлений.
- Нет Apple Sign-In и входа через сторонние сервисы.
- Backend не предоставляет удаление/переименование коллекции и удаление аккаунта; UI эти функции не показывает.
- Подпись/TestFlight не настроены: нужны Apple Developer account, Team ID, сертификат/профиль или App Store Connect API key.
- Ручной GitHub Actions workflow `iOS unsigned IPA` собирает неподписанный IPA, но его ещё нужно переподписать через AltStore/SideStore; для TestFlight нужна подписанная сборка.
- В Gitea нет macOS-раннера; GitHub Actions-воркфлоу требует GitHub-репозиторий или собственный macOS-раннер.

## Как продолжить

1. Запустить `xcodegen generate` на Mac и `xcodebuild test`; исправить ошибки компиляции, которые невозможно проверить без SwiftUI/Xcode.
2. Проверить на реальном iPhone вход, WebSocket-чат (Origin/handshake), загрузку S3, камеру и фоновое поведение.
3. Настроить подпись: `DEVELOPMENT_TEAM`, provisioning, затем TestFlight или unsigned IPA + AltStore.
4. Добавить кастомную AVFoundation-камеру с 30-секундной записью, вспышкой, фокусом и зумом.
5. Решить, переносить ли VK-рекламу.
6. Добавить APNs и серверную доставку push.
7. Расширить XCTest: WebSocket-фреймы, S3 redirect, optimistic like queue, story timing.
