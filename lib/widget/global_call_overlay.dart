import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/model/call_model.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';
import 'package:ziesocial/views/call_screen.dart';
import 'package:ziesocial/widget/motion_widgets.dart';

class GlobalCallOverlay extends StatefulWidget {
  final Widget child;
  final GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey;

  const GlobalCallOverlay({
    super.key,
    required this.child,
    this.scaffoldMessengerKey,
  });

  @override
  State<GlobalCallOverlay> createState() => _GlobalCallOverlayState();
}

class _GlobalCallOverlayState extends State<GlobalCallOverlay>
    with WidgetsBindingObserver {
  String? _lastShownError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    final callVm = context.read<CallViewModel>();
    if (callVm.hasActiveCall) {
      return true;
    }
    return super.didPopRoute();
  }

  void _scheduleErrorFeedback(CallViewModel callVm, String errorMsg) {
    if (_lastShownError == errorMsg) return;
    _lastShownError = errorMsg;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (callVm.errorMessage != errorMsg) {
        _lastShownError = null;
        return;
      }

      final messenger =
          widget.scaffoldMessengerKey?.currentState ??
          ScaffoldMessenger.maybeOf(context);
      _lastShownError = null;

      if (messenger == null) return;
      callVm.clearError();

      final needsSettings = errorMsg.toLowerCase().contains('pengaturan');
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(errorMsg),
          backgroundColor: const Color(0xFFDC2626),
          action: needsSettings
              ? SnackBarAction(
                  label: 'Pengaturan',
                  textColor: Colors.white,
                  onPressed: () {
                    openAppSettings();
                  },
                )
              : null,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Selector<
          CallViewModel,
          ({
            CallUiState uiState,
            CallSessionModel? activeCall,
            String? errorMessage,
          })
        >(
          selector: (_, vm) => (
            uiState: vm.uiState,
            activeCall: vm.activeCall,
            errorMessage: vm.errorMessage,
          ),
          builder: (context, data, _) {
            final callVm = context.read<CallViewModel>();
            final error = data.errorMessage;
            if (data.uiState == CallUiState.idle) {
              if (error != null && error.isNotEmpty) {
                _scheduleErrorFeedback(callVm, error);
              }
              return const SizedBox.shrink();
            }

            if (data.uiState == CallUiState.incoming &&
                data.activeCall != null) {
              return Positioned.fill(
                child: _IncomingCallOverlay(
                  call: data.activeCall!,
                  onAccept: callVm.acceptIncomingCall,
                  onReject: callVm.rejectIncomingCall,
                ),
              );
            }

            if ((data.uiState == CallUiState.outgoing ||
                    data.uiState == CallUiState.connecting ||
                    data.uiState == CallUiState.active) &&
                data.activeCall != null) {
              return const Positioned.fill(child: CallScreen());
            }

            return const SizedBox.shrink();
          },
        ),
      ],
    );
  }
}

class _IncomingCallOverlay extends StatelessWidget {
  final CallSessionModel call;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _IncomingCallOverlay({
    required this.call,
    required this.onAccept,
    required this.onReject,
  });

  String _initialForName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final hasAvatar = call.peerAvatarUrl.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF0E0D1D),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF231D54), Color(0xFF14112E), Color(0xFF0A0914)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Column(
              children: [
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        call.isVideo
                            ? Icons.videocam_rounded
                            : Icons.call_rounded,
                        color: const Color(0xFFA5B4FC),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        call.isVideo
                            ? 'Panggilan Video Masuk'
                            : 'Panggilan Suara Masuk',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                PulseRippleAvatar(
                  radius: 56,
                  color: const Color(0xFF818CF8),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF818CF8).withValues(alpha: 0.5),
                        width: 3,
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 56,
                      backgroundColor: const Color(0xFF312E81),
                      backgroundImage: hasAvatar
                          ? NetworkImage(call.peerAvatarUrl)
                          : null,
                      onBackgroundImageError: hasAvatar ? (_, _) {} : null,
                      child: !hasAvatar
                          ? Text(
                              _initialForName(call.peerName),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 36,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  call.peerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Berdering...',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _IncomingActionButton(
                        icon: Icons.call_end_rounded,
                        label: 'Tolak',
                        color: const Color(0xFFEF4444),
                        onPressed: onReject,
                      ),
                      _IncomingActionButton(
                        icon: call.isVideo
                            ? Icons.videocam_rounded
                            : Icons.call_rounded,
                        label: 'Terima',
                        color: const Color(0xFF10B981),
                        onPressed: onAccept,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IncomingActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  const _IncomingActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTap(
          onTap: onPressed,
          mediumHaptic: true,
          child: SizedBox(
            width: 68,
            height: 68,
            child: Material(
              color: color,
              shape: const CircleBorder(),
              elevation: 4,
              clipBehavior: Clip.antiAlias,
              child: Icon(icon, color: Colors.white, size: 32),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
