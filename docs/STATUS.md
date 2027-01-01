# Tailly iOS — статус и план продолжения

Обновлено: 2027-01-01. Версия приложения: `1.8.0 (13)`, iOS 17+, только iPhone.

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
- **Создание:** режимы история/пост/клип, кастомная AVFoundation-камера или PHPicker, превью, подпись, presigned S3-загрузка, модерация клипов.
- **Камера:** AVFoundation-превью, фронтальная/задняя камера, фонарик, фокус по тапу, зум жестом, фото, запись видео по удержанию с лимитом 30 секунд, переключение режимов и подсказки по захвату; аудио записывается при разрешении, иначе видео сохраняется без звука.
- **Blobmoji:** 25 ассетов, парсер shortcode/алиасов, inline-рендер в сообщениях, комментариях, подписях, ленте и уведомлениях, inline-пикер в композерах.
- **APNs:** запрос разрешения, `AppDelegate`/`UNUserNotificationCenter`, регистрация APNs, хранение токена в Keychain, синхронизация токена с backend через GraphQL (`PushTokenCoordinator`), разбор payload для перехода в чат/уведомления и раздел «Уведомления» в настройках. Capability пока не подключена; серверный APNs API реализован в `tailly_back_v2` (master).
- **UI и доступность:** закреплённые вкладки профиля с полноценными hit-targets 44 pt, safe-area для `TaillyScreen`, клипов, камеры и экрана создания контента.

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

- JWT только в Keychain; service-ключ и `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`; миграция старых токенов без service; очистка при выходе.
- Refresh защищён version/generation-guard: устаревший ответ после logout или нового логина не сохраняет токены, а параллельные запросы переиспользуют уже обновлённый токен; ошибки Keychain не маскируются; после смены пароля локальная сессия завершается.
- Авторизация WebSocket в `Authorization`-заголовке, токен не попадает в URL; ошибки modern-протокола (включая `error.payload` массивом) разбираются корректно, при переподключении токен принудительно обновляется.
- Presigned S3: HTTPS, точный allowlist `s3.regru.cloud`, порт 443 или отсутствует, без userinfo, без redirects, повторная проверка host ответа; токены не отправляются в S3.
- Лимиты 20/100 МБ и MIME-проверки до запроса; изображения нормализуются в JPEG; HEIC/HEIF и WebM отклоняются.
- ATS без исключений; `allowBackup`-аналог — отключённый file sharing и privacy manifest (включая chat-сообщения и аудио; required-reason API не используются); лимиты камеры 30 секунд.
- Временные видео имеют file protection и удаляются при уходе/успехе/отмене.
- Сессия очищается при невалидном refresh; после выхода RootView возвращает экран входа.

## Проверки в этой среде

- `tree-sitter-swift`: 47 Swift-файлов, 0 синтаксических ошибок.
- GraphQL-валидатор: 63 операции, 0 ошибок по схеме.
- `project.yml`, `.github/workflows/ios.yml`, Info.plist, privacy manifest и JSON ассетов разобраны валидаторами без ошибок.
- Реальный Swift 6.4.4 `swiftc -typecheck` (Linux, Fedora-тулчейн + локальные glibc-заголовки) прошёл для `Models.swift`, `GraphQLOperations.swift`, `JSONValue.swift`, `GraphQLClient.swift`, `GraphQLClient+API.swift`, `GraphQLSubscriptionClient.swift`, `UploadEndpointValidator.swift`, `TaillyValidation.swift`, `TaillyDateFormat.swift`, `Blobmoji.swift`, `AppConfiguration.swift`, настоящего `SessionStore.swift` (с заглушками Combine/Security) и обоих XCTest-файлов через `@testable`-модуль — 0 ошибок. Для Linux убрана SwiftUI-зависимость environment key, Combine/Security заменены заглушками.
- Полная компиляция `swiftc -c` всех 45 файлов приложения (включая `CameraCaptureView.swift` и APNs-каркас) и обоих XCTest-файлов через Apple-совместимые заглушки SwiftUI/UIKit/AVFoundation/PhotosUI/CoreTransferable/Security/Combine/UserNotifications — 0 ошибок и предупреждений в файлах проекта; для тестов включён `@testable`.
- Запуск скомпилированных pure-logic проверок не выполнен: для линковки Linux-раннера не хватает полного GCC/runtime sysroot; typecheck при этом успешен.
- **Не выполнено локально:** `xcodebuild`, XCTest в iOS Simulator, установка на iPhone и реальная проверка AVFoundation-камеры/APNs. В рабочей среде нет macOS/Xcode; сборка запускается через GitHub Actions, а APNs-токен и доставка требуют Apple Developer.

## Известные ограничения и отличия

- Камера не проверена на реальном iPhone: жесты, фокус/экспозиция, переключение фронтальной/задней камеры, запись звука и поведение при прерываниях/фоне требуют проверки после сборки в Xcode.
- В камере нет горизонтальной ленты недавних медиа, как в Android; галерея открывается через PHPicker на экране создания.
- VK-реклама из Android не перенесена: нет iOS SDK и решения по рекламному контракту.
- APNs: клиентская регистрация токена и backend API готовы, но push не работает: capability `aps-environment` не подключена без Apple Developer, поэтому устройство не может зарегистрироваться в APNs; для доставки также нужны серверные ключи APNs. В Android 1.8.0 push отсутствует. Статус в [APNS.md](APNS.md).
- Нет Apple Sign-In и входа через сторонние сервисы.
- Backend не предоставляет удаление/переименование коллекции, удаление аккаунта и UGC reporting/blocking; UI эти функции не показывает.
- Нет серверной ревокации access/refresh-сессий и logout-mutation; iOS завершает локальную сессию после смены пароля, но скопированный refresh-token остаётся валидным до истечения. Для App Store нужны серверные account deletion и UGC moderation/reporting.
- `resendEmailConfirmation`/`requestEmailConfirmation` требуют аутентификации, поэтому недоступны на экране входа до подтверждения email; iOS показывает понятную инструкцию и маппит ошибку, но повторная отправка возможна только после появления публичного backend-endpoint.
- Незавершённые presigned-загрузки (приложение упало после PUT до finalize) могут оставлять pending-объекты в S3; нужен lifecycle rule или abort/finalize-recovery на backend.
- Хост загрузки жёстко ограничен `s3.regru.cloud`; production `S3_PUBLIC_ENDPOINT` должен совпадать с этим allowlist.
- Расширенные настройки сторис (visibility/replies/link) в Android находятся в неиспользуемом `StoryCameraFlow`; реальный Android flow публикует с FOLLOWERS/allowReplies=true, и iOS повторяет именно его.
- Подпись/TestFlight не настроены: нужны Apple Developer account, Team ID, сертификат/профиль или App Store Connect API key.
- GitHub Actions workflow `iOS unsigned IPA` собирает неподписанный IPA на push в `main`/`ios-1.8-parity` и вручную, но его ещё нужно переподписать через AltStore/SideStore; для TestFlight нужна подписанная сборка.
- В Gitea нет macOS-раннера; GitHub Actions-воркфлоу требует GitHub-репозиторий или собственный macOS-раннер.

## Как продолжить

1. Запустить `xcodegen generate` на Mac и `xcodebuild test`; исправить ошибки компиляции, которые невозможно проверить без SwiftUI/Xcode.
2. Проверить на реальном iPhone вход, WebSocket-чат (Origin/handshake), загрузку S3, камеру, запись звука и фоновое поведение.
3. Настроить подпись: `DEVELOPMENT_TEAM`, provisioning, затем TestFlight или unsigned IPA + AltStore.
4. Доработать камеру по результатам проверки на устройстве: лента недавних медиа, поведение при прерываниях и в фоне, при необходимости — отдельные настройки приватности сторис.
5. Решить, переносить ли VK-рекламу.
6. Включить APNs по плану [APNS.md](APNS.md): capability/entitlement в подписанной сборке, регистрация токена на backend, APNs-отправка; нужны Apple Developer и APNs key.
7. Расширить XCTest: WebSocket-фреймы, S3 redirect, optimistic like queue, story timing.
8. Закрыть backend-долги для App Store: серверная ревокация сессий/logout, account deletion, UGC reporting/blocking и публичная повторная отправка подтверждения email.
