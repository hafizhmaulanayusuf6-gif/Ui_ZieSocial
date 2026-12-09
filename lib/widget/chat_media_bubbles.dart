import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/widget/motion_widgets.dart';

class ChatImageBubble extends StatelessWidget {
  final int? messageId;
  final String? imageUrl;
  final String caption;
  final bool isMe;
  final Color accentColor;
  final String? authToken;

  const ChatImageBubble({
    super.key,
    this.messageId,
    required this.imageUrl,
    this.caption = '',
    required this.isMe,
    required this.accentColor,
    this.authToken,
  });

  Map<String, String>? _buildImageHeaders(String url) {
    if (!url.startsWith(ApiConstants.serverRoot)) {
      return null;
    }
    return <String, String>{
      'ngrok-skip-browser-warning': 'true',
      if (authToken != null && authToken!.isNotEmpty)
        'Authorization': 'Bearer $authToken',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final cleanUrl = imageUrl?.trim() ?? '';
    final cleanCaption = caption.trim();

    if (cleanUrl.isEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 18,
            color: isMe ? Colors.white70 : colors.textSecondary,
          ),
          const SizedBox(width: 6),
          Text(
            'Foto tidak tersedia',
            style: TextStyle(
              color: isMe ? Colors.white70 : colors.textSecondary,
              fontSize: 13.5,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      );
    }

    final headers = _buildImageHeaders(cleanUrl);
    final heroTag = (messageId != null && messageId! > 0)
        ? 'chat_media_$messageId'
        : null;

    Widget buildImage() {
      return Image.network(
        cleanUrl,
        headers: headers,
        width: double.infinity,
        fit: BoxFit.cover,
        frameBuilder: smoothImageFrameBuilder,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            height: 170,
            color: isMe
                ? Colors.white.withValues(alpha: 0.14)
                : colors.peerInnerBg,
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: isMe ? Colors.white : accentColor,
                ),
              ),
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          return Container(
            height: 140,
            color: isMe
                ? Colors.white.withValues(alpha: 0.14)
                : colors.peerInnerBg,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.broken_image_outlined,
                  color: isMe ? Colors.white70 : colors.textSecondary,
                  size: 28,
                ),
                const SizedBox(height: 6),
                Text(
                  'Gagal memuat gambar',
                  style: TextStyle(
                    fontSize: 12,
                    color: isMe ? Colors.white70 : colors.textSecondary,
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    final imageContent = heroTag != null
        ? Hero(tag: heroTag, child: buildImage())
        : buildImage();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _FullScreenImageViewer(
                  imageUrl: cleanUrl,
                  headers: headers,
                  heroTag: heroTag,
                ),
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: 160,
                maxWidth: 240,
                maxHeight: 220,
              ),
              child: imageContent,
            ),
          ),
        ),
        if (cleanCaption.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            cleanCaption,
            style: TextStyle(
              color: isMe ? Colors.white : colors.textPrimary,
              fontSize: 14.5,
            ),
          ),
        ],
      ],
    );
  }
}

class _FullScreenImageViewer extends StatelessWidget {
  final String imageUrl;
  final Map<String, String>? headers;
  final String? heroTag;

  const _FullScreenImageViewer({
    required this.imageUrl,
    this.headers,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final fullImage = Image.network(
      imageUrl,
      headers: headers,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return const Center(
          child: CircularProgressIndicator(color: Colors.white),
        );
      },
      errorBuilder: (context, error, stackTrace) {
        return const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined, color: Colors.white54, size: 46),
            SizedBox(height: 10),
            Text(
              'Gambar tidak dapat dimuat',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        );
      },
    );

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: heroTag != null
                  ? Hero(tag: heroTag!, child: fullImage)
                  : fullImage,
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Tutup',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ChatAudioBubble extends StatefulWidget {
  final int messageId;
  final String? audioUrl;
  final int durationSec;
  final bool isMe;
  final Color accentColor;
  final ValueNotifier<int?> activeAudioMessageId;
  final String? authToken;

  const ChatAudioBubble({
    super.key,
    required this.messageId,
    required this.audioUrl,
    this.durationSec = 0,
    required this.isMe,
    required this.accentColor,
    required this.activeAudioMessageId,
    this.authToken,
  });

  @override
  State<ChatAudioBubble> createState() => _ChatAudioBubbleState();
}

class _ChatAudioBubbleState extends State<ChatAudioBubble> {
  VideoPlayerController? _controller;
  bool _isInitializing = false;
  bool _hasError = false;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _totalDuration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _totalDuration = Duration(
      seconds: widget.durationSec > 0 ? widget.durationSec : 0,
    );
    widget.activeAudioMessageId.addListener(_onGlobalAudioChanged);
  }

  @override
  void didUpdateWidget(covariant ChatAudioBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeAudioMessageId != widget.activeAudioMessageId) {
      oldWidget.activeAudioMessageId.removeListener(_onGlobalAudioChanged);
      widget.activeAudioMessageId.addListener(_onGlobalAudioChanged);
    }
    if (oldWidget.audioUrl != widget.audioUrl) {
      _disposeController();
      _position = Duration.zero;
      _totalDuration = Duration(
        seconds: widget.durationSec > 0 ? widget.durationSec : 0,
      );
      _hasError = false;
      _isPlaying = false;
    }
  }

  @override
  void dispose() {
    widget.activeAudioMessageId.removeListener(_onGlobalAudioChanged);
    if (widget.activeAudioMessageId.value == widget.messageId) {
      widget.activeAudioMessageId.value = null;
    }
    _disposeController();
    super.dispose();
  }

  void _disposeController() {
    final c = _controller;
    _controller = null;
    if (c != null) {
      c.removeListener(_onPlayerUpdate);
      c.dispose();
    }
  }

  Map<String, String> _buildAudioHeaders(String url) {
    if (!url.startsWith(ApiConstants.serverRoot)) {
      return const {};
    }
    return <String, String>{
      'ngrok-skip-browser-warning': 'true',
      if (widget.authToken != null && widget.authToken!.isNotEmpty)
        'Authorization': 'Bearer ${widget.authToken}',
    };
  }

  void _onGlobalAudioChanged() {
    final activeId = widget.activeAudioMessageId.value;
    if (activeId != widget.messageId && _isPlaying) {
      _controller?.pause();
    }
  }

  void _onPlayerUpdate() {
    final c = _controller;
    if (c == null || !mounted || !c.value.isInitialized) return;

    final val = c.value;
    final dur = val.duration;
    final pos = val.position;
    final finished =
        dur > Duration.zero &&
        pos >= dur - const Duration(milliseconds: 150) &&
        !val.isPlaying;

    if (finished) {
      c.seekTo(Duration.zero);
      if (widget.activeAudioMessageId.value == widget.messageId) {
        widget.activeAudioMessageId.value = null;
      }
      setState(() {
        _isPlaying = false;
        _position = Duration.zero;
        if (dur.inSeconds > 0) {
          _totalDuration = dur;
        }
      });
      return;
    }

    if (_isPlaying != val.isPlaying ||
        _position.inMilliseconds != pos.inMilliseconds ||
        (dur.inMilliseconds > 0 &&
            _totalDuration.inMilliseconds != dur.inMilliseconds)) {
      setState(() {
        _isPlaying = val.isPlaying;
        _position = pos;
        if (dur.inMilliseconds > 0) {
          _totalDuration = dur;
        }
      });
    }
  }

  Future<void> _togglePlayPause() async {
    final url = widget.audioUrl?.trim() ?? '';
    if (url.isEmpty || _isInitializing) return;

    if (_controller == null || _hasError) {
      _disposeController();
      setState(() {
        _isInitializing = true;
        _hasError = false;
      });

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(url),
        httpHeaders: _buildAudioHeaders(url),
      );

      try {
        await controller.initialize();
        await controller.setLooping(false);
        await controller.setVolume(1.0);

        if (!mounted) {
          await controller.dispose();
          return;
        }

        _controller = controller;
        controller.addListener(_onPlayerUpdate);
        if (controller.value.duration.inMilliseconds > 0) {
          _totalDuration = controller.value.duration;
        }
        widget.activeAudioMessageId.value = widget.messageId;
        await controller.play();

        if (mounted) {
          setState(() {
            _isInitializing = false;
            _isPlaying = true;
          });
        }
      } catch (e) {
        await controller.dispose();
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _hasError = true;
            _isPlaying = false;
          });
        }
      }
      return;
    }

    final c = _controller!;
    if (c.value.isPlaying) {
      await c.pause();
      if (widget.activeAudioMessageId.value == widget.messageId) {
        widget.activeAudioMessageId.value = null;
      }
      if (mounted) {
        setState(() => _isPlaying = false);
      }
    } else {
      widget.activeAudioMessageId.value = widget.messageId;
      await c.play();
      if (mounted) {
        setState(() => _isPlaying = true);
      }
    }
  }

  String _formatDuration(Duration d) {
    final totalSec = d.inSeconds < 0 ? 0 : d.inSeconds;
    final mins = (totalSec ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSec % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final cleanUrl = widget.audioUrl?.trim() ?? '';
    final fgColor = widget.isMe ? Colors.white : colors.textPrimary;
    final subColor = widget.isMe ? Colors.white70 : colors.textSecondary;
    final peerAccent = colors.accent;
    final btnBg = widget.isMe
        ? Colors.white.withValues(alpha: 0.22)
        : peerAccent.withValues(alpha: 0.15);
    final btnIconColor = widget.isMe ? Colors.white : peerAccent;

    final progress = (_totalDuration.inMilliseconds > 0)
        ? (_position.inMilliseconds / _totalDuration.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : 0.0;

    final displayDuration = _isPlaying || _position > Duration.zero
        ? '${_formatDuration(_position)} / ${_formatDuration(_totalDuration)}'
        : _formatDuration(_totalDuration);

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 190, maxWidth: 250),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: Material(
              color: btnBg,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: cleanUrl.isEmpty ? null : _togglePlayPause,
                child: _isInitializing
                    ? Padding(
                        padding: const EdgeInsets.all(10),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: btnIconColor,
                        ),
                      )
                    : Icon(
                        _hasError
                            ? Icons.refresh_rounded
                            : (_isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded),
                        color: btnIconColor,
                        size: 22,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: widget.isMe
                        ? Colors.white.withValues(alpha: 0.28)
                        : colors.border,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      widget.isMe ? Colors.white : peerAccent,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _hasError ? 'Gagal memuat audio' : displayDuration,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _hasError ? subColor : fgColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Icon(Icons.mic_rounded, size: 13, color: subColor),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
