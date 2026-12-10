// Kumpulan konstanta URL endpoint backend dan konfigurasi layanan eksternal.
class ApiConstants {
  // Base URL backend melalui ngrok.
  static const String serverRoot =
      'https://unpitted-alana-overwarmed.ngrok-free.dev/BackEnd_ziesocial';

  // Base URL API.
  static String get baseUrl => '$serverRoot/api';

  // Authentication
  static String get login => '$baseUrl/auth/login.php';
  static String get googleLogin => '$baseUrl/auth/google_login.php';
  static String get register => '$baseUrl/auth/register.php';
  static String get logout => '$baseUrl/auth/logout.php';

  // Google Sign-In Web OAuth Client ID (client_type 3 dari google-services.json, bukan secret)
  static const String googleServerClientId =
      '291873220440-4ramvj4q7t4o81e0g3npd80oubb7mfb1.apps.googleusercontent.com';

  // Posts
  static String get createPost => '$baseUrl/posts/create.php';
  static String get posts => '$baseUrl/posts/read.php';
  static String get like => '$baseUrl/posts/like.php';
  static String get unlike => '$baseUrl/posts/unlike.php';
  static String get updatePost => '$baseUrl/posts/update.php';
  static String get deletePost => '$baseUrl/posts/delete.php';
  static String get savePost => '$baseUrl/posts/save.php';
  static String get unsavePost => '$baseUrl/posts/unsave.php';
  static String get savedPosts => '$baseUrl/posts/saved.php';
  static String get postDetail => '$baseUrl/posts/detail.php';

  // Comments
  static String get createComment => '$baseUrl/comments/create.php';
  static String get readComments => '$baseUrl/comments/read.php';
  static String get deleteComment => '$baseUrl/comments/delete.php';

  // Users
  static String get userProfile => '$baseUrl/users/profile.php';
  static String get updateProfile => '$baseUrl/users/update_profile.php';
  static String get userLiked => '$baseUrl/users/liked.php';
  static String get followUser => '$baseUrl/users/follow.php';
  static String get unfollowUser => '$baseUrl/users/unfollow.php';
  static String get followList => '$baseUrl/users/follow_list.php';
  static String get searchUsers => '$baseUrl/users/search.php';

  // Reposts & Explore
  static String get repostToggle => '$baseUrl/reposts/toggle.php';
  static String get exploreFeed => '$baseUrl/explore/feed.php';

  // Chat / Direct Message Endpoints
  static String get chatConversations => '$baseUrl/chat/conversations.php';
  static String get chatGetOrCreate => '$baseUrl/chat/get_or_create.php';
  static String get chatMessages => '$baseUrl/chat/messages.php';
  static String get chatSend => '$baseUrl/chat/send.php';
  static String get chatSendMedia => '$baseUrl/chat/send_media.php';
  static String get chatEdit => '$baseUrl/chat/edit.php';
  static String get chatDelete => '$baseUrl/chat/delete.php';
  static String get chatAuthChannel => '$baseUrl/chat/auth_channel.php';
  static String get chatTyping => '$baseUrl/chat/typing.php';
  static String get chatMarkRead => '$baseUrl/chat/mark_read.php';

  // Notifications
  static String get notificationsList => '$baseUrl/notifications/list.php';
  static String get notificationsMarkRead =>
      '$baseUrl/notifications/mark_read.php';

  // FCM Device Tokens Endpoints
  static String get deviceRegisterToken => '$baseUrl/device/register_token.php';
  static String get deviceRemoveToken => '$baseUrl/device/remove_token.php';

  // Stories
  static String get storyCreate => '$baseUrl/stories/create.php';
  static String get storyFeed => '$baseUrl/stories/feed.php';
  static String get storyView => '$baseUrl/stories/view.php';
  static String get storyDelete => '$baseUrl/stories/delete.php';

  // Reels
  static String get reelsFeed => '$baseUrl/reels/feed.php';
  static String get reelDetail => '$baseUrl/reels/detail.php';
  static String get reelCreate => '$baseUrl/reels/create.php';
  static String get reelUploadSignature =>
      '$baseUrl/reels/upload_signature.php';
  static String get reelStream => '$baseUrl/reels/stream.php';
  static String get reelLike => '$baseUrl/reels/like.php';
  static String get reelUnlike => '$baseUrl/reels/unlike.php';
  static String get reelComments => '$baseUrl/reels/comments.php';
  static String get reelCommentCreate => '$baseUrl/reels/comment_create.php';
  static String get reelCommentDelete => '$baseUrl/reels/comment_delete.php';
  static String get reelView => '$baseUrl/reels/view.php';
  static String get reelDelete => '$baseUrl/reels/delete.php';

  // Voice & Video Call
  static String get callStart => '$baseUrl/call/start.php';
  static String get callRespond => '$baseUrl/call/respond.php';
  static String get callEnd => '$baseUrl/call/end.php';
  static String get callToken => '$baseUrl/call/token.php';

  // Pusher Client Configuration
  static const String pusherAppKey = '7773b9e0277a3e998164';
  static const String pusherCluster = 'ap1';
}
