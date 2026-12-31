import XCTest
@testable import Tailly

final class TaillyFeatureTests: XCTestCase {
    func testUsernameValidationUsesUTF8ByteBounds() {
        XCTAssertNotNil(TaillyValidation.usernameError(""))
        XCTAssertNotNil(TaillyValidation.usernameError("ab"))
        XCTAssertNil(TaillyValidation.usernameError("abc"))
        XCTAssertNil(TaillyValidation.usernameError("Андрей"))
        XCTAssertNil(TaillyValidation.usernameError(String(repeating: "a", count: 30)))
        XCTAssertNotNil(TaillyValidation.usernameError(String(repeating: "a", count: 31)))
    }

    func testEmailValidation() {
        XCTAssertNil(TaillyValidation.emailError("user@example.com"))
        XCTAssertNotNil(TaillyValidation.emailError("user"))
        XCTAssertNotNil(TaillyValidation.emailError("user@"))
        XCTAssertNotNil(TaillyValidation.emailError("user@example."))
    }

    func testPasswordValidationUsesRuneAndUTF8Bounds() {
        XCTAssertNotNil(TaillyValidation.passwordError("1234567"))
        XCTAssertNil(TaillyValidation.passwordError("12345678"))
        XCTAssertNil(TaillyValidation.passwordError("пароль12"))
        XCTAssertNotNil(TaillyValidation.passwordError(String(repeating: "a", count: 73)))
    }

    func testFriendlyErrorMapsInvalidCredentials() {
        let message = TaillyValidation.friendlyMessage(
            for: GraphQLError(message: "invalid email or password")
        )
        XCTAssertEqual(message, "Неверный email или пароль.")
    }

    func testUploadEndpointValidationAcceptsOnlyAllowlistedS3HTTPS() throws {
        XCTAssertNoThrow(try UploadEndpointValidator.validate("https://s3.regru.cloud/path?signature=x"))
        XCTAssertNoThrow(try UploadEndpointValidator.validate("https://s3.regru.cloud:443/path"))

        for value in [
            "http://s3.regru.cloud/path",
            "https://evil.example/path",
            "https://s3.regru.cloud.evil.example/path",
            "https://user:pass@s3.regru.cloud/path",
            "https://s3.regru.cloud:8443/path",
            "https://s3.regru.cloud./path"
        ] {
            XCTAssertThrowsError(try UploadEndpointValidator.validate(value), value)
        }
    }

    func testDateFormattingParsesAndRejectsInvalidValues() {
        XCTAssertNotNil(TaillyDateFormat.date(from: "2026-12-31T10:00:00Z"))
        XCTAssertNotNil(TaillyDateFormat.date(from: "2026-12-31T10:00:00.123Z"))
        XCTAssertNil(TaillyDateFormat.date(from: "not-a-date"))
        XCTAssertEqual(TaillyDateFormat.relative("not-a-date"), "")
    }

    func testModelsDecodeServerPayloads() throws {
        struct MePayload: Decodable { let me: Me }
        let me = try JSONDecoder().decode(
            MePayload.self,
            from: Data("""
            {"me":{"id":1,"email":"a@example.com","username":"andy","avatar":"","followersCount":2,"followingCount":3}}
            """.utf8)
        ).me
        XCTAssertEqual(me.id, 1)
        XCTAssertNil(me.emailConfirmedAt)

        struct ChatsPayload: Decodable { let chats: [Chat] }
        let chats = try JSONDecoder().decode(
            ChatsPayload.self,
            from: Data("""
            {"chats":[{"id":7,"user1Id":1,"user2Id":2,"unreadCount":4,"createdAt":"2026-12-31T10:00:00Z","updatedAt":"2026-12-31T10:01:00Z","participant":{"id":2,"username":"friend","avatar":""},"lastMessage":{"id":9,"chatId":7,"senderId":2,"receiverId":1,"content":"hello","status":"SENT","createdAt":"2026-12-31T10:01:00Z"}}]}
            """.utf8)
        ).chats
        XCTAssertEqual(chats.first?.participant?.username, "friend")
        XCTAssertEqual(chats.first?.lastMessage?.content, "hello")

        struct ClipPayload: Decodable { let clip: Clip }
        let clip = try JSONDecoder().decode(
            ClipPayload.self,
            from: Data("""
            {"clip":{"id":5,"title":"clip","videoUrl":"https://example.com/video.mp4","thumbnailUrl":"https://example.com/p.jpg","commentsCount":1,"likesCount":2,"isLiked":false,"createdAt":"2026-12-31T10:00:00Z","moderationStatus":"APPROVED","moderationReason":"","author":{"id":3,"username":"creator","avatar":""}}}
            """.utf8)
        ).clip
        XCTAssertEqual(clip.title, "clip")
        XCTAssertEqual(clip.moderationStatus, "APPROVED")
    }

    func testSessionStoreRoundTripAndSignOut() {
        let session = SessionStore()
        session.signOut()
        defer { session.signOut() }

        session.save(accessToken: "access", refreshToken: "refresh")
        XCTAssertEqual(session.accessToken, "access")
        XCTAssertEqual(session.refreshToken, "refresh")

        session.signOut()
        XCTAssertNil(session.accessToken)
        XCTAssertNil(session.refreshToken)
    }

    func testSessionVersionRejectsStaleRefresh() {
        let session = SessionStore()
        session.signOut()
        defer { session.signOut() }

        XCTAssertTrue(session.save(accessToken: "access", refreshToken: "refresh"))
        let version = session.sessionVersion
        let generation = session.sessionGeneration
        XCTAssertTrue(
            session.saveRefreshedTokens(
                accessToken: "access-2",
                refreshToken: "refresh-2",
                expectedVersion: version
            )
        )
        XCTAssertEqual(session.accessToken, "access-2")
        XCTAssertEqual(session.sessionGeneration, generation)

        XCTAssertFalse(
            session.saveRefreshedTokens(
                accessToken: "stale-access",
                refreshToken: "stale-refresh",
                expectedVersion: version
            )
        )
        XCTAssertEqual(session.accessToken, "access-2")

        session.signOut()
        XCTAssertNotEqual(session.sessionGeneration, generation)
        XCTAssertFalse(
            session.saveRefreshedTokens(
                accessToken: "resurrected",
                refreshToken: "resurrected",
                expectedVersion: session.sessionVersion
            )
        )
        XCTAssertNil(session.accessToken)
        XCTAssertNil(session.refreshToken)
    }

    func testBlobmojiSegmentsAndAliases() {
        XCTAssertEqual(Blobmoji.definitions.count, 25)

        let segments = Blobmoji.segments(in: "Привет :gr: и :unknown:")
        XCTAssertEqual(segments.count, 4)
        XCTAssertEqual(segments[0], .text("Привет "))
        if case .emoji(let definition) = segments[1] {
            XCTAssertEqual(definition.id, "grin")
        } else {
            XCTFail("Expected grin emoji")
        }
        XCTAssertEqual(segments[2], .text(" и "))
        XCTAssertEqual(segments[3], .text(":unknown:"))

        let aliasSegments = Blobmoji.segments(in: ":grin: :he: :heart:")
        if case .emoji(let first) = aliasSegments[0],
           case .emoji(let second) = aliasSegments[2],
           case .emoji(let third) = aliasSegments[4] {
            XCTAssertEqual(first.id, "grin")
            XCTAssertEqual(second.id, "heart_eyes")
            XCTAssertEqual(third.id, "heart_eyes")
        } else {
            XCTFail("Expected alias shortcodes to resolve")
        }
    }

    func testBlobmojiShortcodeAppend() {
        XCTAssertEqual(Blobmoji.appending(":gr:", to: ""), ":gr:")
        XCTAssertEqual(Blobmoji.appending(":gr:", to: "Привет"), "Привет :gr:")
        XCTAssertEqual(Blobmoji.appending(":gr:", to: "Привет   "), "Привет :gr:")
    }

    func testCameraCapturePolicy() {
        XCTAssertEqual(TaillyCapturePolicy.holdThresholdNanoseconds, 220_000_000)

        XCTAssertTrue(TaillyCapturePolicy.startsVideoOnPress(mode: .clip))
        XCTAssertFalse(TaillyCapturePolicy.startsVideoOnPress(mode: .post))
        XCTAssertFalse(TaillyCapturePolicy.startsVideoOnPress(mode: .story))

        XCTAssertTrue(TaillyCapturePolicy.startsVideoAfterHold(mode: .story))
        XCTAssertFalse(TaillyCapturePolicy.startsVideoAfterHold(mode: .post))
        XCTAssertFalse(TaillyCapturePolicy.startsVideoAfterHold(mode: .clip))

        XCTAssertTrue(
            TaillyCapturePolicy.takesPhotoAfterRelease(mode: .post, videoIntent: false)
        )
        XCTAssertTrue(
            TaillyCapturePolicy.takesPhotoAfterRelease(mode: .story, videoIntent: false)
        )
        XCTAssertFalse(
            TaillyCapturePolicy.takesPhotoAfterRelease(mode: .clip, videoIntent: false)
        )
        XCTAssertFalse(
            TaillyCapturePolicy.takesPhotoAfterRelease(mode: .post, videoIntent: true)
        )

        XCTAssertEqual(
            TaillyCapturePolicy.progress(duration: 15, maximumSeconds: 30),
            0.5
        )
        XCTAssertEqual(
            TaillyCapturePolicy.progress(duration: 45, maximumSeconds: 30),
            1
        )
        XCTAssertEqual(
            TaillyCapturePolicy.progress(duration: -1, maximumSeconds: 30),
            0
        )
        XCTAssertEqual(
            TaillyCapturePolicy.progress(duration: 15, maximumSeconds: 0),
            0
        )
        XCTAssertEqual(TaillyCapturePolicy.formattedDuration(65), "01:05")
        XCTAssertEqual(TaillyCapturePolicy.formattedDuration(-1), "00:00")
    }

    func testPushNotificationRouting() {
        let message: [AnyHashable: Any] = ["type": "message", "chatId": 42]
        let stringMessage: [AnyHashable: Any] = ["type": "message", "chatId": "42"]
        let numberMessage: [AnyHashable: Any] = [
            "type": "message",
            "chatId": NSNumber(value: 42)
        ]
        XCTAssertEqual(
            PushNotificationRouter.route(from: message),
            .chat(ChatRoute(chatId: 42, participant: nil))
        )
        XCTAssertEqual(
            PushNotificationRouter.route(from: stringMessage),
            .chat(ChatRoute(chatId: 42, participant: nil))
        )
        XCTAssertEqual(
            PushNotificationRouter.route(from: numberMessage),
            .chat(ChatRoute(chatId: 42, participant: nil))
        )
        XCTAssertEqual(
            PushNotificationRouter.route(from: ["type": "follow"]),
            .notifications
        )
        XCTAssertEqual(
            PushNotificationRouter.route(from: ["type": "like"]),
            .notifications
        )
        XCTAssertNil(PushNotificationRouter.route(from: ["type": "message"]))
        XCTAssertNil(PushNotificationRouter.route(from: ["type": "unknown"]))
        XCTAssertNil(PushNotificationRouter.route(from: ["chatId": 42]))
        XCTAssertEqual(
            PushNotificationRouter.route(from: [
                "type": "MESSAGE",
                "chatId": "42"
            ]),
            .chat(ChatRoute(chatId: 42, participant: nil))
        )
        XCTAssertNil(
            PushNotificationRouter.route(from: [
                "type": "message",
                "chatId": "not-a-number"
            ])
        )
    }

    func testPushEnvironmentResolutionIsExplicitAndTestable() {
        XCTAssertEqual(
            PushEnvironment.resolve(configuredValue: "development", isDebugBuild: false),
            .sandbox
        )
        XCTAssertEqual(
            PushEnvironment.resolve(configuredValue: "production", isDebugBuild: true),
            .production
        )
        XCTAssertEqual(
            PushEnvironment.resolve(configuredValue: "SANDBOX", isDebugBuild: false),
            .sandbox
        )
        XCTAssertEqual(
            PushEnvironment.resolve(configuredValue: nil, isDebugBuild: true),
            .sandbox
        )
        XCTAssertEqual(
            PushEnvironment.resolve(configuredValue: nil, isDebugBuild: false),
            .production
        )
        XCTAssertEqual(
            PushEnvironment.resolve(
                configuredValue: "$(APNS_ENVIRONMENT)",
                isDebugBuild: true
            ),
            .sandbox
        )
        XCTAssertEqual(PushEnvironment.sandbox.graphQLValue, "SANDBOX")
        XCTAssertEqual(PushEnvironment.production.graphQLValue, "PRODUCTION")
    }
}
