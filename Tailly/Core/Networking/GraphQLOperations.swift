enum GraphQLOperations {
    // MARK: - Authentication and profile

    static let login = """
    mutation Login($input: LoginInput!) {
      login(input: $input) {
        accessToken
        refreshToken
      }
    }
    """

    static let register = """
    mutation Register($input: RegisterInput!) {
      register(input: $input) {
        id
        username
        email
      }
    }
    """

    static let refreshTokens = """
    mutation RefreshTokens($refreshToken: String!) {
      refreshTokens(refreshToken: $refreshToken) {
        accessToken
        refreshToken
      }
    }
    """

    static let me = """
    query Me {
      me {
        id
        email
        emailConfirmedAt
        username
        avatar
        followersCount
        followingCount
      }
    }
    """

    static let updateProfile = """
    mutation UpdateProfile($username: String!, $email: String!, $avatar: String!) {
      updateProfile(username: $username, email: $email, avatar: $avatar) {
        id
        email
        emailConfirmedAt
        username
        avatar
        followersCount
        followingCount
      }
    }
    """

    static let uploadAvatar = """
    mutation UploadAvatar($avatar: Upload!) {
      uploadAvatar(avatar: $avatar) {
        id
        email
        emailConfirmedAt
        username
        avatar
        followersCount
        followingCount
      }
    }
    """

    static let changePassword = """
    mutation ChangePassword($oldPassword: String!, $newPassword: String!) {
      changePassword(oldPassword: $oldPassword, newPassword: $newPassword)
    }
    """

    static let user = """
    query User($id: Int!) {
      user(id: $id) {
        id
        username
        avatar
        createdAt
        followersCount
        followingCount
      }
    }
    """

    static let users = """
    query Users {
      users {
        id
        username
        avatar
      }
    }
    """

    static let isFollowing = """
    query IsFollowing($followingId: Int!) {
      isFollowing(followingId: $followingId)
    }
    """

    static let followUser = """
    mutation FollowUser($followingId: Int!) {
      followUser(followingId: $followingId) {
        success
        message
      }
    }
    """

    static let unfollowUser = """
    mutation UnfollowUser($followingId: Int!) {
      unfollowUser(followingId: $followingId) {
        success
        message
      }
    }
    """

    static let followers = """
    query GetFollowers($userId: Int!, $limit: Int, $offset: Int) {
      getFollowers(userId: $userId, limit: $limit, offset: $offset) {
        followers {
          userId
          username
          avatar
          createdAt
        }
        totalCount
      }
    }
    """

    static let following = """
    query GetFollowing($userId: Int!, $limit: Int, $offset: Int) {
      getFollowing(userId: $userId, limit: $limit, offset: $offset) {
        following {
          userId
          username
          avatar
          createdAt
        }
        totalCount
      }
    }
    """

    // MARK: - Posts and comments

    static let posts = """
    query PostsPaginated($limit: Int!, $offset: Int!) {
      postsPaginated(limit: $limit, offset: $offset) {
        id
        title
        content
        commentsCount
        likesCount
        isLiked
        createdAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let post = """
    query Post($id: Int!) {
      post(id: $id) {
        id
        title
        content
        commentsCount
        likesCount
        isLiked
        createdAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let userPosts = """
    query GetUserPosts($userId: Int!) {
      getUserPosts(userId: $userId) {
        id
        title
        content
        commentsCount
        likesCount
        isLiked
        createdAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let postComments = """
    query PostComments($postId: Int!) {
      comments(postID: $postId) {
        id
        content
        parentCommentId
        createdAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let createComment = """
    mutation CreateComment($postId: Int!, $content: String!, $parentCommentId: Int) {
      createComment(postId: $postId, content: $content, parentCommentId: $parentCommentId) {
        id
        content
        parentCommentId
        createdAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let deleteComment = """
    mutation DeleteComment($id: Int!) {
      deleteComment(id: $id)
    }
    """

    static let likePost = """
    mutation LikePost($postId: Int!) {
      likePost(postId: $postId) {
        id
        likesCount
        isLiked
      }
    }
    """

    static let unlikePost = """
    mutation UnlikePost($postId: Int!) {
      unlikePost(postId: $postId) {
        id
        likesCount
        isLiked
      }
    }
    """

    static let deletePost = """
    mutation DeletePost($id: Int!) {
      deletePost(id: $id)
    }
    """

    static let createPost = """
    mutation CreatePost($title: String!, $content: Upload!) {
      createPost(title: $title, content: $content) {
        id
        title
        content
        commentsCount
        likesCount
        isLiked
        createdAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    // MARK: - Media uploads

    static let createMediaUpload = """
    mutation CreateMediaUpload($input: CreateMediaUploadInput!) {
      createMediaUpload(input: $input) {
        uploadId
        objectKey
        uploadUrl
        requiredHeaders {
          name
          value
        }
        expiresAt
        moderationStatus
        moderationReason
      }
    }
    """

    static let createPostFromUpload = """
    mutation CreatePostFromUpload($title: String!, $objectKey: String!) {
      createPostFromUpload(title: $title, objectKey: $objectKey) {
        id
        title
        content
        commentsCount
        likesCount
        isLiked
        createdAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    // MARK: - Stories and highlights

    static let storyFeed = """
    query StoryFeed($limit: Int, $pageToken: String, $unseenOnly: Boolean) {
      storyFeed(limit: $limit, pageToken: $pageToken, unseenOnly: $unseenOnly) {
        items {
          author {
            id
            username
            avatar
          }
          stories {
            id
            caption
            mediaType
            sourceUrl
            previewUrl
            visibility
            allowReplies
            allowReshare
            isArchived
            mentionUserIds
            externalLink
            viewsCount
            repliesCount
            reactionsCount
            createdAt
            updatedAt
            expiresAt
            moderationStatus
            moderationReason
            author {
              id
              username
              avatar
            }
            viewerState {
              isSeen
              firstViewedAt
              lastViewedAt
              isReacted
              reactionType
            }
          }
          unseenCount
          lastStoryCreatedAt
        }
        nextPageToken
      }
    }
    """

    static let userStories = """
    query UserStories($userId: Int!, $limit: Int, $pageToken: String, $scope: StoryListScope) {
      userStories(userId: $userId, limit: $limit, pageToken: $pageToken, scope: $scope) {
        stories {
          id
          caption
          mediaType
          sourceUrl
          previewUrl
          visibility
          allowReplies
          allowReshare
          isArchived
          mentionUserIds
          externalLink
          viewsCount
          repliesCount
          reactionsCount
          createdAt
          updatedAt
          expiresAt
          moderationStatus
          moderationReason
          author {
            id
            username
            avatar
          }
          viewerState {
            isSeen
            firstViewedAt
            lastViewedAt
            isReacted
            reactionType
          }
        }
        nextPageToken
      }
    }
    """

    static let archivedStories = """
    query ArchivedStories($limit: Int, $pageToken: String) {
      archivedStories(limit: $limit, pageToken: $pageToken) {
        stories {
          id
          caption
          mediaType
          sourceUrl
          previewUrl
          visibility
          allowReplies
          allowReshare
          isArchived
          mentionUserIds
          externalLink
          viewsCount
          repliesCount
          reactionsCount
          createdAt
          updatedAt
          expiresAt
          moderationStatus
          moderationReason
          author {
            id
            username
            avatar
          }
          viewerState {
            isSeen
            firstViewedAt
            lastViewedAt
            isReacted
            reactionType
          }
        }
        nextPageToken
      }
    }
    """

    static let createStory = """
    mutation CreateStory($input: CreateStoryInput!) {
      createStory(input: $input) {
        id
        caption
        mediaType
        sourceUrl
        previewUrl
        visibility
        allowReplies
        allowReshare
        isArchived
        mentionUserIds
        externalLink
        viewsCount
        repliesCount
        reactionsCount
        createdAt
        updatedAt
        expiresAt
        moderationStatus
        moderationReason
        author {
          id
          username
          avatar
        }
        viewerState {
          isSeen
          firstViewedAt
          lastViewedAt
          isReacted
          reactionType
        }
      }
    }
    """

    static let deleteStory = """
    mutation DeleteStory($id: Int!) {
      deleteStory(id: $id)
    }
    """

    static let markStoriesSeen = """
    mutation MarkStoriesSeen($events: [StorySeenInput!]!) {
      markStoriesSeen(events: $events)
    }
    """

    static let storyViewers = """
    query StoryViewers($storyId: Int!, $limit: Int, $pageToken: String) {
      storyViewers(storyId: $storyId, limit: $limit, pageToken: $pageToken) {
        viewers {
          viewer {
            id
            username
            avatar
          }
          viewedAt
          viewDurationMs
        }
        nextPageToken
        totalCount
      }
    }
    """

    static let reactToStory = """
    mutation ReactToStory($storyId: Int!, $reactionType: StoryReactionType!) {
      reactToStory(storyId: $storyId, reactionType: $reactionType) {
        id
        storyId
        userId
        reactionType
        createdAt
      }
    }
    """

    static let removeStoryReaction = """
    mutation RemoveStoryReaction($storyId: Int!) {
      removeStoryReaction(storyId: $storyId)
    }
    """

    static let sendStoryReply = """
    mutation SendStoryReply($storyId: Int!, $replyType: StoryReplyType!, $text: String, $stickerId: Int) {
      sendStoryReply(storyId: $storyId, replyType: $replyType, text: $text, stickerId: $stickerId) {
        id
        storyId
        replyType
        text
        stickerId
        createdAt
        sender {
          id
          username
          avatar
        }
      }
    }
    """

    static let highlights = """
    query Highlights($profileUserId: Int!, $limit: Int, $pageToken: String) {
      highlights(profileUserId: $profileUserId, limit: $limit, pageToken: $pageToken) {
        highlights {
          id
          title
          coverUrl
          storiesCount
          createdAt
          updatedAt
          owner {
            id
            username
            avatar
          }
        }
        nextPageToken
      }
    }
    """

    static let highlightStories = """
    query HighlightStories($highlightId: Int!, $limit: Int, $pageToken: String) {
      highlightStories(highlightId: $highlightId, limit: $limit, pageToken: $pageToken) {
        stories {
          id
          caption
          mediaType
          sourceUrl
          previewUrl
          visibility
          allowReplies
          allowReshare
          isArchived
          mentionUserIds
          externalLink
          viewsCount
          repliesCount
          reactionsCount
          createdAt
          updatedAt
          expiresAt
          moderationStatus
          moderationReason
          author {
            id
            username
            avatar
          }
          viewerState {
            isSeen
            firstViewedAt
            lastViewedAt
            isReacted
            reactionType
          }
        }
        nextPageToken
      }
    }
    """

    static let addStoriesToHighlight = """
    mutation AddStoriesToHighlight(
      $highlightId: Int
      $storyIds: [Int!]!
      $title: String
      $coverUrl: String
    ) {
      addStoriesToHighlight(
        highlightId: $highlightId
        storyIds: $storyIds
        title: $title
        coverUrl: $coverUrl
      ) {
        id
        title
        coverUrl
        storiesCount
        createdAt
        updatedAt
        owner {
          id
          username
          avatar
        }
      }
    }
    """

    // MARK: - Clips

    static let clips = """
    query Clips($limit: Int, $offset: Int) {
      clips(limit: $limit, offset: $offset) {
        id
        title
        videoUrl
        thumbnailUrl
        commentsCount
        likesCount
        isLiked
        createdAt
        moderationStatus
        moderationReason
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let clip = """
    query Clip($id: Int!) {
      clip(id: $id) {
        id
        title
        videoUrl
        thumbnailUrl
        commentsCount
        likesCount
        isLiked
        createdAt
        moderationStatus
        moderationReason
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let userClips = """
    query UserClips($userId: Int!, $limit: Int, $offset: Int) {
      userClips(userId: $userId, limit: $limit, offset: $offset) {
        id
        title
        videoUrl
        thumbnailUrl
        commentsCount
        likesCount
        isLiked
        createdAt
        moderationStatus
        moderationReason
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let clipComments = """
    query ClipComments($clipId: Int!, $limit: Int, $offset: Int) {
      clipComments(clipId: $clipId, limit: $limit, offset: $offset) {
        id
        clipId
        content
        parentCommentId
        createdAt
        updatedAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let likeClip = """
    mutation LikeClip($clipId: Int!) {
      likeClip(clipId: $clipId) {
        id
        likesCount
        isLiked
      }
    }
    """

    static let unlikeClip = """
    mutation UnlikeClip($clipId: Int!) {
      unlikeClip(clipId: $clipId) {
        id
        likesCount
        isLiked
      }
    }
    """

    static let createClipComment = """
    mutation CreateClipComment($clipId: Int!, $content: String!, $parentCommentId: Int) {
      createClipComment(clipId: $clipId, content: $content, parentCommentId: $parentCommentId) {
        id
        clipId
        content
        parentCommentId
        createdAt
        updatedAt
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let deleteClipComment = """
    mutation DeleteClipComment($commentId: Int!) {
      deleteClipComment(commentId: $commentId)
    }
    """

    static let createClip = """
    mutation CreateClip($title: String, $video: Upload, $objectKey: String) {
      createClip(title: $title, video: $video, objectKey: $objectKey) {
        id
        title
        videoUrl
        thumbnailUrl
        commentsCount
        likesCount
        isLiked
        createdAt
        moderationStatus
        moderationReason
        author {
          id
          username
          avatar
        }
      }
    }
    """

    static let deleteClip = """
    mutation DeleteClip($id: Int!) {
      deleteClip(id: $id)
    }
    """

    // MARK: - Explore

    static let explore = """
    query Explore($limit: Int!, $offset: Int!, $contentType: String) {
      exploreFeed(limit: $limit, offset: $offset, contentType: $contentType) {
        contentType
        contentId
        relevanceScore
        title
        mediaUrl
        thumbnailUrl
        author {
          id
          username
          avatar
        }
        likesCount
        commentsCount
        isLiked
        createdAt
      }
    }
    """

    static let recordExploreInteraction = """
    mutation RecordExploreInteraction($contentId: Int!, $contentType: String!, $interactionType: String!) {
      recordExploreInteraction(contentId: $contentId, contentType: $contentType, interactionType: $interactionType)
    }
    """

    // MARK: - Messages

    static let chats = """
    query GetUserChats($userId: Int!) {
      getUserChats(userId: $userId) {
        id
        user1Id
        user2Id
        unreadCount
        participant {
          id
          username
          avatar
        }
        createdAt
        updatedAt
        lastMessage {
          id
          chatId
          senderId
          receiverId
          content
          status
          createdAt
        }
      }
    }
    """

    static let getChat = """
    query GetChat($user1Id: Int!, $user2Id: Int!) {
      getChat(user1Id: $user1Id, user2Id: $user2Id) {
        id
        user1Id
        user2Id
        unreadCount
        participant {
          id
          username
          avatar
        }
        createdAt
        updatedAt
        lastMessage {
          id
          chatId
          senderId
          receiverId
          content
          status
          createdAt
        }
      }
    }
    """

    static let chatMessages = """
    query GetChatMessages($chatId: Int!, $limit: Int!, $offset: Int!) {
      getChatMessages(chatId: $chatId, limit: $limit, offset: $offset) {
        id
        chatId
        senderId
        receiverId
        content
        status
        createdAt
      }
    }
    """

    static let sendMessage = """
    mutation SendMessage($chatId: Int!, $content: String!) {
      sendMessage(chatId: $chatId, content: $content) {
        id
        chatId
        senderId
        receiverId
        content
        status
        createdAt
      }
    }
    """

    static let createChat = """
    mutation CreateChat($user1Id: Int!, $user2Id: Int!) {
      createChat(user1Id: $user1Id, user2Id: $user2Id) {
        id
        user1Id
        user2Id
        createdAt
        updatedAt
      }
    }
    """

    static let updateMessageStatus = """
    mutation UpdateMessageStatus($messageId: Int!, $status: MessageStatus!) {
      updateMessageStatus(messageId: $messageId, status: $status) {
        id
        chatId
        senderId
        receiverId
        content
        status
        createdAt
      }
    }
    """

    static let messageStream = """
    subscription MessageStream($userId: Int!) {
      messageStream(userId: $userId) {
        id
        chatId
        senderId
        receiverId
        content
        status
        createdAt
      }
    }
    """

    // MARK: - Notifications

    static let subscriptionNotifications = """
    query GetSubscriptionNotifications($unreadOnly: Boolean, $limit: Int, $offset: Int) {
      getSubscriptionNotifications(unreadOnly: $unreadOnly, limit: $limit, offset: $offset) {
        notifications {
          id
          followerId
          followerUsername
          followerAvatar
          isRead
          createdAt
          expiresAt
        }
        totalCount
        unreadCount
      }
    }
    """

    static let likeNotifications = """
    query GetLikeNotifications($unreadOnly: Boolean, $limit: Int, $offset: Int) {
      getLikeNotifications(unreadOnly: $unreadOnly, limit: $limit, offset: $offset) {
        notifications {
          id
          isRead
          createdAt
          liker {
            id
            username
            avatar
          }
          post {
            id
            title
          }
        }
        totalCount
        unreadCount
      }
    }
    """

    static let markNotificationAsRead = """
    mutation MarkNotificationAsRead($notificationId: Int!) {
      markNotificationAsRead(notificationId: $notificationId) {
        success
        message
      }
    }
    """

    static let markLikeNotificationAsRead = """
    mutation MarkLikeNotificationAsRead($notificationId: Int!) {
      markLikeNotificationAsRead(notificationId: $notificationId) {
        success
        message
      }
    }
    """

    static let markAllLikeNotificationsAsRead = """
    mutation MarkAllLikeNotificationsAsRead {
      markAllLikeNotificationsAsRead {
        success
        message
      }
    }
    """

    // MARK: - Push notifications

    static let registerPushToken = """
    mutation RegisterPushToken($token: String!, $environment: PushEnvironment!) {
      registerPushToken(token: $token, environment: $environment)
    }
    """

    static let unregisterPushToken = """
    mutation UnregisterPushToken($token: String!, $environment: PushEnvironment!) {
      unregisterPushToken(token: $token, environment: $environment)
    }
    """
}
