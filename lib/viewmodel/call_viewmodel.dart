import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:ziesocial/core/agora_call_service.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/fcm_service.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/core/pusher_service.dart';
import 'package:ziesocial/model/call_model.dart';
import 'package:ziesocial/model/post_model.dart';

// Status siklus tampilan layar panggilan suara/video.
enum CallUiState { idle, outgoing, incoming, connecting, active, ended }

// ViewModel utama untuk mengelola sesi panggilan suara/video Agora dan signaling Pusher/FCM.
class CallViewModel extends ChangeNotifier {
  static const int ringTimeoutSeconds = 45;

  final ApiClient _apiClient;
  final AgoraCallService _agoraService;
  final PusherService _pusherService = PusherService();
  final FcmService _fcmService = FcmService();

  CallViewModel(this._apiClient, {AgoraCallService? agoraService})
    : _agoraService = agoraService ?? AgoraCallService() {
    _bindAgoraCallbacks();
  }

  CallUiState _uiState = CallUiState.idle;
  CallSessionModel? _activeCall;
  int? _currentUserId;
  int? _remoteUid;
  bool _isMuted = false;
  bool _isSpeakerOn = false;
  bool _isCameraOn = false;
  bool _isRemoteVideoMuted = false;
  bool _isReconnecting = false;
  final ValueNotifier<int> elapsedSecondsNotifier = ValueNotifier<int>(0);
  String? _statusMessage;
  String? _errorMessage;

  bool _isEnding = false;
  bool _isRefreshingToken = false;
  bool _isDisposed = false;
  bool _isStartRequestInFlight = false;
  bool _startCancelledBeforeResponse = false;

  Timer? _ringTimeoutTimer;
  Timer? _durationTimer;
  Timer? _reconnectGraceTimer;
  final List<int> _seenCallIds = [];

  CallUiState get uiState => _uiState;
  CallSessionModel? get activeCall => _activeCall;
  int? get remoteUid => _remoteUid;
  bool get isMuted => _isMuted;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isCameraOn => _isCameraOn;
  bool get isRemoteVideoMuted => _isRemoteVideoMuted;
  bool get isReconnecting => _isReconnecting;
  int get elapsedSeconds => elapsedSecondsNotifier.value;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  RtcEngine? get engine => _agoraService.engine;
  bool get hasActiveCall => _uiState != CallUiState.idle;

  // Memformat total detik panggilan menjadi teks durasi MM:SS atau H:MM:SS.
  static String formatDuration(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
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

  String get formattedDuration => formatDuration(elapsedSecondsNotifier.value);

  // Memanggil notifyListeners secara aman hanya jika ViewModel belum di-dispose.
  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  // Menghapus pesan error panggilan yang sedang tampil.
  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      _safeNotify();
    }
  }

  // Menghubungkan seluruh event callback engine Agora RTC ke state panggilan.
  void _bindAgoraCallbacks() {
    _agoraService.onJoinSuccess = () {
      if (_isDisposed || _uiState == CallUiState.idle) return;
      if (_uiState == CallUiState.connecting && _remoteUid != null) {
        _transitionToActive();
      } else {
        _safeNotify();
      }
    };

    _agoraService.onRemoteUserJoined = (int remoteUid) {
      if (_isDisposed || _uiState == CallUiState.idle) return;
      _reconnectGraceTimer?.cancel();
      _reconnectGraceTimer = null;
      _isReconnecting = false;
      _isRemoteVideoMuted = false;
      _remoteUid = remoteUid;
      if (_uiState == CallUiState.active) {
        _statusMessage = 'Terhubung';
      }
      _transitionToActive();
    };

    _agoraService.onRemoteUserOffline =
        (int remoteUid, UserOfflineReasonType reason) {
          if (_isDisposed || _uiState == CallUiState.idle) return;
          if (_remoteUid == remoteUid) {
            _remoteUid = null;
          }

          final canRecover =
              reason == UserOfflineReasonType.userOfflineDropped &&
              (_uiState == CallUiState.active ||
                  _uiState == CallUiState.connecting);

          if (canRecover) {
            _isReconnecting = true;
            _statusMessage = 'Koneksi lawan terputus, menyambung ulang...';
            _reconnectGraceTimer?.cancel();
            _reconnectGraceTimer = Timer(const Duration(seconds: 10), () {
              if (_isDisposed || _uiState == CallUiState.idle) return;
              if (_remoteUid == null && !_isEnding) {
                unawaited(endCall());
              }
            });
            _safeNotify();
            return;
          }

          if (_uiState == CallUiState.active ||
              _uiState == CallUiState.connecting) {
            unawaited(endCall());
          } else {
            _safeNotify();
          }
        };

    _agoraService.onRemoteVideoStateChanged = (int remoteUid, bool isMuted) {
      if (_isDisposed || _uiState == CallUiState.idle) return;
      if (_remoteUid != null && _remoteUid != remoteUid) return;
      if (_isRemoteVideoMuted != isMuted) {
        _isRemoteVideoMuted = isMuted;
        _safeNotify();
      }
    };

    _agoraService.onConnectionStateChanged =
        (ConnectionStateType state, ConnectionChangedReasonType reason) {
          if (_isDisposed || _uiState == CallUiState.idle) return;
          if (state == ConnectionStateType.connectionStateReconnecting) {
            _isReconnecting = true;
            _statusMessage = 'Menyambung ulang...';
            _safeNotify();
          } else if (state == ConnectionStateType.connectionStateConnected) {
            if (_isReconnecting) {
              _isReconnecting = false;
              if (_uiState == CallUiState.active) {
                _statusMessage = 'Terhubung';
              }
              _safeNotify();
            }
          } else if (state == ConnectionStateType.connectionStateFailed) {
            if (!_isEnding) {
              _errorMessage = 'Koneksi panggilan terputus.';
              unawaited(endCall());
            }
          }
        };

    _agoraService.onTokenPrivilegeWillExpire = () {
      unawaited(_refreshCallToken());
    };

    _agoraService.onError = (String message) {
      if (_isDisposed || _uiState == CallUiState.idle) return;
      _errorMessage = message;
      _safeNotify();
    };
  }

  // Mendaftarkan listener signaling panggilan masuk/keluar pada Pusher dan FCM.
  void bindSignaling({required int currentUserId}) {
    if (currentUserId < 1) return;
    _currentUserId = currentUserId;

    _pusherService.onCallInvite = handleIncomingCallInvite;
    _pusherService.onCallAccepted = onRemoteCallAccepted;
    _pusherService.onCallRejected = onRemoteCallRejected;
    _pusherService.onCallEnded = onRemoteCallEnded;
    _pusherService.onCallMissed = onRemoteCallMissed;

    _fcmService.onIncomingCallReceived = handleIncomingCallInvite;
  }

  // Memeriksa dan meminta izin runtime mikrofon (serta kamera untuk video call).
  Future<bool> _ensurePermissions(bool isVideo) async {
    final requiredPerms = <Permission>[
      Permission.microphone,
      if (isVideo) Permission.camera,
    ];

    bool isAllowed(PermissionStatus? status) =>
        status != null && (status.isGranted || status.isLimited);

    try {
      final missing = <Permission>[];
      final statuses = <Permission, PermissionStatus>{};
      for (final perm in requiredPerms) {
        final current = await perm.status;
        statuses[perm] = current;
        if (!isAllowed(current)) {
          missing.add(perm);
        }
      }

      if (missing.isEmpty) {
        return true;
      }

      debugPrint('[Call] Meminta izin runtime (isVideo=$isVideo)...');
      final requestedStatuses = await missing.request();
      statuses.addAll(requestedStatuses);
      final micStatus = statuses[Permission.microphone];
      final camStatus = isVideo ? statuses[Permission.camera] : null;
      debugPrint('[Call] Status izin: mic=$micStatus, cam=$camStatus');

      final micOk = isAllowed(micStatus);
      final camOk = !isVideo || isAllowed(camStatus);

      if (micOk && camOk) {
        return true;
      }

      final isPermanent =
          (micStatus?.isPermanentlyDenied ?? false) ||
          (micStatus?.isRestricted ?? false) ||
          (camStatus?.isPermanentlyDenied ?? false) ||
          (camStatus?.isRestricted ?? false);

      if (isPermanent) {
        _errorMessage = isVideo
            ? 'Izin mikrofon atau kamera ditolak permanen. Aktifkan di Pengaturan aplikasi.'
            : 'Izin mikrofon ditolak permanen. Aktifkan di Pengaturan aplikasi.';
      } else {
        _errorMessage = isVideo
            ? 'Izin mikrofon dan kamera diperlukan untuk melakukan video call.'
            : 'Izin mikrofon diperlukan untuk melakukan panggilan suara.';
      }
      _safeNotify();
      return false;
    } on MissingPluginException catch (e) {
      debugPrint('[Call] permission_handler MissingPluginException: $e');
      _errorMessage =
          'Plugin izin belum aktif. Stop lalu jalankan ulang aplikasi (full rebuild).';
      _safeNotify();
      return false;
    } catch (e) {
      debugPrint('[Call] Gagal memeriksa izin runtime: $e');
      _errorMessage = 'Gagal memeriksa izin mikrofon/kamera.';
      _safeNotify();
      return false;
    }
  }

  // Memulai panggilan keluar baru ke lawan bicara lalu bergabung ke channel Agora.
  Future<bool> startCall({
    required int conversationId,
    required String callType,
    required int peerId,
    required String peerName,
    String? peerAvatar,
    int? currentUserId,
  }) async {
    debugPrint(
      '[Call] startCall(conv=$conversationId, type=$callType, peer=$peerId, uid=${currentUserId ?? _currentUserId})',
    );

    if (currentUserId != null && currentUserId > 0 && _currentUserId == null) {
      bindSignaling(currentUserId: currentUserId);
    }

    if (_uiState != CallUiState.idle || _isEnding || _isStartRequestInFlight) {
      debugPrint(
        '[Call] startCall ditolak: uiState=$_uiState, isEnding=$_isEnding, inFlight=$_isStartRequestInFlight',
      );
      _errorMessage = 'Panggilan lain sedang berlangsung.';
      _safeNotify();
      return false;
    }

    final token = _apiClient.authToken;
    if (token == null || token.isEmpty) {
      debugPrint('[Call] startCall gagal: authToken kosong (401).');
      _errorMessage = 'Sesi login tidak ditemukan. Silakan login kembali.';
      _safeNotify();
      return false;
    }

    if (conversationId < 1 || peerId < 1) {
      debugPrint('[Call] startCall gagal: conversationId/peerId tidak valid.');
      _errorMessage = 'Tujuan panggilan tidak valid.';
      _safeNotify();
      return false;
    }

    final isVideo = callType.trim().toLowerCase() == 'video';
    final normalizedType = isVideo ? 'video' : 'audio';

    final permissionsOk = await _ensurePermissions(isVideo);
    if (!permissionsOk) {
      debugPrint(
        '[Call] startCall dibatalkan karena izin ditolak: $_errorMessage',
      );
      return false;
    }

    final rawAvatar = peerAvatar?.trim() ?? '';
    final resolvedAvatar = rawAvatar.isNotEmpty
        ? PostModel.resolveImageUrl(rawAvatar)
        : '';

    _errorMessage = null;
    _remoteUid = null;
    _isRemoteVideoMuted = false;
    _isReconnecting = false;
    elapsedSecondsNotifier.value = 0;
    _isMuted = false;
    _isCameraOn = isVideo;
    _isSpeakerOn = isVideo;
    _uiState = CallUiState.outgoing;
    _statusMessage = 'Menghubungi...';
    _isStartRequestInFlight = true;
    _startCancelledBeforeResponse = false;
    _activeCall = CallSessionModel(
      callId: 0,
      conversationId: conversationId,
      callType: normalizedType,
      channelName: '',
      status: 'connecting',
      callerId: _currentUserId ?? currentUserId ?? 0,
      calleeId: peerId,
      peerName: peerName.trim().isNotEmpty ? peerName.trim() : 'Pengguna',
      peerAvatarUrl: resolvedAvatar,
    );
    _safeNotify();

    try {
      debugPrint('[Call] Mengirim POST ${ApiConstants.callStart}...');
      final res = await _apiClient
          .post(
            ApiConstants.callStart,
            body: {
              'conversation_id': conversationId,
              'call_type': normalizedType,
            },
          )
          .timeout(const Duration(seconds: 15));

      final rawData = res['data'];
      if (rawData is! Map) {
        throw Exception('Respons server tidak valid saat memulai panggilan.');
      }

      final session = CallSessionModel.fromJson(
        Map<String, dynamic>.from(rawData),
        fallbackPeerName: peerName,
        fallbackPeerAvatar: peerAvatar,
      );

      if (session.callId < 1 ||
          session.channelName.isEmpty ||
          session.appId.isEmpty) {
        throw Exception('Data sesi panggilan Agora tidak lengkap.');
      }

      _markCallIdSeen(session.callId);

      // Jika pemanggil menekan tutup sebelum respons HTTP start.php tiba.
      if (_startCancelledBeforeResponse || _uiState == CallUiState.idle) {
        unawaited(
          _apiClient
              .post(ApiConstants.callEnd, body: {'call_id': session.callId})
              .catchError((_) => <String, dynamic>{}),
        );
        return false;
      }

      _activeCall = session;
      _statusMessage = 'Memanggil...';
      _startRingTimeout(isCaller: true);
      _safeNotify();

      debugPrint(
        '[Call] Join Agora channel=${session.channelName}, uid=${session.uid}, callId=${session.callId}',
      );
      await _joinAgoraChannel(session);
      return true;
    } on TimeoutException catch (e) {
      debugPrint('[Call] startCall timeout: $e');
      _cancelAllTimers();
      await _agoraService.leaveAndRelease();
      if (_startCancelledBeforeResponse) {
        _resetStateInternal();
        return false;
      }
      _resetStateInternal(
        error: 'Koneksi ke server panggilan timeout. Periksa jaringan Anda.',
      );
      return false;
    } on MissingPluginException catch (e) {
      debugPrint('[Call] Agora MissingPluginException: $e');
      _cancelAllTimers();
      await _agoraService.leaveAndRelease();
      _resetStateInternal(
        error:
            'SDK panggilan belum aktif. Stop lalu jalankan ulang aplikasi (full rebuild).',
      );
      return false;
    } catch (e) {
      debugPrint('[Call] startCall gagal: $e');
      _cancelAllTimers();
      await _agoraService.leaveAndRelease();
      if (_startCancelledBeforeResponse) {
        _resetStateInternal();
        return false;
      }
      final msg = e.toString().replaceFirst('Exception: ', '').trim();
      _resetStateInternal(
        error: msg.isNotEmpty ? msg : 'Gagal memulai panggilan.',
      );
      return false;
    } finally {
      _isStartRequestInFlight = false;
      _startCancelledBeforeResponse = false;
    }
  }

  // Menangani payload undangan panggilan masuk dari Pusher atau FCM dengan deduplikasi.
  void handleIncomingCallInvite(Map<String, dynamic> data) {
    if (_isDisposed) return;

    final callId = int.tryParse('${data['call_id'] ?? data['id'] ?? ''}') ?? 0;
    final callerId = int.tryParse('${data['caller_id'] ?? ''}') ?? 0;
    final conversationId =
        int.tryParse('${data['conversation_id'] ?? ''}') ?? 0;
    final channelName = (data['channel_name'] ?? '').toString().trim();

    if (callId < 1 || conversationId < 1 || channelName.isEmpty) {
      return;
    }

    if (_currentUserId != null && callerId == _currentUserId) {
      return;
    }

    // Deduplikasi jika Pusher call-invite dan FCM incoming_call tiba bersamaan.
    if (_seenCallIds.contains(callId)) {
      return;
    }

    // Abaikan jika sedang berada di panggilan lain.
    if (_uiState != CallUiState.idle && _activeCall?.callId != callId) {
      return;
    }

    _markCallIdSeen(callId);

    final session = CallSessionModel.fromJson(data);
    _errorMessage = null;
    _remoteUid = null;
    _isRemoteVideoMuted = false;
    _isReconnecting = false;
    elapsedSecondsNotifier.value = 0;
    _isMuted = false;
    _isCameraOn = session.isVideo;
    _isSpeakerOn = session.isVideo;
    _activeCall = session;
    _uiState = CallUiState.incoming;
    _statusMessage = session.isVideo
        ? 'Panggilan video masuk...'
        : 'Panggilan suara masuk...';

    _startRingTimeout(isCaller: false);
    _safeNotify();
  }

  // Menerima panggilan masuk, meminta token sesi dari backend, lalu bergabung ke Agora.
  Future<bool> acceptIncomingCall() async {
    final current = _activeCall;
    if (_uiState != CallUiState.incoming || current == null || _isEnding) {
      return false;
    }

    debugPrint('[Call] acceptIncomingCall(callId=${current.callId})');
    final permissionsOk = await _ensurePermissions(current.isVideo);
    if (!permissionsOk) {
      return false;
    }

    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;

    _errorMessage = null;
    _uiState = CallUiState.connecting;
    _statusMessage = 'Menghubungkan...';
    _safeNotify();

    try {
      final res = await _apiClient
          .post(
            ApiConstants.callRespond,
            body: {'call_id': current.callId, 'action': 'accept'},
          )
          .timeout(const Duration(seconds: 15));

      final rawData = res['data'];
      if (rawData is! Map) {
        throw Exception('Respons server tidak valid saat menerima panggilan.');
      }

      final accepted = CallSessionModel.fromJson(
        Map<String, dynamic>.from(rawData),
        fallbackPeerName: current.peerName,
        fallbackPeerAvatar: current.peerAvatarUrl,
      );

      if (accepted.appId.isEmpty || accepted.channelName.isEmpty) {
        throw Exception('Konfigurasi channel Agora tidak tersedia.');
      }

      if (_uiState == CallUiState.idle) {
        return false;
      }

      _activeCall = accepted;
      _safeNotify();

      await _joinAgoraChannel(accepted);
      return true;
    } on MissingPluginException catch (e) {
      debugPrint('[Call] acceptIncomingCall MissingPluginException: $e');
      _cancelAllTimers();
      await _agoraService.leaveAndRelease();
      _resetStateInternal(
        error:
            'SDK panggilan belum aktif. Stop lalu jalankan ulang aplikasi (full rebuild).',
      );
      return false;
    } catch (e) {
      debugPrint('[Call] acceptIncomingCall gagal: $e');
      _cancelAllTimers();
      await _agoraService.leaveAndRelease();
      final msg = e.toString().replaceFirst('Exception: ', '').trim();
      _resetStateInternal(
        error: msg.isNotEmpty ? msg : 'Gagal menerima panggilan.',
      );
      return false;
    }
  }

  // Menolak panggilan masuk, mereset state lokal, dan memberi tahu backend.
  Future<void> rejectIncomingCall() async {
    final current = _activeCall;
    if (current == null || current.callId < 1) {
      _resetStateInternal();
      return;
    }

    final callId = current.callId;
    debugPrint('[Call] rejectIncomingCall(callId=$callId)');
    _cancelAllTimers();
    _resetStateInternal();
    unawaited(_agoraService.leaveAndRelease());

    try {
      await _apiClient
          .post(
            ApiConstants.callRespond,
            body: {'call_id': callId, 'action': 'reject'},
          )
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('[Call] rejectIncomingCall warning: $e');
    }
  }

  // Mengakhiri panggilan aktif/keluar, melepas Agora, dan mengirim sinyal selesai ke server.
  Future<void> endCall() async {
    if (_isEnding) return;

    if (_isStartRequestInFlight && (_activeCall?.callId ?? 0) < 1) {
      debugPrint('[Call] endCall sebelum startCall selesai, menandai cancel.');
      _startCancelledBeforeResponse = true;
      _cancelAllTimers();
      _resetStateInternal();
      return;
    }

    final callId = _activeCall?.callId ?? 0;
    if (callId < 1 && _uiState == CallUiState.idle) {
      return;
    }

    debugPrint('[Call] endCall(callId=$callId)');
    _isEnding = true;
    _cancelAllTimers();
    _resetStateInternal();

    try {
      await Future.wait([
        _agoraService.leaveAndRelease(),
        if (callId > 0)
          _apiClient
              .post(ApiConstants.callEnd, body: {'call_id': callId})
              .timeout(const Duration(seconds: 5))
              .catchError((Object e) {
                debugPrint('[Call] endCall API warning: $e');
                return <String, dynamic>{};
              }),
      ]);
    } catch (e) {
      debugPrint('[Call] endCall warning: $e');
    } finally {
      _isEnding = false;
      _safeNotify();
    }
  }

  // Memperbarui status panggilan keluar saat penerima menyetujui panggilan.
  void onRemoteCallAccepted(Map<String, dynamic> data) {
    if (_isDisposed) return;
    final callId = int.tryParse('${data['call_id'] ?? ''}') ?? 0;
    final current = _activeCall;
    if (current == null || callId < 1 || callId != current.callId) return;

    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;

    if (_uiState == CallUiState.outgoing) {
      _activeCall = current.copyWith(status: 'accepted');
      if (_remoteUid != null) {
        _transitionToActive();
      } else {
        _uiState = CallUiState.connecting;
        _statusMessage = 'Menghubungkan...';
        _safeNotify();
      }
    }
  }

  // Menangani event panggilan ditolak oleh pihak penerima.
  void onRemoteCallRejected(Map<String, dynamic> data) {
    _handleRemoteTermination(data, reason: 'Panggilan ditolak.');
  }

  // Menangani event panggilan diakhiri oleh lawan bicara.
  void onRemoteCallEnded(Map<String, dynamic> data) {
    _handleRemoteTermination(data, reason: null);
  }

  // Menangani event panggilan tidak terjawab dari sinyal remote.
  void onRemoteCallMissed(Map<String, dynamic> data) {
    _handleRemoteTermination(data, reason: 'Panggilan tidak terjawab.');
  }

  // Menutup sesi panggilan lokal dan melepas Agora saat panggilan dihentikan pihak lawan.
  void _handleRemoteTermination(Map<String, dynamic> data, {String? reason}) {
    if (_isDisposed) return;
    final callId = int.tryParse('${data['call_id'] ?? ''}') ?? 0;
    final current = _activeCall;
    if (current == null || callId < 1 || callId != current.callId) return;

    _cancelAllTimers();
    _resetStateInternal(statusMsg: reason);
    unawaited(_agoraService.leaveAndRelease());
  }

  // Mengubah status mute/unmute mikrofon selama panggilan berlangsung.
  Future<void> toggleMute() async {
    if (_uiState == CallUiState.idle) return;
    final next = !_isMuted;
    try {
      await _agoraService.setMuted(next);
      _isMuted = next;
      _safeNotify();
    } catch (e) {
      debugPrint('toggleMute warning: $e');
    }
  }

  // Mengalihkan output audio antara speakerphone dan earpiece.
  Future<void> toggleSpeaker() async {
    if (_uiState == CallUiState.idle) return;
    final next = !_isSpeakerOn;
    try {
      await _agoraService.setSpeakerOn(next);
      _isSpeakerOn = next;
      _safeNotify();
    } catch (e) {
      debugPrint('toggleSpeaker warning: $e');
    }
  }

  // Menyalakan atau mematikan kamera lokal pada panggilan video.
  Future<void> toggleCamera() async {
    if (_uiState == CallUiState.idle || _activeCall?.isVideo != true) return;
    final next = !_isCameraOn;
    try {
      await _agoraService.setCameraEnabled(next);
      _isCameraOn = next;
      _safeNotify();
    } catch (e) {
      debugPrint('toggleCamera warning: $e');
    }
  }

  // Menukar kamera depan dan belakang selama panggilan video aktif.
  Future<void> switchCamera() async {
    if (_uiState == CallUiState.idle || _activeCall?.isVideo != true) return;
    try {
      await _agoraService.switchCamera();
    } catch (e) {
      debugPrint('switchCamera warning: $e');
    }
  }

  // Menginisialisasi dan bergabung ke channel Agora sesuai data sesi panggilan.
  Future<void> _joinAgoraChannel(CallSessionModel session) async {
    final joinUid = session.uid > 0 ? session.uid : (_currentUserId ?? 0);
    await _agoraService.initializeAndJoin(
      appId: session.appId,
      token: session.rtcToken,
      channelName: session.channelName,
      uid: joinUid,
      isVideo: session.isVideo,
    );
  }

  // Meminta token RTC baru ke backend dan memperbaruinya di engine Agora.
  Future<void> _refreshCallToken() async {
    final current = _activeCall;
    if (_isRefreshingToken ||
        current == null ||
        current.callId < 1 ||
        _uiState == CallUiState.idle) {
      return;
    }

    _isRefreshingToken = true;
    try {
      final res = await _apiClient.post(
        ApiConstants.callToken,
        body: {'call_id': current.callId},
      );
      final rawData = res['data'];
      if (rawData is Map) {
        final newToken = (rawData['rtc_token'] ?? '').toString();
        if (newToken.isNotEmpty) {
          await _agoraService.renewToken(newToken);
          if (_activeCall?.callId == current.callId) {
            _activeCall = _activeCall?.copyWith(rtcToken: newToken);
          }
        }
      }
    } catch (e) {
      debugPrint('refreshCallToken warning: $e');
    } finally {
      _isRefreshingToken = false;
    }
  }

  // Mengubah status panggilan menjadi aktif dan mulai menghitung durasi panggilan.
  void _transitionToActive() {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;

    if (_uiState != CallUiState.active) {
      _uiState = CallUiState.active;
      _statusMessage = 'Terhubung';
      if (_activeCall != null) {
        _activeCall = _activeCall!.copyWith(status: 'accepted');
      }
      _startDurationTimer();
    }
    _safeNotify();
  }

  // Menjalankan timer batas waktu dering agar panggilan otomatis berakhir jika tak dijawab.
  void _startRingTimeout({required bool isCaller}) {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = Timer(const Duration(seconds: ringTimeoutSeconds), () {
      if (_isDisposed) return;
      if (isCaller && _uiState == CallUiState.outgoing) {
        unawaited(endCall());
      } else if (!isCaller && _uiState == CallUiState.incoming) {
        _cancelAllTimers();
        _resetStateInternal(statusMsg: 'Panggilan tidak terjawab.');
        unawaited(_agoraService.leaveAndRelease());
      }
    });
  }

  // Menjalankan timer per detik untuk memperbarui durasi panggilan aktif.
  void _startDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isDisposed || _uiState != CallUiState.active) return;
      elapsedSecondsNotifier.value++;
    });
  }

  // Membatalkan seluruh timer dering, durasi, dan masa tenggang reconnect.
  void _cancelAllTimers() {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    _durationTimer?.cancel();
    _durationTimer = null;
    _reconnectGraceTimer?.cancel();
    _reconnectGraceTimer = null;
  }

  // Mencatat callId yang pernah diproses (maks 50 terakhir) untuk mencegah duplikasi invite.
  void _markCallIdSeen(int callId) {
    if (callId < 1 || _seenCallIds.contains(callId)) return;
    _seenCallIds.add(callId);
    if (_seenCallIds.length > 50) {
      _seenCallIds.removeAt(0);
    }
  }

  // Mengembalikan seluruh state panggilan ke kondisi idle dengan pesan status/error opsional.
  void _resetStateInternal({String? statusMsg, String? error}) {
    _uiState = CallUiState.idle;
    _activeCall = null;
    _remoteUid = null;
    _isMuted = false;
    _isSpeakerOn = false;
    _isCameraOn = false;
    _isRemoteVideoMuted = false;
    _isReconnecting = false;
    elapsedSecondsNotifier.value = 0;
    _statusMessage = statusMsg;
    if (error != null) {
      _errorMessage = error;
    }
    _safeNotify();
  }

  // Membersihkan seluruh state, listener FCM, dan engine Agora saat pengguna logout.
  void clear() {
    _cancelAllTimers();
    _seenCallIds.clear();
    _currentUserId = null;
    _isEnding = false;
    _isRefreshingToken = false;
    _isStartRequestInFlight = false;
    _startCancelledBeforeResponse = false;
    _fcmService.onIncomingCallReceived = null;
    _errorMessage = null;
    _resetStateInternal();
    unawaited(_agoraService.leaveAndRelease());
  }

  // Menghentikan timer, melepas resource Agora, dan men-dispose notifier saat dihancurkan.
  @override
  void dispose() {
    _isDisposed = true;
    _cancelAllTimers();
    _fcmService.onIncomingCallReceived = null;
    unawaited(_agoraService.leaveAndRelease());
    elapsedSecondsNotifier.dispose();
    super.dispose();
  }
}
