import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/model/chat_model.dart';
import 'package:ziesocial/model/comment_model.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/viewmodel/comment_viewmodel.dart';
import 'package:ziesocial/viewmodel/explore_viewmodel.dart';
import 'package:ziesocial/viewmodel/liked_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/search_viewmodel.dart';
import 'package:ziesocial/views/chat_detail_view.dart';
import 'package:ziesocial/views/profile_view.dart';
import 'package:ziesocial/widget/motion_widgets.dart';
import 'package:ziesocial/widget/share_post_bottom_sheet.dart';

class PostCard extends StatefulWidget {
  final PostModel post;
  final String? heroTag;

  const PostCard({super.key, required this.post, this.heroTag});

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool _showLikeAnimation = false;

  Future<void> _toggleSave() async {
    HapticFeedback.lightImpact();
    final userId = int.tryParse(context.read<LoginViewModel>().user?.id ?? '');

    if (userId == null || userId < 1) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Silakan login kembali.')));
      return;
    }

    final willSave = !widget.post.isSaved;

    final success = await context.read<PostViewModel>().toggleSave(
      userId: userId,
      postId: widget.post.id,
      fallbackPost: widget.post,
    );

    if (!mounted) return;

    if (success) {
      try {
        context.read<ProfileViewModel>().syncPostSave(
          postId: widget.post.id,
          isSaved: willSave,
        );
      } catch (_) {}

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            willSave
                ? 'Postingan disimpan.'
                : 'Postingan dihapus dari simpanan.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      final message = context.read<PostViewModel>().errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message == null || message.isEmpty
                ? 'Gagal menyimpan postingan.'
                : message,
          ),
        ),
      );
    }
  }

  Future<void> _toggleLike() async {
    HapticFeedback.lightImpact();
    final userId = int.tryParse(context.read<LoginViewModel>().user?.id ?? '');

    if (userId == null || userId < 1) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Silakan login kembali.')));
      return;
    }

    final willLike = !widget.post.isLiked;
    final success = await context.read<PostViewModel>().toggleLike(
      userId: userId,
      postId: widget.post.id,
      fallbackPost: widget.post,
    );

    if (success && mounted) {
      final newLikes = (widget.post.likesCount + (willLike ? 1 : -1)).clamp(
        0,
        999999,
      );
      try {
        context.read<ProfileViewModel>().syncPostLike(
          postId: widget.post.id,
          isLiked: willLike,
          likesCount: newLikes,
        );
      } catch (_) {}
      try {
        final updatedPost = widget.post.copyWith(
          isLiked: willLike,
          likesCount: newLikes,
        );
        context.read<ExploreViewModel>().syncPost(updatedPost);
        context.read<LikedViewModel>().syncPostLike(
          postId: widget.post.id,
          isLiked: willLike,
          post: updatedPost,
        );
      } catch (_) {}
    } else if (!success && mounted) {
      final message = context.read<PostViewModel>().errorMessage;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message == null || message.isEmpty
                ? 'Gagal memperbarui suka.'
                : message,
          ),
        ),
      );
    }
  }

  Future<void> _toggleRepost() async {
    HapticFeedback.lightImpact();
    final userId = int.tryParse(context.read<LoginViewModel>().user?.id ?? '');

    if (userId == null || userId < 1) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Silakan login kembali.')));
      return;
    }

    final postVm = context.read<PostViewModel>();
    if (postVm.isReposting(widget.post.id)) return;

    final result = await postVm.toggleRepost(
      postId: widget.post.id,
      fallbackPost: widget.post,
    );

    if (!mounted) return;

    if (result != null) {
      final isReposted = result['is_reposted'] == true;
      final repostsCount =
          (result['repost_count'] as int?) ?? widget.post.repostsCount;
      final updatedPost = widget.post.copyWith(
        isReposted: isReposted,
        repostsCount: repostsCount,
      );

      try {
        context.read<ProfileViewModel>().syncPostRepost(
          postId: widget.post.id,
          isReposted: isReposted,
          repostsCount: repostsCount,
          post: updatedPost,
          currentUserId: userId,
        );
      } catch (_) {}

      try {
        context.read<ExploreViewModel>().syncPostRepost(
          postId: widget.post.id,
          isReposted: isReposted,
          repostsCount: repostsCount,
        );
        context.read<LikedViewModel>().syncPostRepost(
          postId: widget.post.id,
          isReposted: isReposted,
          repostsCount: repostsCount,
        );
      } catch (_) {}

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isReposted ? 'Postingan direpost ke profil.' : 'Repost dibatalkan.',
          ),
          duration: const Duration(milliseconds: 1500),
        ),
      );
    } else {
      final message = postVm.errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message == null || message.isEmpty
                ? 'Gagal memperbarui repost.'
                : message,
          ),
        ),
      );
    }
  }

  void _likeWithAnimation() {
    // Double-tap hanya menambahkan Like jika belum disukai.
    if (!widget.post.isLiked) {
      _toggleLike();
    }

    setState(() {
      _showLikeAnimation = true;
    });

    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;

      setState(() {
        _showLikeAnimation = false;
      });
    });
  }

  void _showPostOptions(BuildContext context, bool isOwner, int currentUserId) {
    final colors = AppColors.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (bottomSheetContext) {
        final sheetColors = AppColors.of(bottomSheetContext);
        return SafeArea(
          child: Wrap(
            children: [
              if (isOwner) ...[
                ListTile(
                  leading: Icon(Icons.edit_outlined, color: sheetColors.accent),
                  title: const Text('Edit Caption'),
                  onTap: () {
                    Navigator.pop(bottomSheetContext);
                    _showEditCaptionDialog(context, currentUserId);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline,
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    'Hapus Postingan',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () {
                    Navigator.pop(bottomSheetContext);
                    _showDeleteConfirmationDialog(context, currentUserId);
                  },
                ),
              ] else ...[
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('Opsi Postingan'),
                  subtitle: Text(
                    'Hanya pemilik postingan yang dapat mengedit atau menghapus.',
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  void _showEditCaptionDialog(BuildContext context, int currentUserId) {
    final controller = TextEditingController(text: widget.post.caption);
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Edit Caption'),
          content: TextField(
            controller: controller,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'Tulis caption baru...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final newCaption = controller.text.trim();
                Navigator.pop(dialogContext);

                final success = await context
                    .read<PostViewModel>()
                    .updateCaption(
                      userId: currentUserId,
                      postId: widget.post.id,
                      newCaption: newCaption,
                    );

                if (!context.mounted) return;

                if (success) {
                  try {
                    context.read<ProfileViewModel>().syncPostCaption(
                      postId: widget.post.id,
                      caption: newCaption,
                    );
                  } catch (_) {}
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Caption diperbarui.')),
                  );
                } else {
                  final error =
                      context.read<PostViewModel>().errorMessage ??
                      'Gagal memperbarui caption.';
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(error)));
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );
  }

  void _showDeleteConfirmationDialog(BuildContext context, int currentUserId) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Postingan'),
          content: const Text(
            'Apakah Anda yakin ingin menghapus postingan ini? Tindakan ini tidak dapat dibatalkan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(dialogContext);

                final success = await context.read<PostViewModel>().deletePost(
                  userId: currentUserId,
                  postId: widget.post.id,
                );

                if (!context.mounted) return;

                if (success) {
                  try {
                    context.read<ProfileViewModel>().syncPostDeleted(
                      postId: widget.post.id,
                    );
                  } catch (_) {}
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Postingan dihapus.')),
                  );
                } else {
                  final error =
                      context.read<PostViewModel>().errorMessage ??
                      'Gagal menghapus postingan.';
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(error)));
                }
              },
              child: const Text('Hapus Postingan'),
            ),
          ],
        );
      },
    );
  }

  void _openComments() {
    final currentUser = context.read<LoginViewModel>().user;
    final currentUserId = int.tryParse(currentUser?.id ?? '') ?? 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          CommentsBottomSheet(post: widget.post, currentUserId: currentUserId),
    );
  }

  Future<void> _openSharePost() async {
    final currentUser = context.read<LoginViewModel>().user;
    final currentUserId = int.tryParse(currentUser?.id ?? '') ?? 0;

    if (currentUserId < 1) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Silakan login kembali.')));
      return;
    }

    final parentSearchVm = context.read<SearchViewModel>();

    final sentConversation = await showModalBottomSheet<ConversationModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChangeNotifierProvider<SearchViewModel>(
        create: (_) => parentSearchVm.createScopedCopy(),
        child: SharePostBottomSheet(
          post: widget.post,
          currentUserId: currentUserId,
        ),
      ),
    );

    if (!mounted || sentConversation == null) return;

    final targetName = sentConversation.peer.name.isNotEmpty
        ? sentConversation.peer.name
        : '@${sentConversation.peer.username}';
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Postingan dibagikan ke $targetName.'),
        action: SnackBarAction(
          label: 'Buka Chat',
          onPressed: () {
            if (!mounted) return;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatDetailView(
                  conversationId: sentConversation.conversationId,
                  peer: sentConversation.peer,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final post = widget.post;
    return Container(
      margin: const EdgeInsets.only(top: 0),
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProfileView(
                          userId: post.userId,
                          username: post.username,
                        ),
                      ),
                    );
                  },
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: colors.avatarBg,
                    backgroundImage: post.avatarUrl.isNotEmpty
                        ? NetworkImage(post.avatarUrl)
                        : null,
                    child: post.avatarUrl.isEmpty
                        ? Icon(
                            Icons.person,
                            size: 18,
                            color: colors.textSecondary,
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProfileView(
                            userId: post.userId,
                            username: post.username,
                          ),
                        ),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.username,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          post.location,
                          style: TextStyle(
                            fontSize: 10,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    final currentUser = context.read<LoginViewModel>().user;
                    final currentUserId =
                        int.tryParse(currentUser?.id ?? '') ?? 0;
                    final isOwner =
                        currentUserId > 0 && currentUserId == post.userId;
                    _showPostOptions(context, isOwner, currentUserId);
                  },
                  icon: Icon(
                    Icons.more_horiz,
                    size: 22,
                    color: colors.textBody,
                  ),
                ),
              ],
            ),
          ),

          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onDoubleTap: _likeWithAnimation,
                    child: post.imageUrl.isEmpty
                        ? ColoredBox(
                            color: colors.surfaceSecondary,
                            child: Center(
                              child: Icon(
                                Icons.image_not_supported_outlined,
                                size: 42,
                                color: colors.textSecondary,
                              ),
                            ),
                          )
                        : (() {
                            final imageWidget = Image.network(
                              post.imageUrl,
                              cacheWidth: 1080,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              frameBuilder: smoothImageFrameBuilder,
                              loadingBuilder: (context, child, progress) {
                                if (progress == null) return child;

                                return ColoredBox(
                                  color: colors.surfaceSecondary,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: colors.accent,
                                    ),
                                  ),
                                );
                              },
                              errorBuilder: (_, _, _) => ColoredBox(
                                color: colors.surfaceSecondary,
                                child: Center(
                                  child: Icon(
                                    Icons.image_not_supported_outlined,
                                    size: 42,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            );
                            if (widget.heroTag == null) return imageWidget;
                            return Hero(
                              tag: widget.heroTag!,
                              child: imageWidget,
                            );
                          })(),
                  ),
                ),

                if (_showLikeAnimation)
                  IgnorePointer(
                    child: Lottie.asset(
                      'assets/animations/Like.json',
                      width: 200,
                      height: 200,
                      repeat: false,
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            child: Row(
              children: [
                _ActionIcon(
                  icon: post.isLiked ? Icons.favorite : Icons.favorite_border,
                  color: post.isLiked ? Colors.redAccent : colors.textBody,
                  useSpringBounce: true,
                  isActive: post.isLiked,
                  onTap: _toggleLike,
                ),
                const SizedBox(width: 10),
                _ActionIcon(
                  icon: Icons.mode_comment_outlined,
                  color: colors.textBody,
                  onTap: _openComments,
                ),
                const SizedBox(width: 10),
                _ActionIcon(
                  icon: Icons.repeat_rounded,
                  color: post.isReposted
                      ? const Color(0xFF10B981)
                      : colors.textBody,
                  useSpringBounce: true,
                  isActive: post.isReposted,
                  onTap: _toggleRepost,
                ),
                const SizedBox(width: 10),
                _ActionIcon(
                  icon: Icons.send_outlined,
                  color: colors.textBody,
                  onTap: _openSharePost,
                ),
                const Spacer(),
                _ActionIcon(
                  icon: widget.post.isSaved
                      ? Icons.bookmark
                      : Icons.bookmark_border,
                  color: widget.post.isSaved ? colors.accent : colors.textBody,
                  useSpringBounce: true,
                  isActive: widget.post.isSaved,
                  onTap: _toggleSave,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 16, 0),
            child: GestureDetector(
              onTap: _openComments,
              child: Text(
                '${post.likesCount} suka · ${post.commentsCount} komentar'
                '${post.repostsCount > 0 ? ' · ${post.repostsCount} repost' : ''}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textBody,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.textBody,
                  height: 1.35,
                ),
                children: [
                  TextSpan(
                    text: '${post.username}  ',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  TextSpan(text: post.caption),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(
              post.createdAt.isEmpty ? '' : post.createdAt,
              style: TextStyle(fontSize: 9, color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final VoidCallback onTap;
  final bool useSpringBounce;
  final bool isActive;

  const _ActionIcon({
    required this.icon,
    required this.onTap,
    this.color,
    this.useSpringBounce = false,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedColor = color ?? AppColors.of(context).textBody;
    final iconWidget = Icon(icon, size: 22, color: resolvedColor);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: useSpringBounce
            ? SpringBounceIcon(isActive: isActive, child: iconWidget)
            : iconWidget,
      ),
    );
  }
}

class CommentsBottomSheet extends StatefulWidget {
  final PostModel post;
  final int currentUserId;

  const CommentsBottomSheet({
    super.key,
    required this.post,
    required this.currentUserId,
  });

  @override
  State<CommentsBottomSheet> createState() => _CommentsBottomSheetState();
}

class _CommentsBottomSheetState extends State<CommentsBottomSheet> {
  final _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CommentViewModel>().fetchComments(postId: widget.post.id);
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    if (widget.currentUserId < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan login untuk berkomentar.')),
      );
      return;
    }

    final success = await context.read<CommentViewModel>().addComment(
      userId: widget.currentUserId,
      postId: widget.post.id,
      text: text,
    );

    if (!mounted) return;

    if (success) {
      _commentController.clear();
      FocusScope.of(context).unfocus();
      context.read<PostViewModel>().updateCommentCount(
        postId: widget.post.id,
        delta: 1,
      );
      try {
        context.read<ProfileViewModel>().syncPostCommentCount(
          postId: widget.post.id,
          delta: 1,
        );
      } catch (_) {}
    } else {
      final error =
          context.read<CommentViewModel>().errorMessage ??
          'Gagal menambahkan komentar.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _deleteComment(CommentModel comment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Hapus Komentar'),
        content: const Text('Apakah Anda yakin ingin menghapus komentar ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final success = await context.read<CommentViewModel>().deleteComment(
      userId: widget.currentUserId,
      commentId: comment.id,
    );

    if (!mounted) return;

    if (success) {
      context.read<PostViewModel>().updateCommentCount(
        postId: widget.post.id,
        delta: -1,
      );
      try {
        context.read<ProfileViewModel>().syncPostCommentCount(
          postId: widget.post.id,
          delta: -1,
        );
      } catch (_) {}
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Komentar berhasil dihapus.')),
      );
    } else {
      final error =
          context.read<CommentViewModel>().errorMessage ??
          'Gagal menghapus komentar.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final colors = AppColors.of(context);

    return Container(
      height: mediaQuery.size.height * 0.75,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: colors.handleBar,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Text(
                  'Komentar',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.border),
          Expanded(
            child: Consumer<CommentViewModel>(
              builder: (context, commentVm, child) {
                if (commentVm.isLoading && commentVm.comments.isEmpty) {
                  return Center(
                    child: CircularProgressIndicator(color: colors.accent),
                  );
                }

                if (commentVm.errorMessage != null &&
                    commentVm.comments.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            commentVm.errorMessage!,
                            style: TextStyle(color: colors.textSecondary),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () =>
                                commentVm.fetchComments(postId: widget.post.id),
                            child: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                if (commentVm.comments.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 48,
                            color: colors.textSecondary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Belum ada komentar.',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Jadilah yang pertama berkomentar!',
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  itemCount: commentVm.comments.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final comment = commentVm.comments[index];
                    final canDelete =
                        widget.currentUserId > 0 &&
                        (comment.userId == widget.currentUserId ||
                            widget.post.userId == widget.currentUserId);

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: colors.avatarBg,
                          backgroundImage: comment.avatarUrl.isNotEmpty
                              ? NetworkImage(comment.avatarUrl)
                              : null,
                          child: comment.avatarUrl.isEmpty
                              ? Icon(
                                  Icons.person,
                                  size: 18,
                                  color: colors.textSecondary,
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    comment.username,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    comment.createdAt,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                comment.text,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textBody,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (canDelete)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: colors.textSecondary,
                            ),
                            tooltip: 'Hapus komentar',
                            onPressed: () => _deleteComment(comment),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: EdgeInsets.only(
              left: 16,
              right: 8,
              top: 8,
              bottom: mediaQuery.viewInsets.bottom + 12,
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    style: TextStyle(color: colors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Tambahkan komentar...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: colors.textSecondary,
                      ),
                      filled: true,
                      fillColor: colors.surfaceSecondary,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(color: colors.accent),
                      ),
                    ),
                    maxLines: null,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _submitComment(),
                  ),
                ),
                const SizedBox(width: 4),
                Consumer<CommentViewModel>(
                  builder: (context, commentVm, _) {
                    if (commentVm.isSubmitting) {
                      return Padding(
                        padding: const EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.accent,
                          ),
                        ),
                      );
                    }

                    return IconButton(
                      icon: Icon(Icons.send_rounded, color: colors.accent),
                      onPressed: _submitComment,
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
