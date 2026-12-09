import 'package:flutter/material.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/model/chat_model.dart';
import 'package:ziesocial/widget/motion_widgets.dart';

class SharedReelPreviewCard extends StatelessWidget {
  final SharedReelPreviewModel? sharedReel;
  final bool isMe;
  final Color accentColor;
  final VoidCallback? onTap;
  final bool isLoading;

  const SharedReelPreviewCard({
    super.key,
    required this.sharedReel,
    required this.isMe,
    required this.accentColor,
    this.onTap,
    this.isLoading = false,
  });

  String _formatDuration(int totalSeconds) {
    if (totalSeconds <= 0) return '';
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final reel = sharedReel;
    final canOpen = reel != null && reel.canOpen;

    if (!canOpen) {
      return _buildUnavailableCard(colors);
    }

    final displayHandle = reel.username.isNotEmpty
        ? '@${reel.username}'
        : (reel.name.isNotEmpty ? reel.name : 'Pengguna');
    final avatarInitial = reel.name.isNotEmpty
        ? reel.name[0].toUpperCase()
        : (reel.username.isNotEmpty ? reel.username[0].toUpperCase() : '?');

    final cardBg = isMe
        ? Colors.white.withValues(alpha: 0.14)
        : colors.peerInnerBg;
    final borderColor = isMe
        ? Colors.white.withValues(alpha: 0.24)
        : colors.border;
    final primaryTextColor = isMe ? Colors.white : colors.textPrimary;
    final secondaryTextColor = isMe
        ? Colors.white.withValues(alpha: 0.85)
        : colors.textSecondary;
    final footerColor = isMe
        ? Colors.white.withValues(alpha: 0.92)
        : colors.accent;
    final durationLabel = _formatDuration(reel.durationSec);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: isMe
                          ? Colors.white.withValues(alpha: 0.25)
                          : colors.avatarBg,
                      backgroundImage: reel.avatarUrl.isNotEmpty
                          ? NetworkImage(reel.avatarUrl)
                          : null,
                      child: reel.avatarUrl.isEmpty
                          ? Text(
                              avatarInitial,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isMe ? Colors.white : colors.accent,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        displayHandle,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: primaryTextColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (isLoading)
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: footerColor,
                        ),
                      )
                    else
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: secondaryTextColor,
                      ),
                  ],
                ),
              ),
              AspectRatio(
                aspectRatio: 16 / 10,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (reel.thumbnailUrl.isNotEmpty)
                      Image.network(
                        reel.thumbnailUrl,
                        fit: BoxFit.cover,
                        frameBuilder: smoothImageFrameBuilder,
                        errorBuilder: (_, _, _) =>
                            const ColoredBox(color: Color(0xFF1F2937)),
                      )
                    else
                      const ColoredBox(color: Color(0xFF1F2937)),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.22),
                      ),
                    ),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.48),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.56),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.movie_creation_outlined,
                              size: 12,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Reels',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (durationLabel.isNotEmpty)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            durationLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (reel.caption.trim().isNotEmpty) ...[
                      Text(
                        reel.caption.trim(),
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.3,
                          color: secondaryTextColor,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                    ],
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.play_circle_outline_rounded,
                          size: 14,
                          color: footerColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Tonton reel',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: footerColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnavailableCard(AppColorPalette colors) {
    final bgColor = isMe
        ? Colors.white.withValues(alpha: 0.12)
        : colors.peerInnerBg;
    final borderColor = isMe
        ? Colors.white.withValues(alpha: 0.22)
        : colors.border;
    final contentColor = isMe
        ? Colors.white.withValues(alpha: 0.8)
        : colors.textSecondary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          Icon(Icons.videocam_off_outlined, size: 18, color: contentColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Reel tidak tersedia',
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                color: contentColor,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
