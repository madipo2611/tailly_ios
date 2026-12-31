import Foundation

private struct LoginResponse: Decodable { let login: Tokens }
private struct RegisterResponse: Decodable { let register: RegisteredUser }
private struct RegisteredUser: Decodable { let id: Int; let username: String; let email: String }
private struct MeResponse: Decodable { let me: Me }
private struct UpdateProfileResponse: Decodable { let updateProfile: Me }
private struct UploadAvatarResponse: Decodable { let uploadAvatar: Me }
private struct ChangePasswordResponse: Decodable { let changePassword: Bool }
private struct RegisterPushTokenResponse: Decodable { let registerPushToken: Bool }
private struct UnregisterPushTokenResponse: Decodable { let unregisterPushToken: Bool }
private struct UserResponse: Decodable { let user: UserProfile }
private struct UsersResponse: Decodable { let users: [User] }
private struct IsFollowingResponse: Decodable { let isFollowing: Bool }
private struct FollowResponse: Decodable { let followUser: FollowResult }
private struct UnfollowResponse: Decodable { let unfollowUser: UnfollowResult }
private struct FollowersResponse: Decodable { let getFollowers: FollowersPage }
private struct FollowingResponse: Decodable { let getFollowing: FollowingPage }
private struct PostsResponse: Decodable { let postsPaginated: [Post] }
private struct PostResponse: Decodable { let post: Post }
private struct UserPostsResponse: Decodable { let getUserPosts: [Post] }
private struct CommentsResponse: Decodable { let comments: [Comment] }
private struct CreateCommentResponse: Decodable { let createComment: Comment }
private struct DeleteCommentResponse: Decodable { let deleteComment: Bool }
private struct LikePostResponse: Decodable { let likePost: PostLikeState }
private struct UnlikePostResponse: Decodable { let unlikePost: PostLikeState }
private struct DeletePostResponse: Decodable { let deletePost: Bool }
private struct CreatePostResponse: Decodable { let createPostFromUpload: Post }
private struct CreateMediaUploadResponse: Decodable { let createMediaUpload: MediaUpload }
private struct StoryFeedResponse: Decodable { let storyFeed: StoryFeed }
private struct UserStoriesResponse: Decodable { let userStories: StoryPage }
private struct ArchivedStoriesResponse: Decodable { let archivedStories: StoryPage }
private struct CreateStoryResponse: Decodable { let createStory: Story }
private struct DeleteStoryResponse: Decodable { let deleteStory: Bool }
private struct MarkStoriesSeenResponse: Decodable { let markStoriesSeen: Int }
private struct StoryViewersResponse: Decodable { let storyViewers: StoryViewPage }
private struct ReactToStoryResponse: Decodable { let reactToStory: StoryReactionResult }
private struct RemoveStoryReactionResponse: Decodable { let removeStoryReaction: Bool }
private struct SendStoryReplyResponse: Decodable { let sendStoryReply: StoryReplyResult }
private struct HighlightsResponse: Decodable { let highlights: HighlightPage }
private struct HighlightStoriesResponse: Decodable { let highlightStories: StoryPage }
private struct AddStoriesToHighlightResponse: Decodable { let addStoriesToHighlight: Highlight }
private struct ClipsResponse: Decodable { let clips: [Clip] }
private struct ClipResponse: Decodable { let clip: Clip }
private struct UserClipsResponse: Decodable { let userClips: [Clip] }
private struct ClipCommentsResponse: Decodable { let clipComments: [ClipComment] }
private struct LikeClipResponse: Decodable { let likeClip: ClipLikeState }
private struct UnlikeClipResponse: Decodable { let unlikeClip: ClipLikeState }
private struct CreateClipCommentResponse: Decodable { let createClipComment: ClipComment }
private struct DeleteClipCommentResponse: Decodable { let deleteClipComment: Bool }
private struct CreateClipResponse: Decodable { let createClip: Clip }
private struct DeleteClipResponse: Decodable { let deleteClip: Bool }
private struct ExploreResponse: Decodable { let exploreFeed: [ExploreItem] }
private struct RecordInteractionResponse: Decodable { let recordExploreInteraction: Bool }
private struct ChatsResponse: Decodable { let getUserChats: [Chat] }
private struct ChatResponse: Decodable { let getChat: Chat }
private struct ChatMessagesResponse: Decodable { let getChatMessages: [Message] }
private struct SendMessageResponse: Decodable { let sendMessage: Message }
private struct CreateChatResponse: Decodable { let createChat: CreatedChat }
private struct UpdateMessageStatusResponse: Decodable { let updateMessageStatus: Message }
private struct SubscriptionNotificationsResponse: Decodable { let getSubscriptionNotifications: SubscriptionNotificationsPage }
private struct LikeNotificationsResponse: Decodable { let getLikeNotifications: LikeNotificationsPage }
private struct MarkNotificationResponse: Decodable { let markNotificationAsRead: MarkNotificationReadResult }
private struct MarkLikeNotificationResponse: Decodable { let markLikeNotificationAsRead: MarkNotificationReadResult }
private struct MarkAllLikeNotificationsResponse: Decodable { let markAllLikeNotificationsAsRead: MarkNotificationReadResult }

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

extension GraphQLClient {
    // MARK: - Authentication and profile

    func login(email: String, password: String) async throws -> Tokens {
        let response: LoginResponse = try await performWithoutAuthRefresh(
            GraphQLOperations.login,
            variables: ["input": .object(["email": .string(email), "password": .string(password)])]
        )
        return response.login
    }

    @discardableResult
    func register(username: String, email: String, password: String) async throws -> Int {
        let response: RegisterResponse = try await performWithoutAuthRefresh(
            GraphQLOperations.register,
            variables: [
                "input": .object([
                    "username": .string(username),
                    "email": .string(email),
                    "password": .string(password)
                ])
            ]
        )
        return response.register.id
    }

    func me() async throws -> Me {
        let response: MeResponse = try await perform(GraphQLOperations.me)
        return response.me
    }

    func updateProfile(username: String, email: String, avatar: String) async throws -> Me {
        let response: UpdateProfileResponse = try await perform(
            GraphQLOperations.updateProfile,
            variables: [
                "username": .string(username),
                "email": .string(email),
                "avatar": .string(avatar)
            ]
        )
        return response.updateProfile
    }

    func uploadAvatar(data: Data, mimeType: String = "image/jpeg") async throws -> Me {
        let normalizedMime = mimeType.lowercased()
        guard ["image/jpeg", "image/png", "image/webp"].contains(normalizedMime) else {
            throw GraphQLError(message: "Аватар должен быть JPEG, PNG или WebP.")
        }
        guard !data.isEmpty, data.count <= AppConfiguration.maxAvatarUploadBytes else {
            throw GraphQLError(message: "Аватар не должен превышать 10 МБ.")
        }
        let extensionName: String
        switch normalizedMime {
        case "image/png": extensionName = "png"
        case "image/webp": extensionName = "webp"
        default: extensionName = "jpg"
        }
        let response: UploadAvatarResponse = try await performUpload(
            GraphQLOperations.uploadAvatar,
            variables: [:],
            upload: GraphQLUpload(
                data: data,
                filename: "avatar.\(extensionName)",
                mimeType: normalizedMime
            ),
            variableName: "avatar"
        )
        return response.uploadAvatar
    }

    func changePassword(oldPassword: String, newPassword: String) async throws -> Bool {
        let response: ChangePasswordResponse = try await perform(
            GraphQLOperations.changePassword,
            variables: [
                "oldPassword": .string(oldPassword),
                "newPassword": .string(newPassword)
            ]
        )
        return response.changePassword
    }

    // MARK: - Push notifications

    /// Registers the APNs token for the authenticated user. Uses the normal
    /// authenticated request path, including JWT refresh and one retry.
    func registerPushToken(token: String, environment: PushEnvironment) async throws {
        let response: RegisterPushTokenResponse = try await perform(
            GraphQLOperations.registerPushToken,
            variables: [
                "token": .string(token),
                "environment": .string(environment.graphQLValue)
            ]
        )
        guard response.registerPushToken else {
            throw GraphQLError(message: "Сервер не подтвердил регистрацию push-токена.")
        }
    }

    /// Removes the APNs token from the authenticated user's account. The
    /// environment is required because a token is valid only in one APNs
    /// environment.
    func unregisterPushToken(token: String, environment: PushEnvironment) async throws {
        let response: UnregisterPushTokenResponse = try await perform(
            GraphQLOperations.unregisterPushToken,
            variables: [
                "token": .string(token),
                "environment": .string(environment.graphQLValue)
            ]
        )
        guard response.unregisterPushToken else {
            throw GraphQLError(message: "Сервер не подтвердил удаление push-токена.")
        }
    }

    func user(id: Int) async throws -> UserProfile {
        let response: UserResponse = try await perform(
            GraphQLOperations.user,
            variables: ["id": .int(id)]
        )
        return response.user
    }

    func users() async throws -> [User] {
        let response: UsersResponse = try await perform(GraphQLOperations.users)
        return response.users
    }

    func isFollowing(userId: Int) async throws -> Bool {
        let response: IsFollowingResponse = try await perform(
            GraphQLOperations.isFollowing,
            variables: ["followingId": .int(userId)]
        )
        return response.isFollowing
    }

    func follow(userId: Int) async throws -> FollowResult {
        let response: FollowResponse = try await perform(
            GraphQLOperations.followUser,
            variables: ["followingId": .int(userId)]
        )
        return response.followUser
    }

    func unfollow(userId: Int) async throws -> UnfollowResult {
        let response: UnfollowResponse = try await perform(
            GraphQLOperations.unfollowUser,
            variables: ["followingId": .int(userId)]
        )
        return response.unfollowUser
    }

    func followers(userId: Int, limit: Int = 30, offset: Int = 0) async throws -> FollowersPage {
        let response: FollowersResponse = try await perform(
            GraphQLOperations.followers,
            variables: [
                "userId": .int(userId),
                "limit": .int(limit),
                "offset": .int(offset)
            ]
        )
        return response.getFollowers
    }

    func following(userId: Int, limit: Int = 30, offset: Int = 0) async throws -> FollowingPage {
        let response: FollowingResponse = try await perform(
            GraphQLOperations.following,
            variables: [
                "userId": .int(userId),
                "limit": .int(limit),
                "offset": .int(offset)
            ]
        )
        return response.getFollowing
    }

    // MARK: - Posts

    func posts(limit: Int = AppConfiguration.pageSize, offset: Int = 0) async throws -> [Post] {
        let response: PostsResponse = try await perform(
            GraphQLOperations.posts,
            variables: ["limit": .int(limit), "offset": .int(offset)]
        )
        return response.postsPaginated
    }

    func post(id: Int) async throws -> Post {
        let response: PostResponse = try await perform(
            GraphQLOperations.post,
            variables: ["id": .int(id)]
        )
        return response.post
    }

    func userPosts(userId: Int) async throws -> [Post] {
        let response: UserPostsResponse = try await perform(
            GraphQLOperations.userPosts,
            variables: ["userId": .int(userId)]
        )
        return response.getUserPosts
    }

    func comments(postId: Int) async throws -> [Comment] {
        let response: CommentsResponse = try await perform(
            GraphQLOperations.postComments,
            variables: ["postId": .int(postId)]
        )
        return response.comments
    }

    func createComment(postId: Int, content: String, parentCommentId: Int? = nil) async throws -> Comment {
        let response: CreateCommentResponse = try await perform(
            GraphQLOperations.createComment,
            variables: [
                "postId": .int(postId),
                "content": .string(content),
                "parentCommentId": parentCommentId.map(JSONValue.int) ?? .null
            ]
        )
        return response.createComment
    }

    func deleteComment(id: Int) async throws -> Bool {
        let response: DeleteCommentResponse = try await perform(
            GraphQLOperations.deleteComment,
            variables: ["id": .int(id)]
        )
        return response.deleteComment
    }

    func likePost(postId: Int) async throws -> PostLikeState {
        let response: LikePostResponse = try await perform(
            GraphQLOperations.likePost,
            variables: ["postId": .int(postId)]
        )
        return response.likePost
    }

    func unlikePost(postId: Int) async throws -> PostLikeState {
        let response: UnlikePostResponse = try await perform(
            GraphQLOperations.unlikePost,
            variables: ["postId": .int(postId)]
        )
        return response.unlikePost
    }

    func deletePost(id: Int) async throws -> Bool {
        let response: DeletePostResponse = try await perform(
            GraphQLOperations.deletePost,
            variables: ["id": .int(id)]
        )
        return response.deletePost
    }

    // MARK: - Uploads

    func uploadMedia(
        data: Data,
        filename: String,
        mimeType: String,
        kind: MediaUploadKind
    ) async throws -> String {
        try validateMedia(size: data.count, mimeType: mimeType, kind: kind)
        let upload = try await createMediaUpload(
            kind: kind,
            filename: filename,
            contentType: mimeType.lowercased(),
            sizeBytes: data.count
        )
        let request = try makeUploadRequest(upload: upload, mimeType: mimeType)
        try await put(data: data, request: request)
        return upload.objectKey
    }

    func uploadMedia(
        fileURL: URL,
        filename: String? = nil,
        mimeType: String,
        kind: MediaUploadKind
    ) async throws -> String {
        let values = try fileURL.resourceValues(forKeys: [.fileSizeKey])
        guard let size = values.fileSize, size > 0 else {
            throw GraphQLError(message: "Выбранный файл пуст.")
        }
        try validateMedia(size: size, mimeType: mimeType, kind: kind)
        let upload = try await createMediaUpload(
            kind: kind,
            filename: filename ?? fileURL.lastPathComponent,
            contentType: mimeType.lowercased(),
            sizeBytes: size
        )
        let request = try makeUploadRequest(upload: upload, mimeType: mimeType)
        try await put(fileURL: fileURL, request: request)
        return upload.objectKey
    }

    func createPost(title: String, imageData: Data, mimeType: String = "image/jpeg") async throws -> Post {
        let objectKey = try await uploadMedia(
            data: imageData,
            filename: "post-\(UUID().uuidString).\(fileExtension(for: mimeType))",
            mimeType: mimeType,
            kind: .post
        )
        let response: CreatePostResponse = try await perform(
            GraphQLOperations.createPostFromUpload,
            variables: ["title": .string(title), "objectKey": .string(objectKey)]
        )
        return response.createPostFromUpload
    }

    func createClip(title: String?, videoData: Data, mimeType: String) async throws -> Clip {
        let objectKey = try await uploadMedia(
            data: videoData,
            filename: "clip-\(UUID().uuidString).\(fileExtension(for: mimeType))",
            mimeType: mimeType,
            kind: .clip
        )
        return try await createClip(title: title, objectKey: objectKey)
    }

    func createClip(title: String?, videoURL: URL, mimeType: String) async throws -> Clip {
        let objectKey = try await uploadMedia(
            fileURL: videoURL,
            filename: "clip-\(UUID().uuidString).\(fileExtension(for: mimeType))",
            mimeType: mimeType,
            kind: .clip
        )
        return try await createClip(title: title, objectKey: objectKey)
    }

    func createStory(
        caption: String?,
        imageData: Data,
        mimeType: String,
        visibility: String = "FOLLOWERS",
        allowReplies: Bool = true
    ) async throws -> Story {
        let objectKey = try await uploadMedia(
            data: imageData,
            filename: "story-\(UUID().uuidString).\(fileExtension(for: mimeType))",
            mimeType: mimeType,
            kind: .story
        )
        return try await createStory(
            caption: caption,
            objectKey: objectKey,
            visibility: visibility,
            allowReplies: allowReplies
        )
    }

    func createStory(
        caption: String?,
        videoURL: URL,
        mimeType: String,
        visibility: String = "FOLLOWERS",
        allowReplies: Bool = true
    ) async throws -> Story {
        let objectKey = try await uploadMedia(
            fileURL: videoURL,
            filename: "story-\(UUID().uuidString).\(fileExtension(for: mimeType))",
            mimeType: mimeType,
            kind: .story
        )
        return try await createStory(
            caption: caption,
            objectKey: objectKey,
            visibility: visibility,
            allowReplies: allowReplies
        )
    }

    // MARK: - Stories and highlights

    func storyFeed(
        limit: Int = AppConfiguration.pageSize,
        pageToken: String? = nil,
        unseenOnly: Bool = false
    ) async throws -> StoryFeed {
        let response: StoryFeedResponse = try await perform(
            GraphQLOperations.storyFeed,
            variables: [
                "limit": .int(limit),
                "pageToken": pageToken.map(JSONValue.string) ?? .null,
                "unseenOnly": .bool(unseenOnly)
            ]
        )
        return response.storyFeed
    }

    func userStories(
        userId: Int,
        limit: Int = AppConfiguration.pageSize,
        pageToken: String? = nil,
        scope: String = "ACTIVE"
    ) async throws -> StoryPage {
        let response: UserStoriesResponse = try await perform(
            GraphQLOperations.userStories,
            variables: [
                "userId": .int(userId),
                "limit": .int(limit),
                "pageToken": pageToken.map(JSONValue.string) ?? .null,
                "scope": .string(scope)
            ]
        )
        return response.userStories
    }

    func archivedStories(limit: Int = AppConfiguration.pageSize, pageToken: String? = nil) async throws -> StoryPage {
        let response: ArchivedStoriesResponse = try await perform(
            GraphQLOperations.archivedStories,
            variables: [
                "limit": .int(limit),
                "pageToken": pageToken.map(JSONValue.string) ?? .null
            ]
        )
        return response.archivedStories
    }

    func highlights(profileUserId: Int, limit: Int = AppConfiguration.pageSize, pageToken: String? = nil) async throws -> HighlightPage {
        let response: HighlightsResponse = try await perform(
            GraphQLOperations.highlights,
            variables: [
                "profileUserId": .int(profileUserId),
                "limit": .int(limit),
                "pageToken": pageToken.map(JSONValue.string) ?? .null
            ]
        )
        return response.highlights
    }

    func highlightStories(highlightId: Int, limit: Int = AppConfiguration.pageSize, pageToken: String? = nil) async throws -> StoryPage {
        let response: HighlightStoriesResponse = try await perform(
            GraphQLOperations.highlightStories,
            variables: [
                "highlightId": .int(highlightId),
                "limit": .int(limit),
                "pageToken": pageToken.map(JSONValue.string) ?? .null
            ]
        )
        return response.highlightStories
    }

    func addStoriesToHighlight(
        highlightId: Int?,
        storyIds: [Int],
        title: String?,
        coverUrl: String?
    ) async throws -> Highlight {
        let response: AddStoriesToHighlightResponse = try await perform(
            GraphQLOperations.addStoriesToHighlight,
            variables: [
                "highlightId": highlightId.map(JSONValue.int) ?? .null,
                "storyIds": .array(storyIds.map(JSONValue.int)),
                "title": title.map(JSONValue.string) ?? .null,
                "coverUrl": coverUrl.map(JSONValue.string) ?? .null
            ]
        )
        return response.addStoriesToHighlight
    }

    @discardableResult
    func markStoriesSeen(
        events: [(storyId: Int, viewedAt: Date, viewDurationMs: Int)]
    ) async throws -> Int {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let payload: [JSONValue] = events.map { event in
            .object([
                "storyId": .int(event.storyId),
                "viewedAt": .string(formatter.string(from: event.viewedAt)),
                "viewDurationMs": .int(event.viewDurationMs)
            ])
        }
        let response: MarkStoriesSeenResponse = try await perform(
            GraphQLOperations.markStoriesSeen,
            variables: ["events": .array(payload)]
        )
        return response.markStoriesSeen
    }

    func storyViewers(storyId: Int, limit: Int = 50, pageToken: String? = nil) async throws -> StoryViewPage {
        let response: StoryViewersResponse = try await perform(
            GraphQLOperations.storyViewers,
            variables: [
                "storyId": .int(storyId),
                "limit": .int(limit),
                "pageToken": pageToken.map(JSONValue.string) ?? .null
            ]
        )
        return response.storyViewers
    }

    func reactToStory(storyId: Int, reactionType: String) async throws -> StoryReactionResult {
        let response: ReactToStoryResponse = try await perform(
            GraphQLOperations.reactToStory,
            variables: [
                "storyId": .int(storyId),
                "reactionType": .string(reactionType)
            ]
        )
        return response.reactToStory
    }

    func removeStoryReaction(storyId: Int) async throws -> Bool {
        let response: RemoveStoryReactionResponse = try await perform(
            GraphQLOperations.removeStoryReaction,
            variables: ["storyId": .int(storyId)]
        )
        return response.removeStoryReaction
    }

    func sendStoryReply(storyId: Int, text: String) async throws -> StoryReplyResult {
        let response: SendStoryReplyResponse = try await perform(
            GraphQLOperations.sendStoryReply,
            variables: [
                "storyId": .int(storyId),
                "replyType": .string("TEXT"),
                "text": .string(text),
                "stickerId": .null
            ]
        )
        return response.sendStoryReply
    }

    func deleteStory(id: Int) async throws -> Bool {
        let response: DeleteStoryResponse = try await perform(
            GraphQLOperations.deleteStory,
            variables: ["id": .int(id)]
        )
        return response.deleteStory
    }

    // MARK: - Clips

    func clips(limit: Int = AppConfiguration.pageSize, offset: Int = 0) async throws -> [Clip] {
        let response: ClipsResponse = try await perform(
            GraphQLOperations.clips,
            variables: ["limit": .int(limit), "offset": .int(offset)]
        )
        return response.clips
    }

    func clip(id: Int) async throws -> Clip {
        let response: ClipResponse = try await perform(
            GraphQLOperations.clip,
            variables: ["id": .int(id)]
        )
        return response.clip
    }

    func userClips(userId: Int, limit: Int = 30, offset: Int = 0) async throws -> [Clip] {
        let response: UserClipsResponse = try await perform(
            GraphQLOperations.userClips,
            variables: [
                "userId": .int(userId),
                "limit": .int(limit),
                "offset": .int(offset)
            ]
        )
        return response.userClips
    }

    func clipComments(clipId: Int, limit: Int = 50, offset: Int = 0) async throws -> [ClipComment] {
        let response: ClipCommentsResponse = try await perform(
            GraphQLOperations.clipComments,
            variables: [
                "clipId": .int(clipId),
                "limit": .int(limit),
                "offset": .int(offset)
            ]
        )
        return response.clipComments
    }

    func likeClip(clipId: Int) async throws -> ClipLikeState {
        let response: LikeClipResponse = try await perform(
            GraphQLOperations.likeClip,
            variables: ["clipId": .int(clipId)]
        )
        return response.likeClip
    }

    func unlikeClip(clipId: Int) async throws -> ClipLikeState {
        let response: UnlikeClipResponse = try await perform(
            GraphQLOperations.unlikeClip,
            variables: ["clipId": .int(clipId)]
        )
        return response.unlikeClip
    }

    func createClipComment(clipId: Int, content: String, parentCommentId: Int? = nil) async throws -> ClipComment {
        let response: CreateClipCommentResponse = try await perform(
            GraphQLOperations.createClipComment,
            variables: [
                "clipId": .int(clipId),
                "content": .string(content),
                "parentCommentId": parentCommentId.map(JSONValue.int) ?? .null
            ]
        )
        return response.createClipComment
    }

    func deleteClipComment(commentId: Int) async throws -> Bool {
        let response: DeleteClipCommentResponse = try await perform(
            GraphQLOperations.deleteClipComment,
            variables: ["commentId": .int(commentId)]
        )
        return response.deleteClipComment
    }

    func deleteClip(id: Int) async throws -> Bool {
        let response: DeleteClipResponse = try await perform(
            GraphQLOperations.deleteClip,
            variables: ["id": .int(id)]
        )
        return response.deleteClip
    }

    // MARK: - Explore

    func explore(limit: Int = 30, offset: Int = 0, contentType: String? = nil) async throws -> [ExploreItem] {
        let response: ExploreResponse = try await perform(
            GraphQLOperations.explore,
            variables: [
                "limit": .int(limit),
                "offset": .int(offset),
                "contentType": contentType.map(JSONValue.string) ?? .null
            ]
        )
        return response.exploreFeed
    }

    func recordExploreInteraction(contentId: Int, contentType: String, interactionType: String) async throws {
        let _: RecordInteractionResponse = try await perform(
            GraphQLOperations.recordExploreInteraction,
            variables: [
                "contentId": .int(contentId),
                "contentType": .string(contentType),
                "interactionType": .string(interactionType)
            ]
        )
    }

    // MARK: - Messages

    func chats(userId: Int) async throws -> [Chat] {
        let response: ChatsResponse = try await perform(
            GraphQLOperations.chats,
            variables: ["userId": .int(userId)]
        )
        return response.getUserChats
    }

    func getChat(user1Id: Int, user2Id: Int) async throws -> Chat {
        let response: ChatResponse = try await perform(
            GraphQLOperations.getChat,
            variables: ["user1Id": .int(user1Id), "user2Id": .int(user2Id)]
        )
        return response.getChat
    }

    func chatMessages(chatId: Int, limit: Int = 100, offset: Int = 0) async throws -> [Message] {
        let response: ChatMessagesResponse = try await perform(
            GraphQLOperations.chatMessages,
            variables: [
                "chatId": .int(chatId),
                "limit": .int(limit),
                "offset": .int(offset)
            ]
        )
        return response.getChatMessages
    }

    func sendMessage(chatId: Int, content: String) async throws -> Message {
        let response: SendMessageResponse = try await perform(
            GraphQLOperations.sendMessage,
            variables: ["chatId": .int(chatId), "content": .string(content)]
        )
        return response.sendMessage
    }

    func createChat(user1Id: Int, user2Id: Int) async throws -> CreatedChat {
        let response: CreateChatResponse = try await perform(
            GraphQLOperations.createChat,
            variables: [
                "user1Id": .int(min(user1Id, user2Id)),
                "user2Id": .int(max(user1Id, user2Id))
            ]
        )
        return response.createChat
    }

    func getOrCreateChat(currentUserId: Int, otherUser: User) async throws -> Chat {
        guard currentUserId != otherUser.id else {
            throw GraphQLError(message: "Нельзя открыть чат с самим собой.")
        }
        let existing = try await chats(userId: currentUserId)
        if let match = existing.first(where: {
            ($0.user1Id == currentUserId && $0.user2Id == otherUser.id)
                || ($0.user1Id == otherUser.id && $0.user2Id == currentUserId)
        }) {
            return match
        }
        let created = try await createChat(user1Id: currentUserId, user2Id: otherUser.id)
        return Chat(
            id: created.id,
            user1Id: created.user1Id,
            user2Id: created.user2Id,
            createdAt: created.createdAt,
            updatedAt: created.updatedAt,
            unreadCount: 0,
            participant: otherUser,
            lastMessage: nil
        )
    }

    func updateMessageStatus(messageId: Int, status: String) async throws -> Message {
        let response: UpdateMessageStatusResponse = try await perform(
            GraphQLOperations.updateMessageStatus,
            variables: ["messageId": .int(messageId), "status": .string(status)]
        )
        return response.updateMessageStatus
    }

    func markMessageDelivered(_ messageId: Int) async throws {
        _ = try await updateMessageStatus(messageId: messageId, status: "DELIVERED")
    }

    func markMessageRead(_ messageId: Int) async throws {
        _ = try await updateMessageStatus(messageId: messageId, status: "READ")
    }

    // MARK: - Notifications

    func subscriptionNotifications(
        unreadOnly: Bool = false,
        limit: Int = 50,
        offset: Int = 0
    ) async throws -> SubscriptionNotificationsPage {
        let response: SubscriptionNotificationsResponse = try await perform(
            GraphQLOperations.subscriptionNotifications,
            variables: [
                "unreadOnly": .bool(unreadOnly),
                "limit": .int(limit),
                "offset": .int(offset)
            ]
        )
        return response.getSubscriptionNotifications
    }

    func likeNotifications(
        unreadOnly: Bool = false,
        limit: Int = 50,
        offset: Int = 0
    ) async throws -> LikeNotificationsPage {
        let response: LikeNotificationsResponse = try await perform(
            GraphQLOperations.likeNotifications,
            variables: [
                "unreadOnly": .bool(unreadOnly),
                "limit": .int(limit),
                "offset": .int(offset)
            ]
        )
        return response.getLikeNotifications
    }

    func markNotificationAsRead(notificationId: Int) async throws -> MarkNotificationReadResult {
        let response: MarkNotificationResponse = try await perform(
            GraphQLOperations.markNotificationAsRead,
            variables: ["notificationId": .int(notificationId)]
        )
        return response.markNotificationAsRead
    }

    func markLikeNotificationAsRead(notificationId: Int) async throws -> MarkNotificationReadResult {
        let response: MarkLikeNotificationResponse = try await perform(
            GraphQLOperations.markLikeNotificationAsRead,
            variables: ["notificationId": .int(notificationId)]
        )
        return response.markLikeNotificationAsRead
    }

    func markAllLikeNotificationsAsRead() async throws -> MarkNotificationReadResult {
        let response: MarkAllLikeNotificationsResponse = try await perform(
            GraphQLOperations.markAllLikeNotificationsAsRead
        )
        return response.markAllLikeNotificationsAsRead
    }

    // MARK: - Upload helpers

    private func createMediaUpload(
        kind: MediaUploadKind,
        filename: String,
        contentType: String,
        sizeBytes: Int
    ) async throws -> MediaUpload {
        let response: CreateMediaUploadResponse = try await perform(
            GraphQLOperations.createMediaUpload,
            variables: [
                "input": .object([
                    "kind": .string(kind.rawValue),
                    "filename": .string(filename),
                    "contentType": .string(contentType),
                    "sizeBytes": .int(sizeBytes)
                ])
            ]
        )
        return response.createMediaUpload
    }

    private func createClip(title: String?, objectKey: String) async throws -> Clip {
        let response: CreateClipResponse = try await perform(
            GraphQLOperations.createClip,
            variables: [
                "title": title.map(JSONValue.string) ?? .null,
                "objectKey": .string(objectKey)
            ]
        )
        return response.createClip
    }

    private func createStory(
        caption: String?,
        objectKey: String,
        visibility: String,
        allowReplies: Bool
    ) async throws -> Story {
        var input: [String: JSONValue] = [
            "objectKey": .string(objectKey),
            "visibility": .string(visibility),
            "allowReplies": .bool(allowReplies),
            "allowReshare": .bool(false)
        ]
        if let caption, !caption.isEmpty {
            input["caption"] = .string(caption)
        }
        let response: CreateStoryResponse = try await perform(
            GraphQLOperations.createStory,
            variables: ["input": .object(input)]
        )
        return response.createStory
    }

    private func validateMedia(size: Int, mimeType: String, kind: MediaUploadKind) throws {
        let mime = mimeType.lowercased()
        guard size > 0 else { throw GraphQLError(message: "Выбранный файл пуст.") }

        // The app normalizes selected photos to JPEG before upload, and AVPlayer
        // cannot reliably play WebM on iOS. Keep the accepted set aligned with
        // formats the backend and AVFoundation both support.
        let images = ["image/jpeg", "image/png", "image/webp"]
        let videos = ["video/mp4", "video/quicktime"]
        let isImage = images.contains(mime)
        let isVideo = videos.contains(mime)

        switch kind {
        case .post:
            guard isImage else { throw GraphQLError(message: "Для поста поддерживаются только фото.") }
        case .clip:
            guard isVideo else { throw GraphQLError(message: "Для клипа поддерживаются только видео.") }
        case .story:
            guard isImage || isVideo else { throw GraphQLError(message: "Для истории поддерживаются фото и видео.") }
        }

        let limit = isVideo ? AppConfiguration.maxVideoUploadBytes : AppConfiguration.maxImageUploadBytes
        if size > limit {
            let megabytes = limit / 1_024 / 1_024
            throw GraphQLError(message: "Файл больше \(megabytes) МБ. Выберите файл меньшего размера.")
        }
    }

    private func makeUploadRequest(upload: MediaUpload, mimeType: String) throws -> URLRequest {
        let url = try UploadEndpointValidator.validate(upload.uploadUrl)

        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        var contentTypeSet = false

        for header in upload.requiredHeaders {
            guard !header.name.isEmpty,
                  !header.name.contains("\r"),
                  !header.name.contains("\n") else {
                throw GraphQLError(message: "Сервер вернул недопустимый заголовок загрузки.")
            }
            if header.name.caseInsensitiveCompare("Content-Length") == .orderedSame {
                continue
            }
            if header.name.caseInsensitiveCompare("Content-Type") == .orderedSame {
                contentTypeSet = true
            }
            request.setValue(header.value, forHTTPHeaderField: header.name)
        }

        if !contentTypeSet {
            request.setValue(mimeType.lowercased(), forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func makeUploadSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 300
        return URLSession(
            configuration: configuration,
            delegate: NoRedirectDelegate(),
            delegateQueue: nil
        )
    }

    private func put(data: Data, request: URLRequest) async throws {
        let session = makeUploadSession()
        defer { session.finishTasksAndInvalidate() }
        do {
            let (_, response) = try await session.upload(for: request, from: data)
            try validateUploadResponse(response)
        } catch let error as GraphQLError {
            throw error
        } catch {
            throw GraphQLError(message: "Не удалось загрузить файл. Проверьте подключение и повторите попытку.")
        }
    }

    private func put(fileURL: URL, request: URLRequest) async throws {
        let session = makeUploadSession()
        defer { session.finishTasksAndInvalidate() }
        do {
            let (_, response) = try await session.upload(for: request, fromFile: fileURL)
            try validateUploadResponse(response)
        } catch let error as GraphQLError {
            throw error
        } catch {
            throw GraphQLError(message: "Не удалось загрузить файл. Проверьте подключение и повторите попытку.")
        }
    }

    private func validateUploadResponse(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw GraphQLError(message: "Некорректный ответ сервера при загрузке.")
        }
        guard http.url?.host == AppConfiguration.uploadHost else {
            throw GraphQLError(message: "Загрузка была перенаправлена на недопустимый адрес.")
        }
        guard (200...299).contains(http.statusCode) else {
            throw GraphQLError(message: "Не удалось загрузить файл (код \(http.statusCode)).")
        }
    }

    private func fileExtension(for mimeType: String) -> String {
        switch mimeType.lowercased() {
        case "image/png": return "png"
        case "image/webp": return "webp"
        case "image/heic": return "heic"
        case "image/heif": return "heif"
        case "video/webm": return "webm"
        case "video/quicktime": return "mov"
        case "video/mp4": return "mp4"
        default: return "jpg"
        }
    }
}

extension GraphQLClient: PushTokenAPI {}
