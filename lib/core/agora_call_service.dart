import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';

// Layanan wrapper Agora RTC untuk panggilan suara dan video realtime.
class AgoraCallService {
  RtcEngine? _engine;
  RtcEngineEventHandler? _eventHandler;
  Future<void>? _releaseInFlight;
  int _initGeneration = 0;

  VoidCallback? onJoinSuccess;
  void Function(int remoteUid)? onRemoteUserJoined;
  void Function(int remoteUid, UserOfflineReasonType reason)?
  onRemoteUserOffline;
  void Function(int remoteUid, bool isMuted)? onRemoteVideoStateChanged;
  void Function(ConnectionStateType state, ConnectionChangedReasonType reason)?
  onConnectionStateChanged;
  VoidCallback? onTokenPrivilegeWillExpire;
  void Function(String message)? onError;

  RtcEngine? get engine => _engine;

  // Menginisialisasi engine Agora, mendaftarkan listener, lalu bergabung ke channel.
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
    RtcEngine? rtcEngine;
    RtcEngineEventHandler? handler;
    final myGen = ++_initGeneration;

    rtcEngine = createAgoraRtcEngine();
    _engine = rtcEngine;

    try {
      debugPrint(
        '[Call] Agora initialize (isVideo=$isVideo, channel=$cleanChannel)',
      );
      await rtcEngine.initialize(
        RtcEngineContext(
          appId: cleanAppId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );
      if (myGen != _initGeneration) {
        if (identical(_engine, rtcEngine)) {
          await leaveAndRelease();
        } else {
          await _disposeEngineSafely(rtcEngine, handler);
        }
        return;
      }

      handler = RtcEngineEventHandler(
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          if (myGen != _initGeneration) return;
          debugPrint(
            '[Call] Agora onJoinChannelSuccess channel=${connection.channelId}, uid=${connection.localUid}',
          );
          onJoinSuccess?.call();
        },
        onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
          if (myGen != _initGeneration) return;
          debugPrint('[Call] Agora onUserJoined remoteUid=$remoteUid');
          onRemoteUserJoined?.call(remoteUid);
        },
        onUserOffline:
            (
              RtcConnection connection,
              int remoteUid,
              UserOfflineReasonType reason,
            ) {
              if (myGen != _initGeneration) return;
              onRemoteUserOffline?.call(remoteUid, reason);
            },
        onRemoteVideoStateChanged:
            (
              RtcConnection connection,
              int remoteUid,
              RemoteVideoState state,
              RemoteVideoStateReason reason,
              int elapsed,
            ) {
              if (myGen != _initGeneration) return;
              if (state == RemoteVideoState.remoteVideoStateStopped) {
                onRemoteVideoStateChanged?.call(remoteUid, true);
              } else if (state == RemoteVideoState.remoteVideoStateDecoding ||
                  state == RemoteVideoState.remoteVideoStateStarting) {
                onRemoteVideoStateChanged?.call(remoteUid, false);
              }
            },
        onConnectionStateChanged:
            (
              RtcConnection connection,
              ConnectionStateType state,
              ConnectionChangedReasonType reason,
            ) {
              if (myGen != _initGeneration) return;
              onConnectionStateChanged?.call(state, reason);
            },
        onTokenPrivilegeWillExpire: (RtcConnection connection, String token) {
          if (myGen != _initGeneration) return;
          onTokenPrivilegeWillExpire?.call();
        },
        onError: (ErrorCodeType err, String msg) {
          if (myGen != _initGeneration) return;
          final detail = msg.trim().isNotEmpty ? msg.trim() : err.name;
          debugPrint('Agora RTC error (${err.name}): $detail');
          onError?.call('Koneksi panggilan bermasalah ($detail).');
        },
      );

      _eventHandler = handler;
      rtcEngine.registerEventHandler(handler);

      await rtcEngine.enableAudio();
      await rtcEngine.setAudioProfile(
        profile: AudioProfileType.audioProfileSpeechStandard,
        scenario: AudioScenarioType.audioScenarioDefault,
      );

      if (isVideo) {
        await rtcEngine.enableVideo();
        await rtcEngine.setVideoEncoderConfiguration(
          const VideoEncoderConfiguration(
            dimensions: VideoDimensions(width: 640, height: 480),
            frameRate: 24,
          ),
        );
        unawaited(rtcEngine.startPreview());
      } else {
        await rtcEngine.disableVideo();
      }

      await rtcEngine.setDefaultAudioRouteToSpeakerphone(isVideo);

      if (myGen != _initGeneration) {
        if (identical(_engine, rtcEngine)) {
          await leaveAndRelease();
        } else {
          await _disposeEngineSafely(rtcEngine, handler);
        }
        return;
      }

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
      if (identical(_engine, rtcEngine)) {
        await leaveAndRelease();
      } else {
        await _disposeEngineSafely(rtcEngine, handler);
      }
      rethrow;
    }
  }

  // Mengatur mute atau unmute mikrofon lokal.
  Future<void> setMuted(bool muted) async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.muteLocalAudioStream(muted);
  }

  // Mengalihkan output suara antara speakerphone dan earpiece.
  Future<void> setSpeakerOn(bool enabled) async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.setEnableSpeakerphone(enabled);
  }

  // Menyalakan atau mematikan kamera lokal pada panggilan video.
  Future<void> setCameraEnabled(bool enabled) async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.enableLocalVideo(enabled);
    await rtcEngine.muteLocalVideoStream(!enabled);
  }

  // Menukar kamera depan dan belakang saat panggilan video berlangsung.
  Future<void> switchCamera() async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.switchCamera();
  }

  // Memperbarui token Agora sebelum masa berlaku token habis.
  Future<void> renewToken(String newToken) async {
    final rtcEngine = _engine;
    if (rtcEngine == null) return;
    await rtcEngine.renewToken(newToken);
  }

  // Meninggalkan channel dan melepas resource engine Agora secara idempoten.
  Future<void> leaveAndRelease() {
    _initGeneration++;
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

  // Mengosongkan referensi engine aktif lalu memicu proses dispose aman.
  Future<void> _performLeaveAndRelease() async {
    final rtcEngine = _engine;
    final handler = _eventHandler;
    _engine = null;
    _eventHandler = null;

    if (rtcEngine == null) {
      return;
    }

    await _disposeEngineSafely(rtcEngine, handler);
  }

  // Melepas event handler, menghentikan preview, keluar channel, dan release engine.
  Future<void> _disposeEngineSafely(
    RtcEngine rtcEngine,
    RtcEngineEventHandler? handler,
  ) async {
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
