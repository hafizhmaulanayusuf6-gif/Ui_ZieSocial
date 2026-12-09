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

class PeerModel {
  final int id;
  final String username;
  final String name;
  final String? avatar;

  const PeerModel({
    required this.id,
    required this.username,
    required this.name,
    this.avatar,
  });

  factory PeerModel.fromJson(Map<String, dynamic> json) {
    return PeerModel(
      id: _parseInt(json['id']),
      username: json['username']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      avatar: json['avatar']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'name': name,
    'avatar': avatar,
  };
}

class ConversationModel {
  final int conversationId;
  final String? lastMessage;
  final String? lastMessageTime;
  final PeerModel peer;
  final int unreadCount;

  const ConversationModel({
    required this.conversationId,
    this.lastMessage,
    this.lastMessageTime,
    required this.peer,
    this.unreadCount = 0,
  });

  factory ConversationModel.fromJson(Map<String, dynamic> json) {
    final rawPeer = json['peer'];
    return ConversationModel(
      conversationId: _parseInt(json['conversation_id']),
      lastMessage: json['last_message']?.toString(),
      lastMessageTime: json['last_message_time']?.toString(),
      peer: PeerModel.fromJson(
        rawPeer is Map
            ? Map<String, dynamic>.from(rawPeer)
            : <String, dynamic>{},
      ),
      unreadCount: _parseInt(json['unread_count']),
    );
  }

  ConversationModel copyWith({
    int? conversationId,
    String? lastMessage,
    String? lastMessageTime,
    PeerModel? peer,
    int? unreadCount,
  }) {
    return ConversationModel(
      conversationId: conversationId ?? this.conversationId,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageTime: lastMessageTime ?? this.lastMessageTime,
      peer: peer ?? this.peer,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }
}

class RepliedMessageSnippet {
  final int id;
  final int senderId;
  final String senderName;
  final String message;
  final bool isDeleted;

  const RepliedMessageSnippet({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.message,
    this.isDeleted = false,
  });

  factory RepliedMessageSnippet.fromJson(Map<String, dynamic> json) {
    return RepliedMessageSnippet(
      id: _parseInt(json['id']),
      senderId: _parseInt(json['sender_id']),
      senderName: json['sender_name']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      isDeleted: _parseBool(json['is_deleted']),
    );
  }

  RepliedMessageSnippet copyWith({
    int? id,
    int? senderId,
    String? senderName,
    String? message,
    bool? isDeleted,
  }) {
    return RepliedMessageSnippet(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      message: message ?? this.message,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sender_id': senderId,
    'sender_name': senderName,
    'message': message,
    'is_deleted': isDeleted,
  };
}

class SharedPostPreviewModel {
  final int? id;
  final int? userId;
  final String username;
  final String name;
  final String avatarUrl;
  final String imageUrl;
  final String caption;
  final String createdAt;
  final bool isAvailable;

  const SharedPostPreviewModel({
    this.id,
    this.userId,
    this.username = '',
    this.name = '',
    this.avatarUrl = '',
    this.imageUrl = '',
    this.caption = '',
    this.createdAt = '',
    this.isAvailable = false,
  });

  /// Hanya postingan yang tersedia dan memiliki ID valid yang boleh dibuka.
  bool get canOpen => isAvailable && id != null && id! > 0;

  factory SharedPostPreviewModel.fromJson(Map<String, dynamic> json) {
    final author = json['author'] is Map
        ? Map<String, dynamic>.from(json['author'] as Map)
        : <String, dynamic>{};

    final parsedId = _parseNullableInt(json['id']);
    final parsedUserId = _parseNullableInt(json['user_id'] ?? author['id']);
    final rawAvailable = json.containsKey('is_available')
        ? _parseBool(json['is_available'])
        : (parsedId != null && parsedId > 0);
    final available = rawAvailable && parsedId != null && parsedId > 0;

    final rawAvatar =
        (json['avatar'] ?? author['avatar'] ?? json['avatar_url'] ?? '')
            .toString();
    final rawImage = (json['image'] ?? '').toString();

    return SharedPostPreviewModel(
      id: available ? parsedId : null,
      userId: available ? parsedUserId : null,
      username: available
          ? (json['username'] ?? author['username'] ?? '').toString()
          : '',
      name: available ? (json['name'] ?? author['name'] ?? '').toString() : '',
      avatarUrl: available ? PostModel.resolveImageUrl(rawAvatar) : '',
      imageUrl: available ? PostModel.resolveImageUrl(rawImage) : '',
      caption: available ? (json['caption'] ?? '').toString() : '',
      createdAt: available
          ? (json['create_date'] ?? json['created_at'] ?? '').toString()
          : '',
      isAvailable: available,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'username': username,
    'name': name,
    'avatar': avatarUrl,
    'image': imageUrl,
    'caption': caption,
    'create_date': createdAt,
    'is_available': isAvailable,
  };
}

class SharedReelPreviewModel {
  final int? id;
  final int? userId;
  final String username;
  final String name;
  final String avatarUrl;
  final String thumbnailUrl;
  final String videoUrl;
  final String streamUrl;
  final String caption;
  final int durationSec;
  final bool isAvailable;

  const SharedReelPreviewModel({
    this.id,
    this.userId,
    this.username = '',
    this.name = '',
    this.avatarUrl = '',
    this.thumbnailUrl = '',
    this.videoUrl = '',
    this.streamUrl = '',
    this.caption = '',
    this.durationSec = 0,
    this.isAvailable = false,
  });

  bool get canOpen => isAvailable && id != null && id! > 0;

  factory SharedReelPreviewModel.fromJson(Map<String, dynamic> json) {
    final author = json['author'] is Map
        ? Map<String, dynamic>.from(json['author'] as Map)
        : <String, dynamic>{};

    final parsedId = _parseNullableInt(json['id']);
    final parsedUserId = _parseNullableInt(json['user_id'] ?? author['id']);
    final rawAvailable = json.containsKey('is_available')
        ? _parseBool(json['is_available'])
        : (parsedId != null && parsedId > 0);
    final available = rawAvailable && parsedId != null && parsedId > 0;

    final rawAvatar =
        (json['avatar'] ?? author['avatar'] ?? json['avatar_url'] ?? '')
            .toString();
    final rawThumb = (json['thumbnail_url'] ?? '').toString();
    final rawVideo = (json['video_url'] ?? '').toString();
    final rawStream = (json['stream_url'] ?? '').toString();

    return SharedReelPreviewModel(
      id: available ? parsedId : null,
      userId: available ? parsedUserId : null,
      username: available
          ? (json['username'] ?? author['username'] ?? '').toString()
          : '',
      name: available ? (json['name'] ?? author['name'] ?? '').toString() : '',
      avatarUrl: available ? PostModel.resolveImageUrl(rawAvatar) : '',
      thumbnailUrl: available ? PostModel.resolveImageUrl(rawThumb) : '',
      videoUrl: available ? PostModel.resolveImageUrl(rawVideo) : '',
      streamUrl: available ? PostModel.resolveImageUrl(rawStream) : '',
      caption: available ? (json['caption'] ?? '').toString() : '',
      durationSec: available ? _parseInt(json['duration_sec']) : 0,
      isAvailable: available,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'username': username,
    'name': name,
    'avatar': avatarUrl,
    'thumbnail_url': thumbnailUrl,
    'video_url': videoUrl,
    'stream_url': streamUrl,
    'caption': caption,
    'duration_sec': durationSec,
    'is_available': isAvailable,
  };
}

class CallLogPreviewModel {
  final int id;
  final String callType;
  final String status;
  final int callerId;
  final int calleeId;
  final int durationSec;
  final String? startedAt;
  final String? endedAt;

  const CallLogPreviewModel({
    required this.id,
    required this.callType,
    required this.status,
    required this.callerId,
    required this.calleeId,
    this.durationSec = 0,
    this.startedAt,
    this.endedAt,
  });

  bool get isVideo => callType == 'video';

  String get formattedDuration {
    final safe = durationSec < 0 ? 0 : durationSec;
    final hours = safe ~/ 3600;
    final minutes = (safe % 3600) ~/ 60;
    final seconds = safe % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  String get summaryText {
    final label = isVideo ? 'Panggilan video' : 'Panggilan suara';
    switch (status) {
      case 'ended':
        return '$label · $formattedDuration';
      case 'missed':
        return '$label tak terjawab';
      case 'rejected':
        return '$label ditolak';
      default:
        return label;
    }
  }

  factory CallLogPreviewModel.fromJson(Map<String, dynamic> json) {
    final rawType = (json['call_type'] ?? 'audio')
        .toString()
        .trim()
        .toLowerCase();
    return CallLogPreviewModel(
      id: _parseInt(json['id']),
      callType: rawType == 'video' ? 'video' : 'audio',
      status: (json['status'] ?? 'ended').toString().trim().toLowerCase(),
      callerId: _parseInt(json['caller_id']),
      calleeId: _parseInt(json['callee_id']),
      durationSec: _parseInt(json['duration_sec']),
      startedAt: json['started_at']?.toString(),
      endedAt: json['ended_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'call_type': callType,
    'status': status,
    'caller_id': callerId,
    'callee_id': calleeId,
    'duration_sec': durationSec,
    'started_at': startedAt,
    'ended_at': endedAt,
  };
}

class ChatMessageModel {
  static const String typeText = 'text';
  static const String typeSharedPost = 'shared_post';
  static const String typeSharedReel = 'shared_reel';
  static const String typeCallLog = 'call_log';
  static const String typeImage = 'image';
  static const String typeAudio = 'audio';
  static const String deletedPlaceholder = 'Pesan ini telah dihapus';
  static const String sharedPostFallbackPreview = 'Membagikan postingan';
  static const String sharedReelFallbackPreview = 'Membagikan reel';
  static const String callLogFallbackPreview = 'Panggilan';
  static const String imageFallbackPreview = 'Mengirim foto';
  static const String audioFallbackPreview = 'Mengirim pesan suara';

  final int id;
  final int conversationId;
  final int senderId;
  final int? replyToMessageId;
  final RepliedMessageSnippet? replyMessage;
  final String messageType;
  final int? sharedPostId;
  final SharedPostPreviewModel? sharedPost;
  final int? sharedReelId;
  final SharedReelPreviewModel? sharedReel;
  final int? callLogId;
  final CallLogPreviewModel? callLog;
  final String? mediaUrl;
  final int? mediaDurationSec;
  final String message;
  final bool isEdited;
  final String? editedAt;
  final bool isDeletedForEveryone;
  final String? deletedAt;
  final String createdAt;

  const ChatMessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    this.replyToMessageId,
    this.replyMessage,
    this.messageType = typeText,
    this.sharedPostId,
    this.sharedPost,
    this.sharedReelId,
    this.sharedReel,
    this.callLogId,
    this.callLog,
    this.mediaUrl,
    this.mediaDurationSec,
    required this.message,
    this.isEdited = false,
    this.editedAt,
    this.isDeletedForEveryone = false,
    this.deletedAt,
    required this.createdAt,
  });

  bool get isSharedPost => messageType == typeSharedPost;
  bool get isSharedReel => messageType == typeSharedReel;
  bool get isCallLog => messageType == typeCallLog;
  bool get isImage => messageType == typeImage;
  bool get isAudio => messageType == typeAudio;

  String get formattedMediaDuration {
    final safe = (mediaDurationSec ?? 0) < 0 ? 0 : (mediaDurationSec ?? 0);
    final hours = safe ~/ 3600;
    final minutes = (safe % 3600) ~/ 60;
    final seconds = safe % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  /// Teks preview yang aman untuk daftar percakapan.
  String get conversationPreviewText {
    if (isDeletedForEveryone) {
      return deletedPlaceholder;
    }
    if (isSharedPost) {
      final note = message.trim();
      return note.isNotEmpty ? note : sharedPostFallbackPreview;
    }
    if (isSharedReel) {
      final note = message.trim();
      return note.isNotEmpty ? note : sharedReelFallbackPreview;
    }
    if (isImage) {
      final note = message.trim();
      return note.isNotEmpty ? note : imageFallbackPreview;
    }
    if (isAudio) {
      return audioFallbackPreview;
    }
    if (isCallLog) {
      if (callLog != null) {
        return callLog!.summaryText;
      }
      final note = message.trim();
      return note.isNotEmpty ? note : callLogFallbackPreview;
    }
    return message;
  }

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    final isDeleted = _parseBool(json['is_deleted_for_everyone']);
    final rawType = (json['message_type'] ?? typeText).toString().trim();
    final normalizedType = rawType.isNotEmpty ? rawType : typeText;

    final rawReply = json['reply_message'];
    final parsedReply = !isDeleted && rawReply is Map
        ? RepliedMessageSnippet.fromJson(Map<String, dynamic>.from(rawReply))
        : null;

    final rawSharedPost = json['shared_post'];
    final parsedSharedPost = !isDeleted && rawSharedPost is Map
        ? SharedPostPreviewModel.fromJson(
            Map<String, dynamic>.from(rawSharedPost),
          )
        : null;

    final parsedSharedPostId = isDeleted
        ? null
        : _parseNullableInt(json['shared_post_id']) ?? parsedSharedPost?.id;

    final rawSharedReel = json['shared_reel'];
    final parsedSharedReel = !isDeleted && rawSharedReel is Map
        ? SharedReelPreviewModel.fromJson(
            Map<String, dynamic>.from(rawSharedReel),
          )
        : null;

    final parsedSharedReelId = isDeleted
        ? null
        : _parseNullableInt(json['shared_reel_id']) ?? parsedSharedReel?.id;

    final rawCallLog = json['call_log'];
    final parsedCallLog = !isDeleted && rawCallLog is Map
        ? CallLogPreviewModel.fromJson(Map<String, dynamic>.from(rawCallLog))
        : null;
    final parsedCallLogId = isDeleted
        ? null
        : _parseNullableInt(json['call_log_id']) ?? parsedCallLog?.id;

    final rawMediaUrl = (json['media_url'] ?? '').toString().trim();
    final resolvedMediaUrl = (!isDeleted && rawMediaUrl.isNotEmpty)
        ? PostModel.resolveImageUrl(rawMediaUrl)
        : null;
    final parsedMediaDuration = isDeleted
        ? null
        : _parseNullableInt(json['media_duration_sec']);

    return ChatMessageModel(
      id: _parseInt(json['id'] ?? json['message_id']),
      conversationId: _parseInt(json['conversation_id']),
      senderId: _parseInt(json['sender_id']),
      replyToMessageId: isDeleted
          ? null
          : _parseNullableInt(json['reply_to_message_id']),
      replyMessage: parsedReply,
      messageType: normalizedType,
      sharedPostId: parsedSharedPostId,
      sharedPost: parsedSharedPost,
      sharedReelId: parsedSharedReelId,
      sharedReel: parsedSharedReel,
      callLogId: parsedCallLogId,
      callLog: parsedCallLog,
      mediaUrl: resolvedMediaUrl,
      mediaDurationSec: parsedMediaDuration,
      message: isDeleted ? '' : (json['message']?.toString() ?? ''),
      isEdited: isDeleted ? false : _parseBool(json['is_edited']),
      editedAt: isDeleted ? null : json['edited_at']?.toString(),
      isDeletedForEveryone: isDeleted,
      deletedAt: json['deleted_at']?.toString(),
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  ChatMessageModel copyWith({
    int? id,
    int? conversationId,
    int? senderId,
    int? replyToMessageId,
    bool clearReplyToMessageId = false,
    RepliedMessageSnippet? replyMessage,
    bool clearReplyMessage = false,
    String? messageType,
    int? sharedPostId,
    bool clearSharedPost = false,
    SharedPostPreviewModel? sharedPost,
    int? sharedReelId,
    bool clearSharedReel = false,
    SharedReelPreviewModel? sharedReel,
    int? callLogId,
    bool clearCallLog = false,
    CallLogPreviewModel? callLog,
    String? mediaUrl,
    int? mediaDurationSec,
    bool clearMedia = false,
    String? message,
    bool? isEdited,
    String? editedAt,
    bool clearEditedAt = false,
    bool? isDeletedForEveryone,
    String? deletedAt,
    bool clearDeletedAt = false,
    String? createdAt,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      senderId: senderId ?? this.senderId,
      replyToMessageId: clearReplyToMessageId
          ? null
          : (replyToMessageId ?? this.replyToMessageId),
      replyMessage: clearReplyMessage
          ? null
          : (replyMessage ?? this.replyMessage),
      messageType: messageType ?? this.messageType,
      sharedPostId: clearSharedPost
          ? null
          : (sharedPostId ?? this.sharedPostId),
      sharedPost: clearSharedPost ? null : (sharedPost ?? this.sharedPost),
      sharedReelId: clearSharedReel
          ? null
          : (sharedReelId ?? this.sharedReelId),
      sharedReel: clearSharedReel ? null : (sharedReel ?? this.sharedReel),
      callLogId: clearCallLog ? null : (callLogId ?? this.callLogId),
      callLog: clearCallLog ? null : (callLog ?? this.callLog),
      mediaUrl: clearMedia ? null : (mediaUrl ?? this.mediaUrl),
      mediaDurationSec: clearMedia
          ? null
          : (mediaDurationSec ?? this.mediaDurationSec),
      message: message ?? this.message,
      isEdited: isEdited ?? this.isEdited,
      editedAt: clearEditedAt ? null : (editedAt ?? this.editedAt),
      isDeletedForEveryone: isDeletedForEveryone ?? this.isDeletedForEveryone,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'conversation_id': conversationId,
    'sender_id': senderId,
    'reply_to_message_id': replyToMessageId,
    'reply_message': replyMessage?.toJson(),
    'message_type': messageType,
    'shared_post_id': sharedPostId,
    'shared_post': sharedPost?.toJson(),
    'shared_reel_id': sharedReelId,
    'shared_reel': sharedReel?.toJson(),
    'call_log_id': callLogId,
    'call_log': callLog?.toJson(),
    'media_url': mediaUrl,
    'media_duration_sec': mediaDurationSec,
    'message': message,
    'is_edited': isEdited,
    'edited_at': editedAt,
    'is_deleted_for_everyone': isDeletedForEveryone,
    'deleted_at': deletedAt,
    'created_at': createdAt,
  };
}
