import 'package:ziesocial/model/post_model.dart';

int? _parseNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  return int.tryParse(value.toString());
}

bool _parseBool(dynamic value) {
  if (value is bool) return value;
  if (value is int) return value == 1;
  final normalized = value?.toString().trim().toLowerCase();
  return normalized == '1' || normalized == 'true';
}

class NotificationModel {
  final int id;
  final String type;
  final int actorId;
  final String actorUsername;
  final String actorName;
  final String actorAvatarUrl;
  final int? postId;
  final String? postImageUrl;
  final int? conversationId;
  final String? message;
  final bool isRead;
  final String createdAt;

  const NotificationModel({
    required this.id,
    required this.type,
    required this.actorId,
    required this.actorUsername,
    required this.actorName,
    required this.actorAvatarUrl,
    this.postId,
    this.postImageUrl,
    this.conversationId,
    this.message,
    this.isRead = false,
    required this.createdAt,
  });

  String get actorDisplayName {
    final name = actorName.trim();
    if (name.isNotEmpty) return name;
    final username = actorUsername.trim();
    if (username.isNotEmpty) return username;
    return 'Pengguna';
  }

  String get description {
    final note = message?.trim() ?? '';
    switch (type) {
      case 'like':
        return 'menyukai postingan Anda';
      case 'comment':
        return note.isNotEmpty
            ? 'mengomentari: "$note"'
            : 'mengomentari postingan Anda';
      case 'follow':
        return 'mulai mengikuti Anda';
      case 'share_post':
        return note.isNotEmpty
            ? 'membagikan postingan: "$note"'
            : 'membagikan postingan kepada Anda';
      case 'missed_call':
        return 'panggilan tidak terjawab';
      case 'repost':
        if (note.isNotEmpty) {
          return note[0].toLowerCase() + note.substring(1);
        }
        return 'merepost konten Anda';
      default:
        return 'berinteraksi dengan Anda';
    }
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    final rawActor = json['actor'];
    final actor = rawActor is Map
        ? Map<String, dynamic>.from(rawActor)
        : <String, dynamic>{};

    final rawAvatar = (actor['avatar'] ?? json['actor_avatar'] ?? '')
        .toString()
        .trim();
    final rawPostImage = (json['post_image'] ?? '').toString().trim();

    return NotificationModel(
      id: _parseNullableInt(json['id']) ?? 0,
      type: (json['type'] ?? '').toString().trim(),
      actorId: _parseNullableInt(actor['id'] ?? json['actor_id']) ?? 0,
      actorUsername: (actor['username'] ?? json['actor_username'] ?? '')
          .toString(),
      actorName: (actor['name'] ?? json['actor_name'] ?? '').toString(),
      actorAvatarUrl: rawAvatar.isNotEmpty
          ? PostModel.resolveImageUrl(rawAvatar)
          : '',
      postId: _parseNullableInt(json['post_id']),
      postImageUrl: rawPostImage.isNotEmpty
          ? PostModel.resolveImageUrl(rawPostImage)
          : null,
      conversationId: _parseNullableInt(json['conversation_id']),
      message: json['message']?.toString(),
      isRead: _parseBool(json['is_read']),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }

  NotificationModel copyWith({bool? isRead}) {
    return NotificationModel(
      id: id,
      type: type,
      actorId: actorId,
      actorUsername: actorUsername,
      actorName: actorName,
      actorAvatarUrl: actorAvatarUrl,
      postId: postId,
      postImageUrl: postImageUrl,
      conversationId: conversationId,
      message: message,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }
}
