import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/model/call_model.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';

class CallScreen extends StatelessWidget {
  const CallScreen({super.key});

  String _initialForName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed[0].toUpperCase();
  }

  String _statusLabel(CallViewModel vm) {
    if (vm.uiState == CallUiState.active) {
      return vm.formattedDuration;
    }
    if (vm.uiState == CallUiState.connecting) {
      return 'Menghubungkan...';
    }
    return vm.statusMessage ?? 'Memanggil...';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Consumer<CallViewModel>(
        builder: (context, callVm, _) {
          final call = callVm.activeCall;
          if (call == null) {
            return const SizedBox.shrink();
          }

          return Scaffold(
            backgroundColor: const Color(0xFF0E0D1D),
            body: call.isVideo
                ? _buildVideoLayout(context, callVm, call)
                : _buildVoiceLayout(context, callVm, call),
          );
        },
      ),
    );
  }

  Widget _buildVoiceLayout(
    BuildContext context,
    CallViewModel callVm,
    CallSessionModel call,
  ) {
    final statusText = _statusLabel(callVm);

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
                  _buildPeerAvatar(call, radius: avatarRadius),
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
                    child: Text(
                      statusText,
                      style: TextStyle(
                        color: callVm.uiState == CallUiState.active
                            ? const Color(0xFFA5B4FC)
                            : Colors.white70,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const Spacer(),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _VoiceControlButton(
                          icon: callVm.isMuted
                              ? Icons.mic_off_rounded
                              : Icons.mic_rounded,
                          label: callVm.isMuted ? 'Mic Mati' : 'Bisukan',
                          isActive: callVm.isMuted,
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
                          icon: callVm.isSpeakerOn
                              ? Icons.volume_up_rounded
                              : Icons.volume_down_rounded,
                          label: 'Speaker',
                          isActive: callVm.isSpeakerOn,
                          onPressed: callVm.toggleSpeaker,
                        ),
                      ],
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

  Widget _buildVideoLayout(
    BuildContext context,
    CallViewModel callVm,
    CallSessionModel call,
  ) {
    final engine = callVm.engine;
    final remoteUid = callVm.remoteUid;
    final statusText = _statusLabel(callVm);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Remote Video Full-Screen atau Placeholder Saat Menunggu
        if (engine != null && remoteUid != null)
          AgoraVideoView(
            key: ValueKey('remote_${call.channelName}_$remoteUid'),
            controller: VideoViewController.remote(
              rtcEngine: engine,
              canvas: VideoCanvas(uid: remoteUid),
              connection: RtcConnection(channelId: call.channelName),
            ),
          )
        else
          Container(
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
                    _buildPeerAvatar(call, radius: 52),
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
                    Text(
                      statusText,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Header Atas Semi-Transparan (di kiri, aman dari PIP kanan atas)
        Positioned(
          top: 0,
          left: 0,
          right: 128,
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
                      Text(
                        statusText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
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
                  child: (engine != null && callVm.isCameraOn)
                      ? AgoraVideoView(
                          key: ValueKey('local_${call.channelName}'),
                          controller: VideoViewController(
                            rtcEngine: engine,
                            canvas: const VideoCanvas(uid: 0),
                          ),
                        )
                      : const Center(
                          child: Icon(
                            Icons.videocam_off_rounded,
                            color: Colors.white60,
                            size: 32,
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
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: _VideoActionButton(
                                tooltip: callVm.isMuted
                                    ? 'Nyalakan mikrofon'
                                    : 'Bisukan mikrofon',
                                icon: callVm.isMuted
                                    ? Icons.mic_off_rounded
                                    : Icons.mic_rounded,
                                isActive: callVm.isMuted,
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
                                tooltip: callVm.isCameraOn
                                    ? 'Matikan kamera'
                                    : 'Nyalakan kamera',
                                icon: callVm.isCameraOn
                                    ? Icons.videocam_rounded
                                    : Icons.videocam_off_rounded,
                                isActive: !callVm.isCameraOn,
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
                                tooltip: callVm.isSpeakerOn
                                    ? 'Matikan speaker'
                                    : 'Nyalakan speaker',
                                icon: callVm.isSpeakerOn
                                    ? Icons.volume_up_rounded
                                    : Icons.volume_down_rounded,
                                isActive: callVm.isSpeakerOn,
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
                                backgroundColor: const Color(0xFFEF4444),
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
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPeerAvatar(CallSessionModel call, {required double radius}) {
    final hasAvatar = call.peerAvatarUrl.isNotEmpty;
    return Container(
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
        backgroundImage: hasAvatar ? NetworkImage(call.peerAvatarUrl) : null,
        onBackgroundImageError: hasAvatar ? (_, _) {} : null,
        child: !hasAvatar
            ? Text(
                _initialForName(call.peerName),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: radius * 0.65,
                  fontWeight: FontWeight.w700,
                ),
              )
            : null,
      ),
    );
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
        SizedBox(
          width: size,
          height: size,
          child: Material(
            color: bg,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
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
      child: SizedBox(
        width: size,
        height: size,
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Icon(icon, color: fg, size: iconSize),
          ),
        ),
      ),
    );
  }
}
