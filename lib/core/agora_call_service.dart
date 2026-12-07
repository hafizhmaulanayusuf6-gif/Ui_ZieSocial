import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';

class AgoraCallService {
  RtcEngine? _engine;
  RtcEngineEventHandler? _eventHandler;
  Future<void>? _releaseInFlight;

  VoidCallback? onJoinSuccess;
  void Function(int remoteUid)? onRemoteUserJoined;
  void Function(int remoteUid)? onRemoteUserOffline;
  VoidCallback? onTokenPrivilegeWillExpire;
  void Function(String message)? onError;

  RtcEngine? get engine => _engine;

  Future<void> initializeAndJoin({
    required String appId,
    required String token,
    required String channelName,
    required int uid,
    required bool isVideo,
  }) async {
    final cleanAppId = appId.trim();
    final cleanChannel = channelName.trim();
    if (cleanAppId.isEmpty || cleanChannel.isEmpty) {
      throw ArgumentError('App ID dan channel name Agora wajib tersedia.');
    }

    await leaveAndRelease();

    final rtcEngine = createAgoraRtcEngine();
    _engine = rtcEngine;

    try {
      debugPrint('[Call] Agora initialize (isVideo=$isVideo, channel=$cleanChannel)');
      await rtcEngine.initialize(
        RtcEngineContext(
          appId: cleanAppId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );

      final handler = RtcEngineEventHandler(
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          debugPrint(
            '[Call] Agora onJoinChannelSuccess channel=${connection.channelId}, uid=${connection.localUid}',
          );
          onJoinSuccess?.call();
        },
        onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
          debugPrint('[Call] Agora onUserJoined remoteUid=$remoteUid');
          onRemoteUserJoined?.call(remoteUid);
        },
        onUserOffline:
            (
              RtcConnection connection,
              int remoteUid,
              UserOfflineReasonType reason,
            ) {
              onRemoteUserOffline?.call(remoteUid);
            },
        onTokenPrivilegeWillExpire: (RtcConnection connection, String token) {
          onTokenPrivilegeWillExpire?.call();
        },
        onError: (ErrorCodeType err, String msg) {
          final detail = msg.trim().isNotEmpty ? msg.trim() : err.name;
          debugPrint('Agora RTC error (${err.name}): $detail');
          onError?.call('Koneksi panggilan bermasalah ($detail).');
        },
      );

      _eventHandler = handler;
      rtcEngine.registerEventHandler(handler);

      await rtcEngine.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
      await rtcEngine.enableAudio();

      if (isVideo) {
        await rtcEngine.enableVideo();
        await rtcEngine.startPreview();
      } else {
        await rtcEngine.disableVideo();
      }

      await rtcEngine.setDefaultAudioRouteToSpeakerphone(isVideo);

      await rtcEngine.joinChannel(
        token: token,
        channelId: cleanChannel,
        uid: uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileCommunication,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          publishMicrophoneTrack: true,
          publishCameraTrack: isVideo,
          autoSubscribeAudio: true,
          autoSubscribeVideo: isVideo,
        ),
      );
      debugPrint('[Call] Agora joinChannel dipanggil.');
    } catch (e) {
      debugPrint('[Call] Agora initializeAndJoin error: $e');
      await leaveAndRelease();
      rethrow;
    }
  }

  Future<void> setMuted(bool muted) async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.muteLocalAudioStream(muted);
  }

  Future<void> setSpeakerOn(bool enabled) async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.setEnableSpeakerphone(enabled);
  }

  Future<void> setCameraEnabled(bool enabled) async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.enableLocalVideo(enabled);
    await rtcEngine.muteLocalVideoStream(!enabled);
  }

  Future<void> switchCamera() async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.switchCamera();
  }

  Future<void> renewToken(String newToken) async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.renewToken(newToken);
  }

  Future<void> leaveAndRelease() {
    final inFlight = _releaseInFlight;
    if (inFlight != null) {
      return inFlight;
    }

    final future = _performLeaveAndRelease();
    _releaseInFlight = future;
    return future.whenComplete(() {
      if (identical(_releaseInFlight, future)) {
        _releaseInFlight = null;
      }
    });
  }

  Future<void> _performLeaveAndRelease() async {
    final rtcEngine = _engine;
    final handler = _eventHandler;
    _engine = null;
    _eventHandler = null;

    if (rtcEngine == null) {
      return;
    }

    try {
      if (handler != null) {
        rtcEngine.unregisterEventHandler(handler);
      }
    } catch (e) {
      debugPrint('Agora unregisterEventHandler warning: $e');
    }

    try {
      await rtcEngine.stopPreview();
    } catch (_) {}

    try {
      await rtcEngine.leaveChannel();
    } catch (e) {
      debugPrint('Agora leaveChannel warning: $e');
    }

    try {
      await rtcEngine.release();
    } catch (e) {
      debugPrint('Agora release warning: $e');
    }
  }
}
