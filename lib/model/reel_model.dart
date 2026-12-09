import 'package:ziesocial/model/post_model.dart';

int? _parseNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  return int.tryParse(value.toString());
}

int _parseInt(dynamic value, {int fallback = 0}) {
  return _parseNullableInt(value) ?? fallback;
}

bool _parseBool(dynamic value, {bool fallback = false}) {
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is int) return value == 1;
  final normalized = value.toString().trim().toLowerCase();
  if (normalized == '1' || normalized == 'true') return true;
  if (normalized == '0' || normalized == 'false') return false;
  return fallback;
}

class ReelModel {
  final int id;
  final int userId;
  final String username;
  final String name;
  final String avatarUrl;
  final String videoUrl;
  final String streamUrl;
  final String thumbnailUrl;
  final String caption;
  final int durationSec;
  final int viewsCount;
  final int likesCount;
  final int commentsCount;
  final int repostsCount;
  final bool isLiked;
  final bool isReposted;
  final String createdAt;

  const ReelModel({
    required this.id,
    required this.userId,
    required this.username,
    required this.name,
    required this.avatarUrl,
    required this.videoUrl,
    required this.streamUrl,
    required this.thumbnailUrl,
    required this.caption,
    this.durationSec = 0,
    this.viewsCount = 0,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.repostsCount = 0,
    this.isLiked = false,
    this.isReposted = false,
    required this.createdAt,
  });

  String get playbackUrl => streamUrl.isNotEmpty ? streamUrl : videoUrl;

  String get displayName =>
      name.trim().isNotEmpty ? name.trim() : username.trim();

  factory ReelModel.fromJson(Map<String, dynamic> json) {
    final rawAuthor = json['author'];
    final author = rawAuthor is Map
        ? Map<String, dynamic>.from(rawAuthor)
        : <String, dynamic>{};

    final rawAvatar =
        (author['avatar'] ?? json['avatar'] ?? json['avatar_url'] ?? '')
            .toString()
            .trim();
    final rawVideo = (json['video_url'] ?? '').toString().trim();
    final rawStream = (json['stream_url'] ?? '').toString().trim();
    final rawThumb = (json['thumbnail_url'] ?? '').toString().trim();

    final parsedUsername =
        (author['username'] ?? json['username'] ?? 'Pengguna').toString();
    final parsedName = (author['name'] ?? json['name'] ?? parsedUsername)
        .toString();

    return ReelModel(
      id: _parseInt(json['id']),
      userId: _parseInt(author['id'] ?? json['user_id']),
      username: parsedUsername,
      name: parsedName,
      avatarUrl: PostModel.resolveImageUrl(rawAvatar),
      videoUrl: PostModel.resolveImageUrl(rawVideo),
      streamUrl: PostModel.resolveImageUrl(rawStream),
      thumbnailUrl: PostModel.resolveImageUrl(rawThumb),
      caption: (json['caption'] ?? '').toString(),
      durationSec: _parseInt(json['duration_sec']),
      viewsCount: _parseInt(json['views_count']),
      likesCount: _parseInt(json['like_count'] ?? json['likes_count']),
      commentsCount: _parseInt(json['comment_count'] ?? json['comments_count']),
      repostsCount: _parseInt(json['repost_count'] ?? json['reposts_count']),
      isLiked: _parseBool(json['is_liked']),
      isReposted: _parseBool(json['is_reposted']),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }

  ReelModel copyWith({
    String? username,
    String? name,
    String? avatarUrl,
    String? caption,
    int? viewsCount,
    int? likesCount,
    int? commentsCount,
    int? repostsCount,
    bool? isLiked,
    bool? isReposted,
  }) {
    return ReelModel(
      id: id,
      userId: userId,
      username: username ?? this.username,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      videoUrl: videoUrl,
      streamUrl: streamUrl,
      thumbnailUrl: thumbnailUrl,
      caption: caption ?? this.caption,
      durationSec: durationSec,
      viewsCount: viewsCount ?? this.viewsCount,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      repostsCount: repostsCount ?? this.repostsCount,
      isLiked: isLiked ?? this.isLiked,
      isReposted: isReposted ?? this.isReposted,
      createdAt: createdAt,
    );
  }
}

class ReelCommentModel {
  final int id;
  final int reelId;
  final int userId;
  final String username;
  final String name;
  final String avatarUrl;
  final String text;
  final String createdAt;

  const ReelCommentModel({
    required this.id,
    required this.reelId,
    required this.userId,
    required this.username,
    required this.name,
    required this.avatarUrl,
    required this.text,
    required this.createdAt,
  });

  String get displayName =>
      name.trim().isNotEmpty ? name.trim() : username.trim();

  factory ReelCommentModel.fromJson(Map<String, dynamic> json) {
    final rawAuthor = json['author'];
    final author = rawAuthor is Map
        ? Map<String, dynamic>.from(rawAuthor)
        : <String, dynamic>{};

    final rawAvatar = (author['avatar'] ?? json['avatar'] ?? '')
        .toString()
        .trim();
    final parsedUsername =
        (author['username'] ?? json['username'] ?? 'Pengguna').toString();
    final parsedName = (author['name'] ?? json['name'] ?? parsedUsername)
        .toString();

    return ReelCommentModel(
      id: _parseInt(json['id']),
      reelId: _parseInt(json['reel_id']),
      userId: _parseInt(author['id'] ?? json['user_id']),
      username: parsedUsername,
      name: parsedName,
      avatarUrl: PostModel.resolveImageUrl(rawAvatar),
      text: (json['text'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}
