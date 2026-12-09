import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';
import 'package:ziesocial/widget/motion_widgets.dart';

typedef _CallHeaderData = ({
  int callId,
  bool isVideo,
  String peerName,
  String peerAvatarUrl,
  String channelName,
});

class CallScreen extends StatelessWidget {
  const CallScreen({super.key});

  String _initialForName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Selector<CallViewModel, _CallHeaderData?>(
        selector: (_, vm) {
          final call = vm.activeCall;
          if (call == null) return null;
          return (
            callId: call.callId,
            isVideo: call.isVideo,
            peerName: call.peerName,
            peerAvatarUrl: call.peerAvatarUrl,
            channelName: call.channelName,
          );
        },
        builder: (context, callData, _) {
          if (callData == null) {
            return const SizedBox.shrink();
          }

          return Scaffold(
            backgroundColor: const Color(0xFF0E0D1D),
            body: callData.isVideo
                ? _buildVideoLayout(context, callData)
                : _buildVoiceLayout(context, callData),
          );
        },
      ),
    );
  }

  Widget _buildVoiceLayout(BuildContext context, _CallHeaderData call) {
    final callVm = context.read<CallViewModel>();

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1D1842), Color(0xFF13112B), Color(0xFF0B0A18)],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompactHeight = constraints.maxHeight < 520;
            final avatarRadius = isCompactHeight ? 42.0 : 56.0;

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        color: Colors.white60,
                        size: 14,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Panggilan Suara',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Selector<CallViewModel, bool>(
                    selector: (_, vm) => vm.uiState != CallUiState.active,
                    builder: (_, showPulse, _) => _buildPeerAvatar(
                      peerName: call.peerName,
                      peerAvatarUrl: call.peerAvatarUrl,
                      radius: avatarRadius,
                      showPulse: showPulse,
                    ),
                  ),
                  SizedBox(height: isCompactHeight ? 14 : 22),
                  Text(
                    call.peerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const _CallStatusText(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      highlightActive: true,
                    ),
                  ),
                  const Spacer(),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child:
                        Selector<
                          CallViewModel,
                          ({bool isMuted, bool isSpeakerOn})
                        >(
                          selector: (_, vm) => (
                            isMuted: vm.isMuted,
                            isSpeakerOn: vm.isSpeakerOn,
                          ),
                          builder: (_, controls, _) => Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _VoiceControlButton(
                                icon: controls.isMuted
                                    ? Icons.mic_off_rounded
                                    : Icons.mic_rounded,
                                label: controls.isMuted
                                    ? 'Mic Mati'
                                    : 'Bisukan',
                                isActive: controls.isMuted,
                                onPressed: callVm.toggleMute,
                              ),
                              _VoiceControlButton(
                                icon: Icons.call_end_rounded,
                                label: 'Akhiri',
                                backgroundColor: const Color(0xFFEF4444),
                                size: 64,
                                iconSize: 30,
                                onPressed: callVm.endCall,
                              ),
                              _VoiceControlButton(
                                icon: controls.isSpeakerOn
                                    ? Icons.volume_up_rounded
                                    : Icons.volume_down_rounded,
                                label: 'Speaker',
                                isActive: controls.isSpeakerOn,
                                onPressed: callVm.toggleSpeaker,
                              ),
                            ],
                          ),
                        ),
                  ),
                  SizedBox(height: isCompactHeight ? 8 : 20),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildVideoLayout(BuildContext context, _CallHeaderData call) {
    final callVm = context.read<CallViewModel>();

    return Stack(
      fit: StackFit.expand,
      children: [
        // Remote Video Full-Screen atau Placeholder Saat Menunggu / Kamera Mati
        RepaintBoundary(
          child:
              Selector<
                CallViewModel,
                ({
                  RtcEngine? engine,
                  int? remoteUid,
                  bool isRemoteVideoMuted,
                  bool showPulse,
                  bool isReconnecting,
                })
              >(
                selector: (_, vm) => (
                  engine: vm.engine,
                  remoteUid: vm.remoteUid,
                  isRemoteVideoMuted: vm.isRemoteVideoMuted,
                  showPulse: vm.uiState != CallUiState.active,
                  isReconnecting: vm.isReconnecting,
                ),
                builder: (_, remote, _) {
                  if (remote.engine != null &&
                      remote.remoteUid != null &&
                      !remote.isRemoteVideoMuted) {
                    return _StableRemoteVideoView(
                      key: ValueKey(
                        'remote_${call.channelName}_${remote.remoteUid}',
                      ),
                      engine: remote.engine!,
                      remoteUid: remote.remoteUid!,
                      channelName: call.channelName,
                    );
                  }

                  return Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF1E1B4B),
                          Color(0xFF121024),
                          Color(0xFF090910),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildPeerAvatar(
                              peerName: call.peerName,
                              peerAvatarUrl: call.peerAvatarUrl,
                              radius: 52,
                              showPulse:
                                  remote.showPulse &&
                                  !remote.isRemoteVideoMuted,
                            ),
                            const SizedBox(height: 18),
                            Text(
                              call.peerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (remote.remoteUid != null &&
                                remote.isRemoteVideoMuted &&
                                !remote.isReconnecting)
                              const Text(
                                'Kamera lawan mati',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              )
                            else
                              const _CallStatusText(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
        ),

        // Header Atas Semi-Transparan (di kiri, aman dari PIP kanan atas)
        Positioned(
          top: 0,
          left: 0,
          right: 128,
          child: RepaintBoundary(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          call.peerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const _CallStatusText(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),

        // Local Video PIP (Pojok Kanan Atas)
        Positioned(
          top: 0,
          right: 0,
          child: RepaintBoundary(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 12, right: 14),
                child: Container(
                  width: 108,
                  height: 156,
                  decoration: BoxDecoration(
                    color: const Color(0xFF181826),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.72),
                      width: 1.5,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x55000000),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12.5),
                    child:
                        Selector<
                          CallViewModel,
                          ({RtcEngine? engine, bool isCameraOn})
                        >(
                          selector: (_, vm) =>
                              (engine: vm.engine, isCameraOn: vm.isCameraOn),
                          builder: (_, local, _) {
                            if (local.engine != null && local.isCameraOn) {
                              return _StableLocalVideoView(
                                key: ValueKey('local_${call.channelName}'),
                                engine: local.engine!,
                              );
                            }
                            return const Center(
                              child: Icon(
                                Icons.videocam_off_rounded,
                                color: Colors.white60,
                                size: 32,
                              ),
                            );
                          },
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),

        // Bar Kontrol Bawah Capsule Semi-Transparan (Responsif)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: RepaintBoundary(
            child: SafeArea(
              top: false,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isVeryNarrow = constraints.maxWidth < 320;
                  final isNarrow = constraints.maxWidth < 360;
                  final buttonSize = isVeryNarrow
                      ? 40.0
                      : (isNarrow ? 44.0 : 50.0);
                  final iconSize = isVeryNarrow
                      ? 19.0
                      : (isNarrow ? 21.0 : 23.0);

                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Container(
                        margin: EdgeInsets.fromLTRB(
                          isNarrow ? 12 : 16,
                          0,
                          isNarrow ? 12 : 16,
                          18,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: isNarrow ? 8 : 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCC11111D),
                          borderRadius: BorderRadius.circular(36),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child:
                            Selector<
                              CallViewModel,
                              ({
                                bool isMuted,
                                bool isCameraOn,
                                bool isSpeakerOn,
                              })
                            >(
                              selector: (_, vm) => (
                                isMuted: vm.isMuted,
                                isCameraOn: vm.isCameraOn,
                                isSpeakerOn: vm.isSpeakerOn,
                              ),
                              builder: (_, controls, _) => Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: _VideoActionButton(
                                        tooltip: controls.isMuted
                                            ? 'Nyalakan mikrofon'
                                            : 'Bisukan mikrofon',
                                        icon: controls.isMuted
                                            ? Icons.mic_off_rounded
                                            : Icons.mic_rounded,
                                        isActive: controls.isMuted,
                                        size: buttonSize,
                                        iconSize: iconSize,
                                        onPressed: callVm.toggleMute,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: _VideoActionButton(
                                        tooltip: controls.isCameraOn
                                            ? 'Matikan kamera'
                                            : 'Nyalakan kamera',
                                        icon: controls.isCameraOn
                                            ? Icons.videocam_rounded
                                            : Icons.videocam_off_rounded,
                                        isActive: !controls.isCameraOn,
                                        size: buttonSize,
                                        iconSize: iconSize,
                                        onPressed: callVm.toggleCamera,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: _VideoActionButton(
                                        tooltip: 'Ganti kamera',
                                        icon: Icons.cameraswitch_rounded,
                                        size: buttonSize,
                                        iconSize: iconSize,
                                        onPressed: callVm.switchCamera,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: _VideoActionButton(
                                        tooltip: controls.isSpeakerOn
                                            ? 'Matikan speaker'
                                            : 'Nyalakan speaker',
                                        icon: controls.isSpeakerOn
                                            ? Icons.volume_up_rounded
                                            : Icons.volume_down_rounded,
                                        isActive: controls.isSpeakerOn,
                                        size: buttonSize,
                                        iconSize: iconSize,
                                        onPressed: callVm.toggleSpeaker,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: _VideoActionButton(
                                        tooltip: 'Akhiri panggilan',
                                        icon: Icons.call_end_rounded,
                                        backgroundColor: const Color(
                                          0xFFEF4444,
                                        ),
                                        size: buttonSize,
                                        iconSize: iconSize,
                                        onPressed: callVm.endCall,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPeerAvatar({
    required String peerName,
    required String peerAvatarUrl,
    required double radius,
    bool showPulse = true,
  }) {
    final hasAvatar = peerAvatarUrl.isNotEmpty;
    final avatarContent = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.45),
          width: 2.5,
        ),
      ),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: const Color(0xFF312E81),
        backgroundImage: hasAvatar ? NetworkImage(peerAvatarUrl) : null,
        onBackgroundImageError: hasAvatar ? (_, _) {} : null,
        child: !hasAvatar
            ? Text(
                _initialForName(peerName),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: radius * 0.65,
                  fontWeight: FontWeight.w700,
                ),
              )
            : null,
      ),
    );

    if (!showPulse) {
      return avatarContent;
    }

    return PulseRippleAvatar(
      radius: radius,
      color: const Color(0xFF6366F1),
      child: avatarContent,
    );
  }
}

class _CallStatusText extends StatelessWidget {
  final double fontSize;
  final FontWeight fontWeight;
  final bool highlightActive;

  const _CallStatusText({
    required this.fontSize,
    required this.fontWeight,
    this.highlightActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final callVm = context.read<CallViewModel>();
    return Selector<
      CallViewModel,
      ({CallUiState uiState, String? statusMessage, bool isReconnecting})
    >(
      selector: (_, vm) => (
        uiState: vm.uiState,
        statusMessage: vm.statusMessage,
        isReconnecting: vm.isReconnecting,
      ),
      builder: (_, data, _) {
        final color = data.isReconnecting
            ? const Color(0xFFFBBF24)
            : (highlightActive && data.uiState == CallUiState.active
                  ? const Color(0xFFA5B4FC)
                  : Colors.white70);

        final style = TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontFeatures: const [FontFeature.tabularFigures()],
        );

        if (data.isReconnecting) {
          return Text(
            data.statusMessage ?? 'Menyambung ulang...',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
        }

        if (data.uiState == CallUiState.active) {
          return ValueListenableBuilder<int>(
            valueListenable: callVm.elapsedSecondsNotifier,
            builder: (_, seconds, _) => Text(
              CallViewModel.formatDuration(seconds),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          );
        }

        final fallback = data.uiState == CallUiState.connecting
            ? 'Menghubungkan...'
            : (data.statusMessage ?? 'Memanggil...');

        return Text(
          fallback,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }
}

class _StableRemoteVideoView extends StatefulWidget {
  final RtcEngine engine;
  final int remoteUid;
  final String channelName;

  const _StableRemoteVideoView({
    super.key,
    required this.engine,
    required this.remoteUid,
    required this.channelName,
  });

  @override
  State<_StableRemoteVideoView> createState() => _StableRemoteVideoViewState();
}

class _StableRemoteVideoViewState extends State<_StableRemoteVideoView> {
  late VideoViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = _createController();
  }

  VideoViewController _createController() {
    return VideoViewController.remote(
      rtcEngine: widget.engine,
      canvas: VideoCanvas(uid: widget.remoteUid),
      connection: RtcConnection(channelId: widget.channelName),
    );
  }

  @override
  void didUpdateWidget(covariant _StableRemoteVideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.engine, widget.engine) ||
        oldWidget.remoteUid != widget.remoteUid ||
        oldWidget.channelName != widget.channelName) {
      _controller = _createController();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AgoraVideoView(controller: _controller);
  }
}

class _StableLocalVideoView extends StatefulWidget {
  final RtcEngine engine;

  const _StableLocalVideoView({super.key, required this.engine});

  @override
  State<_StableLocalVideoView> createState() => _StableLocalVideoViewState();
}

class _StableLocalVideoViewState extends State<_StableLocalVideoView> {
  late VideoViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = _createController();
  }

  VideoViewController _createController() {
    return VideoViewController(
      rtcEngine: widget.engine,
      canvas: const VideoCanvas(uid: 0),
    );
  }

  @override
  void didUpdateWidget(covariant _StableLocalVideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.engine, widget.engine)) {
      _controller = _createController();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AgoraVideoView(controller: _controller);
  }
}

class _VoiceControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool isActive;
  final Color? backgroundColor;
  final double size;
  final double iconSize;

  const _VoiceControlButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isActive = false,
    this.backgroundColor,
    this.size = 58,
    this.iconSize = 26,
  });

  @override
  Widget build(BuildContext context) {
    final bg =
        backgroundColor ??
        (isActive ? Colors.white : Colors.white.withValues(alpha: 0.14));
    final fg = (backgroundColor == null && isActive)
        ? const Color(0xFF111827)
        : Colors.white;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTap(
          onTap: onPressed,
          mediumHaptic: backgroundColor != null,
          child: SizedBox(
            width: size,
            height: size,
            child: Material(
              color: bg,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: Icon(icon, color: fg, size: iconSize),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _VideoActionButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool isActive;
  final Color? backgroundColor;
  final double size;
  final double iconSize;

  const _VideoActionButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.isActive = false,
    this.backgroundColor,
    this.size = 50,
    this.iconSize = 23,
  });

  @override
  Widget build(BuildContext context) {
    final bg =
        backgroundColor ??
        (isActive ? Colors.white : Colors.white.withValues(alpha: 0.14));
    final fg = (backgroundColor == null && isActive)
        ? const Color(0xFF111827)
        : Colors.white;

    return Semantics(
      label: tooltip,
      button: true,
      child: ScaleTap(
        onTap: onPressed,
        mediumHaptic: backgroundColor != null,
        child: SizedBox(
          width: size,
          height: size,
          child: Material(
            color: bg,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: Icon(icon, color: fg, size: iconSize),
          ),
        ),
      ),
    );
  }
}
