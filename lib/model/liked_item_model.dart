import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/reel_model.dart';

class LikedItemModel {
  final String itemType;
  final int id;
  final String? likedAt;
  final PostModel? post;
  final ReelModel? reel;

  const LikedItemModel({
    required this.itemType,
    required this.id,
    this.likedAt,
    this.post,
    this.reel,
  });

  String get uniqueKey => '${itemType}_$id';
  bool get isPost => itemType == 'post' && post != null;
  bool get isReel => itemType == 'reel' && reel != null;

  String? get thumbnailUrl {
    if (isPost) {
      final url = post!.imageUrl.trim();
      return url.isNotEmpty ? url : null;
    }
    if (isReel) {
      final url = reel!.thumbnailUrl.trim();
      return url.isNotEmpty ? url : null;
    }
    return null;
  }

  factory LikedItemModel.fromJson(Map<String, dynamic> json) {
    final type = (json['item_type'] ?? '').toString().trim().toLowerCase();
    final rawPost = json['post'];
    final rawReel = json['reel'];

    final parsedPost = rawPost is Map
        ? PostModel.fromJson(Map<String, dynamic>.from(rawPost))
        : null;
    final parsedReel = rawReel is Map
        ? ReelModel.fromJson(Map<String, dynamic>.from(rawReel))
        : null;

    final resolvedId =
        int.tryParse('${json['id'] ?? 0}') ??
        (parsedPost?.id ?? parsedReel?.id ?? 0);

    return LikedItemModel(
      itemType: type,
      id: resolvedId,
      likedAt: json['liked_at']?.toString(),
      post: (parsedPost != null && parsedPost.id > 0) ? parsedPost : null,
      reel: (parsedReel != null && parsedReel.id > 0) ? parsedReel : null,
    );
  }

  LikedItemModel copyWith({String? likedAt, PostModel? post, ReelModel? reel}) {
    return LikedItemModel(
      itemType: itemType,
      id: id,
      likedAt: likedAt ?? this.likedAt,
      post: post ?? this.post,
      reel: reel ?? this.reel,
    );
  }
}
