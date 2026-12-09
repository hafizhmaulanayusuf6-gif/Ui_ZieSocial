import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/reel_model.dart';

/// Model untuk data ringkas pengguna (dipakai di daftar followers/following).
class UserSummaryModel {
  final int id;
  final String username;
  final String name;
  final String avatarUrl;
  final String bio;
  final bool isFollowing;

  const UserSummaryModel({
    required this.id,
    required this.username,
    required this.name,
    required this.avatarUrl,
    required this.bio,
    this.isFollowing = false,
  });

  factory UserSummaryModel.fromJson(Map<String, dynamic> json) {
    return UserSummaryModel(
      id: int.tryParse('${json['id'] ?? 0}') ?? 0,
      username: (json['username'] ?? 'Pengguna').toString(),
      name: (json['name'] ?? '').toString(),
      avatarUrl: PostModel.resolveImageUrl((json['avatar'] ?? '').toString()),
      bio: (json['bio'] ?? '').toString(),
      isFollowing:
          json['is_following'] == true ||
          json['is_following'] == 1 ||
          json['is_following'] == '1',
    );
  }

  UserSummaryModel copyWith({bool? isFollowing}) {
    return UserSummaryModel(
      id: id,
      username: username,
      name: name,
      avatarUrl: avatarUrl,
      bio: bio,
      isFollowing: isFollowing ?? this.isFollowing,
    );
  }
}

/// Item konten repost (Post atau Reel) pada halaman profil.
class RepostItemModel {
  final int id;
  final String targetType;
  final String? repostedAt;
  final PostModel? post;
  final ReelModel? reel;

  const RepostItemModel({
    required this.id,
    required this.targetType,
    this.repostedAt,
    this.post,
    this.reel,
  });

  bool get isPost => targetType == 'post' && post != null;
  bool get isReel => targetType == 'reel' && reel != null;

  factory RepostItemModel.fromJson(Map<String, dynamic> json) {
    final type = (json['target_type'] ?? '').toString().trim().toLowerCase();
    final rawPost = json['post'];
    final rawReel = json['reel'];
    final parsedPost = rawPost is Map
        ? PostModel.fromJson(Map<String, dynamic>.from(rawPost))
        : null;
    final parsedReel = rawReel is Map
        ? ReelModel.fromJson(Map<String, dynamic>.from(rawReel))
        : null;

    return RepostItemModel(
      id: int.tryParse('${json['id'] ?? 0}') ?? 0,
      targetType: type,
      repostedAt: json['reposted_at']?.toString(),
      post: (parsedPost != null && parsedPost.id > 0) ? parsedPost : null,
      reel: (parsedReel != null && parsedReel.id > 0) ? parsedReel : null,
    );
  }

  RepostItemModel copyWith({PostModel? post, ReelModel? reel}) {
    return RepostItemModel(
      id: id,
      targetType: targetType,
      repostedAt: repostedAt,
      post: post ?? this.post,
      reel: reel ?? this.reel,
    );
  }
}

/// Model lengkap untuk halaman profil pengguna.
class UserProfileModel {
  final int id;
  final String username;
  final String name;
  final String avatarUrl;
  final String bio;
  final int postsCount;
  final int reelsCount;
  final int repostsCount;
  final int followersCount;
  final int followingCount;
  final bool isFollowing;
  final List<PostModel> posts;
  final List<ReelModel> reels;
  final List<RepostItemModel> reposts;

  const UserProfileModel({
    required this.id,
    required this.username,
    required this.name,
    required this.avatarUrl,
    required this.bio,
    required this.postsCount,
    this.reelsCount = 0,
    this.repostsCount = 0,
    required this.followersCount,
    required this.followingCount,
    required this.isFollowing,
    required this.posts,
    this.reels = const [],
    this.reposts = const [],
  });

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    final userJson = json['user'] is Map
        ? Map<String, dynamic>.from(json['user'] as Map)
        : <String, dynamic>{};

    final rawPosts = json['posts'] is List ? json['posts'] as List : [];
    final rawReels = json['reels'] is List ? json['reels'] as List : [];
    final rawReposts = json['reposts'] is List ? json['reposts'] as List : [];

    final parsedPosts = rawPosts
        .whereType<Map>()
        .map((item) => PostModel.fromJson(Map<String, dynamic>.from(item)))
        .toList();
    final parsedReels = rawReels
        .whereType<Map>()
        .map((item) => ReelModel.fromJson(Map<String, dynamic>.from(item)))
        .toList();
    final parsedReposts = rawReposts
        .whereType<Map>()
        .map(
          (item) => RepostItemModel.fromJson(Map<String, dynamic>.from(item)),
        )
        .where((item) => item.isPost || item.isReel)
        .toList();

    return UserProfileModel(
      id: int.tryParse('${userJson['id'] ?? 0}') ?? 0,
      username: (userJson['username'] ?? 'Pengguna').toString(),
      name: (userJson['name'] ?? '').toString(),
      avatarUrl: PostModel.resolveImageUrl(
        (userJson['avatar'] ?? '').toString(),
      ),
      bio: (userJson['bio'] ?? '').toString(),
      postsCount: int.tryParse('${userJson['posts_count'] ?? 0}') ?? 0,
      reelsCount:
          int.tryParse('${userJson['reels_count'] ?? parsedReels.length}') ??
          parsedReels.length,
      repostsCount:
          int.tryParse(
            '${userJson['reposts_count'] ?? parsedReposts.length}',
          ) ??
          parsedReposts.length,
      followersCount: int.tryParse('${userJson['followers_count'] ?? 0}') ?? 0,
      followingCount: int.tryParse('${userJson['following_count'] ?? 0}') ?? 0,
      isFollowing:
          userJson['is_following'] == true ||
          userJson['is_following'] == 1 ||
          userJson['is_following'] == '1',
      posts: parsedPosts,
      reels: parsedReels,
      reposts: parsedReposts,
    );
  }

  UserProfileModel copyWith({
    String? username,
    String? name,
    String? avatarUrl,
    String? bio,
    int? followersCount,
    int? followingCount,
    bool? isFollowing,
    List<PostModel>? posts,
    List<ReelModel>? reels,
    List<RepostItemModel>? reposts,
    int? postsCount,
    int? reelsCount,
    int? repostsCount,
  }) {
    return UserProfileModel(
      id: id,
      username: username ?? this.username,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      postsCount: postsCount ?? this.postsCount,
      reelsCount: reelsCount ?? this.reelsCount,
      repostsCount: repostsCount ?? this.repostsCount,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
      isFollowing: isFollowing ?? this.isFollowing,
      posts: posts ?? this.posts,
      reels: reels ?? this.reels,
      reposts: reposts ?? this.reposts,
    );
  }
}
