import Foundation

struct Tokens: Decodable, Hashable {
    let accessToken: String
    let refreshToken: String
}

struct User: Identifiable, Decodable, Hashable {
    let id: Int
    let username: String
    let avatar: String
}

struct UserProfile: Identifiable, Decodable, Hashable {
    let id: Int
    let username: String
    let avatar: String
    let createdAt: String
    let followersCount: Int
    let followingCount: Int
}

struct Me: Decodable, Hashable {
    let id: Int
    let email: String
    let emailConfirmedAt: String?
    let username: String
    let avatar: String
    let followersCount: Int
    let followingCount: Int
}

struct FollowUser: Identifiable, Decodable, Hashable {
    var id: Int { userId }
    let userId: Int
    let username: String
    let avatar: String
    let createdAt: String
}

struct FollowersPage: Decodable {
    let followers: [FollowUser]
    let totalCount: Int
}

struct FollowingPage: Decodable {
    let following: [FollowUser]
    let totalCount: Int
}

struct FollowResult: Decodable, Hashable {
    let success: Bool
    let message: String
}

struct UnfollowResult: Decodable, Hashable {
    let success: Bool
    let message: String
}

struct MarkNotificationReadResult: Decodable, Hashable {
    let success: Bool
    let message: String
}

struct Post: Identifiable, Decodable, Hashable {
    let id: Int
    let title: String
    let content: String
    let commentsCount: Int
    let likesCount: Int
    let isLiked: Bool
    let createdAt: String
    let author: User
}

extension Post {
    func withLike(_ state: PostLikeState) -> Post {
        Post(
            id: id,
            title: title,
            content: content,
            commentsCount: commentsCount,
            likesCount: state.likesCount,
            isLiked: state.isLiked,
            createdAt: createdAt,
            author: author
        )
    }

    func withCommentsCount(_ count: Int) -> Post {
        Post(
            id: id,
            title: title,
            content: content,
            commentsCount: max(0, count),
            likesCount: likesCount,
            isLiked: isLiked,
            createdAt: createdAt,
            author: author
        )
    }
}

struct PostLikeState: Decodable, Hashable {
    let id: Int
    let likesCount: Int
    let isLiked: Bool
}

struct Comment: Identifiable, Decodable, Hashable {
    let id: Int
    let content: String
    let author: User
    let parentCommentId: Int?
    let createdAt: String
}

struct Clip: Identifiable, Decodable, Hashable {
    let id: Int
    let title: String
    let videoUrl: String
    let thumbnailUrl: String?
    let commentsCount: Int
    let likesCount: Int
    let isLiked: Bool
    let createdAt: String
    let author: User
    let moderationStatus: String
    let moderationReason: String

    init(
        id: Int,
        title: String,
        videoUrl: String,
        thumbnailUrl: String?,
        commentsCount: Int,
        likesCount: Int,
        isLiked: Bool,
        createdAt: String,
        author: User,
        moderationStatus: String = "",
        moderationReason: String = ""
    ) {
        self.id = id
        self.title = title
        self.videoUrl = videoUrl
        self.thumbnailUrl = thumbnailUrl
        self.commentsCount = commentsCount
        self.likesCount = likesCount
        self.isLiked = isLiked
        self.createdAt = createdAt
        self.author = author
        self.moderationStatus = moderationStatus
        self.moderationReason = moderationReason
    }

    func withLike(_ response: ClipLikeState) -> Clip {
        Clip(
            id: id,
            title: title,
            videoUrl: videoUrl,
            thumbnailUrl: thumbnailUrl,
            commentsCount: commentsCount,
            likesCount: response.likesCount,
            isLiked: response.isLiked,
            createdAt: createdAt,
            author: author,
            moderationStatus: moderationStatus,
            moderationReason: moderationReason
        )
    }

    func withCommentsCount(_ count: Int) -> Clip {
        Clip(
            id: id,
            title: title,
            videoUrl: videoUrl,
            thumbnailUrl: thumbnailUrl,
            commentsCount: max(0, count),
            likesCount: likesCount,
            isLiked: isLiked,
            createdAt: createdAt,
            author: author,
            moderationStatus: moderationStatus,
            moderationReason: moderationReason
        )
    }
}

struct ClipLikeState: Decodable, Hashable {
    let id: Int
    let likesCount: Int
    let isLiked: Bool
}

struct ClipComment: Identifiable, Decodable, Hashable {
    let id: Int
    let clipId: Int
    let content: String
    let author: User
    let parentCommentId: Int?
    let createdAt: String
    let updatedAt: String
}

struct Message: Identifiable, Decodable, Hashable {
    let id: Int
    let chatId: Int
    let senderId: Int
    let receiverId: Int
    let content: String
    let status: String
    let createdAt: String
}

struct Chat: Identifiable, Decodable, Hashable {
    let id: Int
    let user1Id: Int
    let user2Id: Int
    let createdAt: String
    let updatedAt: String
    let unreadCount: Int
    let participant: User?
    let lastMessage: Message?

    var otherParticipantId: Int? {
        guard let participant else { return nil }
        return participant.id
    }

    var lastMessageAt: String? {
        lastMessage?.createdAt
    }
}

struct CreatedChat: Decodable, Hashable {
    let id: Int
    let user1Id: Int
    let user2Id: Int
    let createdAt: String
    let updatedAt: String
}

struct StoryFeed: Decodable {
    let items: [StoryFeedItem]
    let nextPageToken: String?
}

struct StoryFeedItem: Identifiable, Decodable {
    var id: Int { author.id }
    let author: User
    let stories: [Story]
    let unseenCount: Int
    let lastStoryCreatedAt: String
}

struct StoryViewerState: Decodable, Hashable {
    let isSeen: Bool
    let firstViewedAt: String?
    let lastViewedAt: String?
    let isReacted: Bool
    let reactionType: String?
}

struct Story: Identifiable, Decodable, Hashable {
    let id: Int
    let author: User
    let caption: String
    let mediaType: String
    let sourceUrl: String
    let previewUrl: String?
    let visibility: String
    let allowReplies: Bool
    let allowReshare: Bool
    let isArchived: Bool
    let mentionUserIds: [Int]
    let externalLink: String
    let viewsCount: Int
    let repliesCount: Int
    let reactionsCount: Int
    let viewerState: StoryViewerState
    let createdAt: String
    let updatedAt: String
    let expiresAt: String
    let moderationStatus: String
    let moderationReason: String
}

struct StoryPage: Decodable {
    let stories: [Story]
    let nextPageToken: String
}

struct StoryView: Decodable, Hashable {
    let viewer: User
    let viewedAt: String
    let viewDurationMs: Int
}

struct StoryViewPage: Decodable {
    let viewers: [StoryView]
    let nextPageToken: String
    let totalCount: Int
}

struct StoryReactionResult: Decodable, Hashable {
    let id: Int
    let storyId: Int
    let userId: Int
    let reactionType: String
    let createdAt: String
}

struct StoryReplyResult: Decodable, Hashable {
    let id: Int
    let storyId: Int
    let replyType: String
    let text: String?
    let stickerId: Int?
    let createdAt: String
    let sender: User
}

struct Highlight: Identifiable, Decodable, Hashable {
    let id: Int
    let owner: User
    let title: String
    let coverUrl: String
    let storiesCount: Int
    let createdAt: String
    let updatedAt: String
}

struct HighlightPage: Decodable {
    let highlights: [Highlight]
    let nextPageToken: String
}

struct ExploreItem: Identifiable, Decodable, Hashable {
    var id: String { "\(contentType)-\(contentId)" }
    let contentType: String
    let contentId: Int
    let relevanceScore: Double
    let title: String
    let mediaUrl: String
    let thumbnailUrl: String?
    let author: User?
    let likesCount: Int
    let commentsCount: Int
    let isLiked: Bool
    let createdAt: String
}

struct SubscriptionNotification: Identifiable, Decodable, Hashable {
    let id: Int
    let followerId: Int
    let followerUsername: String
    let followerAvatar: String
    let isRead: Bool
    let createdAt: String
    let expiresAt: String
}

struct SubscriptionNotificationsPage: Decodable {
    let notifications: [SubscriptionNotification]
    let totalCount: Int
    let unreadCount: Int
}

struct LikeNotificationPost: Decodable, Hashable {
    let id: Int
    let title: String
}

struct LikeNotification: Identifiable, Decodable, Hashable {
    let id: Int
    let isRead: Bool
    let createdAt: String
    let liker: User
    let post: LikeNotificationPost
}

struct LikeNotificationsPage: Decodable {
    let notifications: [LikeNotification]
    let totalCount: Int
    let unreadCount: Int
}

struct MediaUploadHeader: Decodable, Hashable {
    let name: String
    let value: String
}

struct MediaUpload: Decodable, Hashable {
    let uploadId: String
    let objectKey: String
    let uploadUrl: String
    let requiredHeaders: [MediaUploadHeader]
    let expiresAt: String
    let moderationStatus: String
    let moderationReason: String
}

enum MediaUploadKind: String {
    case post = "POST"
    case story = "STORY"
    case clip = "CLIP"
}
