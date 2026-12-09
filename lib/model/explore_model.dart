import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/reel_model.dart';

class ExploreItemModel {
  final String itemType;
  final int id;
  final int score;
  final String? createdAt;
  final PostModel? post;
  final ReelModel? reel;

  const ExploreItemModel({
    required this.itemType,
    required this.id,
    this.score = 0,
    this.createdAt,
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

  int get viewsCount =>
      isReel ? (reel?.viewsCount ?? 0) : (post?.likesCount ?? 0);

  factory ExploreItemModel.fromJson(Map<String, dynamic> json) {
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

    return ExploreItemModel(
      itemType: type,
      id: resolvedId,
      score: int.tryParse('${json['score'] ?? 0}') ?? 0,
      createdAt: json['created_at']?.toString(),
      post: (parsedPost != null && parsedPost.id > 0) ? parsedPost : null,
      reel: (parsedReel != null && parsedReel.id > 0) ? parsedReel : null,
    );
  }

  ExploreItemModel copyWith({int? score, PostModel? post, ReelModel? reel}) {
    return ExploreItemModel(
      itemType: itemType,
      id: id,
      score: score ?? this.score,
      createdAt: createdAt,
      post: post ?? this.post,
      reel: reel ?? this.reel,
    );
  }
}
