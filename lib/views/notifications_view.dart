import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/model/chat_model.dart';
import 'package:ziesocial/model/notification_model.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/notification_viewmodel.dart';
import 'package:ziesocial/views/chat_detail_view.dart';
import 'package:ziesocial/views/post_detail_view.dart';
import 'package:ziesocial/views/profile_view.dart';

const Color _primaryColor = Color(0xFF4F46E5);
const Color _pageColor = Color(0xFFF8F9FC);

class NotificationsView extends StatefulWidget {
  const NotificationsView({super.key});

  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  final ScrollController _scrollController = ScrollController();
  bool _isOpeningPost = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<NotificationViewModel>().fetchNotifications(refresh: true);
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 250) {
      context.read<NotificationViewModel>().fetchMoreNotifications();
    }
  }

  String _formatRelativeTime(String raw) {
    if (raw.trim().isEmpty) return '';
    try {
      final dt = DateTime.parse(raw.replaceFirst(' ', 'T'));
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 1) return 'Baru saja';
      if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
      if (diff.inHours < 24) return '${diff.inHours} jam';
      if (diff.inDays < 7) return '${diff.inDays} hr';
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw.length >= 10 ? raw.substring(0, 10) : raw;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'like':
        return Icons.favorite_rounded;
      case 'comment':
        return Icons.chat_bubble_rounded;
      case 'follow':
        return Icons.person_add_alt_1_rounded;
      case 'share_post':
        return Icons.send_rounded;
      case 'missed_call':
        return Icons.call_missed_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _typeBadgeColor(String type) {
    switch (type) {
      case 'like':
        return const Color(0xFFE11D48);
      case 'comment':
        return _primaryColor;
      case 'follow':
        return const Color(0xFF059669);
      case 'share_post':
        return const Color(0xFF6C5CE7);
      case 'missed_call':
        return const Color(0xFFDC2626);
      default:
        return _primaryColor;
    }
  }

  Future<void> _handleNotificationTap(NotificationModel notif) async {
    final notifVm = context.read<NotificationViewModel>();
    notifVm.markAsRead(notif.id);

    if (notif.postId != null && notif.postId! > 0) {
      if (_isOpeningPost) return;
      _isOpeningPost = true;
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      final currentUserId =
          int.tryParse(context.read<LoginViewModel>().user?.id ?? '') ?? 0;

      try {
        final post = await context.read<ChatViewModel>().fetchPostDetail(
          postId: notif.postId!,
          userId: currentUserId,
        );
        if (!mounted) return;
        if (post != null) {
          await navigator.push(
            MaterialPageRoute(
              builder: (_) => PostDetailView(
                initialPost: post,
                checkProfileDeletion: false,
              ),
            ),
          );
        } else {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Postingan ini sudah tidak tersedia.'),
            ),
          );
        }
      } finally {
        _isOpeningPost = false;
      }
      return;
    }

    if (notif.type == 'follow' && notif.actorId > 0) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfileView(
            profileUserId: notif.actorId,
            username: notif.actorUsername,
          ),
        ),
      );
      return;
    }

    if (notif.type == 'missed_call' &&
        notif.conversationId != null &&
        notif.conversationId! > 0 &&
        notif.actorId > 0) {
      final chatVm = context.read<ChatViewModel>();
      PeerModel? resolvedPeer;
      for (final conv in chatVm.conversations) {
        if (conv.conversationId == notif.conversationId) {
          resolvedPeer = conv.peer;
          break;
        }
      }
      final peer =
          resolvedPeer ??
          PeerModel(
            id: notif.actorId,
            username: notif.actorUsername,
            name: notif.actorDisplayName,
            avatar: null,
          );
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ChatDetailView(conversationId: notif.conversationId!, peer: peer),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Color(0xFF1F2937),
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Notifikasi',
          style: TextStyle(
            color: Color(0xFF111827),
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        actions: [
          Consumer<NotificationViewModel>(
            builder: (context, vm, _) {
              if (vm.unreadCount <= 0) return const SizedBox.shrink();
              return TextButton(
                onPressed: vm.markAllAsRead,
                child: const Text(
                  'Tandai semua dibaca',
                  style: TextStyle(
                    color: _primaryColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Consumer<NotificationViewModel>(
        builder: (context, vm, _) {
          if (vm.isLoading && vm.notifications.isEmpty) {
            return const _NotificationSkeletonList();
          }

          if (vm.errorMessage != null && vm.notifications.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      size: 46,
                      color: Color(0xFF94A3B8),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Gagal memuat notifikasi',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      vm.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => vm.fetchNotifications(refresh: true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            );
          }

          if (vm.notifications.isEmpty) {
            return RefreshIndicator(
              color: _primaryColor,
              onRefresh: () => vm.fetchNotifications(refresh: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.65,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: const BoxDecoration(
                                color: Color(0xFFEEF2FF),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.notifications_none_rounded,
                                size: 42,
                                color: _primaryColor,
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Belum ada notifikasi',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Interaksi baru seperti suka, komentar, pengikut baru, dan postingan dibagikan akan tampil di sini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: Color(0xFF64748B),
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton(
                              onPressed: () =>
                                  vm.fetchNotifications(refresh: true),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _primaryColor,
                                side: const BorderSide(
                                  color: Color(0xFFC7D2FE),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('Muat Ulang'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            color: _primaryColor,
            onRefresh: () => vm.fetchNotifications(refresh: true),
            child: ListView.separated(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: vm.notifications.length + (vm.isLoadingMore ? 1 : 0),
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFEDEEF2)),
              itemBuilder: (context, index) {
                if (index >= vm.notifications.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: _primaryColor,
                        ),
                      ),
                    ),
                  );
                }

                final notif = vm.notifications[index];
                final timeLabel = _formatRelativeTime(notif.createdAt);

                return Material(
                  color: notif.isRead ? Colors.white : const Color(0xFFF3F4FF),
                  child: InkWell(
                    onTap: () => _handleNotificationTap(notif),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: const Color(0xFFE2E8F0),
                                backgroundImage: notif.actorAvatarUrl.isNotEmpty
                                    ? NetworkImage(notif.actorAvatarUrl)
                                    : null,
                                child: notif.actorAvatarUrl.isEmpty
                                    ? Text(
                                        notif.actorDisplayName[0].toUpperCase(),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: _primaryColor,
                                        ),
                                      )
                                    : null,
                              ),
                              Positioned(
                                right: -2,
                                bottom: -2,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: _typeBadgeColor(notif.type),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: Icon(
                                    _typeIcon(notif.type),
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                RichText(
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  text: TextSpan(
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: Color(0xFF1E293B),
                                      height: 1.35,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: notif.actorDisplayName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const TextSpan(text: ' '),
                                      TextSpan(text: notif.description),
                                    ],
                                  ),
                                ),
                                if (timeLabel.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    timeLabel,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (notif.postImageUrl != null) ...[
                            const SizedBox(width: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                notif.postImageUrl!,
                                width: 44,
                                height: 44,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 44,
                                  height: 44,
                                  color: const Color(0xFFE2E8F0),
                                  child: const Icon(
                                    Icons.image_not_supported_outlined,
                                    size: 18,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (!notif.isRead) ...[
                            const SizedBox(width: 10),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: _primaryColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _NotificationSkeletonList extends StatelessWidget {
  const _NotificationSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 7,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, color: Color(0xFFEDEEF2)),
      itemBuilder: (context, index) {
        return Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Color(0xFFE2E8F0),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 12,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 10,
                      width: 110,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
