import 'package:ziesocial/model/post_model.dart';

int _parseCallInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  return int.tryParse(value.toString()) ?? fallback;
}

class CallSessionModel {
  final int callId;
  final int conversationId;
  final String callType;
  final String channelName;
  final String status;
  final int callerId;
  final int calleeId;
  final String peerName;
  final String peerAvatarUrl;
  final String appId;
  final String rtcToken;
  final int uid;
  final int durationSec;

  const CallSessionModel({
    required this.callId,
    required this.conversationId,
    required this.callType,
    required this.channelName,
    required this.status,
    required this.callerId,
    required this.calleeId,
    this.peerName = '',
    this.peerAvatarUrl = '',
    this.appId = '',
    this.rtcToken = '',
    this.uid = 0,
    this.durationSec = 0,
  });

  bool get isVideo => callType == 'video';

  factory CallSessionModel.fromJson(
    Map<String, dynamic> json, {
    String? fallbackPeerName,
    String? fallbackPeerAvatar,
  }) {
    final rawType = (json['call_type'] ?? 'audio')
        .toString()
        .trim()
        .toLowerCase();
    final normalizedType = rawType == 'video' ? 'video' : 'audio';
    final rawPeerName =
        (json['peer_name'] ?? json['caller_name'] ?? fallbackPeerName ?? '')
            .toString()
            .trim();
    final rawPeerAvatar =
        (json['peer_avatar'] ??
                json['caller_avatar'] ??
                fallbackPeerAvatar ??
                '')
            .toString()
            .trim();

    return CallSessionModel(
      callId: _parseCallInt(json['call_id'] ?? json['id']),
      conversationId: _parseCallInt(json['conversation_id']),
      callType: normalizedType,
      channelName: (json['channel_name'] ?? '').toString().trim(),
      status: (json['status'] ?? 'ringing').toString().trim().toLowerCase(),
      callerId: _parseCallInt(json['caller_id']),
      calleeId: _parseCallInt(json['callee_id']),
      peerName: rawPeerName.isNotEmpty ? rawPeerName : 'Pengguna',
      peerAvatarUrl: rawPeerAvatar.isNotEmpty
          ? PostModel.resolveImageUrl(rawPeerAvatar)
          : '',
      appId: (json['app_id'] ?? '').toString().trim(),
      rtcToken: (json['rtc_token'] ?? '').toString(),
      uid: _parseCallInt(json['uid']),
      durationSec: _parseCallInt(json['duration_sec']),
    );
  }

  CallSessionModel copyWith({
    int? callId,
    int? conversationId,
    String? callType,
    String? channelName,
    String? status,
    int? callerId,
    int? calleeId,
    String? peerName,
    String? peerAvatarUrl,
    String? appId,
    String? rtcToken,
    int? uid,
    int? durationSec,
  }) {
    return CallSessionModel(
      callId: callId ?? this.callId,
      conversationId: conversationId ?? this.conversationId,
      callType: callType ?? this.callType,
      channelName: channelName ?? this.channelName,
      status: status ?? this.status,
      callerId: callerId ?? this.callerId,
      calleeId: calleeId ?? this.calleeId,
      peerName: peerName ?? this.peerName,
      peerAvatarUrl: peerAvatarUrl ?? this.peerAvatarUrl,
      appId: appId ?? this.appId,
      rtcToken: rtcToken ?? this.rtcToken,
      uid: uid ?? this.uid,
      durationSec: durationSec ?? this.durationSec,
    );
  }
}
