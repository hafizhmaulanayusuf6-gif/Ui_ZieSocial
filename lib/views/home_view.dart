import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/core/pusher_service.dart';
import 'package:ziesocial/model/story_model.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/comment_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/notification_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/story_viewmodel.dart';
import 'package:ziesocial/views/create_story_view.dart';
import 'package:ziesocial/views/notifications_view.dart';
import 'package:ziesocial/views/profile_view.dart';
import 'package:ziesocial/views/search_view.dart';
import 'package:ziesocial/views/story_viewer_view.dart';
import 'package:ziesocial/widget/motion_widgets.dart';
import 'package:ziesocial/widget/post_card.dart';

class HomeView extends StatefulWidget {
  final bool isEmbeddedInShell;

  const HomeView({super.key, this.isEmbeddedInShell = false});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  final ScrollController _scrollController = ScrollController();
  final PusherService _pusherService = PusherService();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final userId = int.tryParse(
        context.read<LoginViewModel>().user?.id ?? '',
      );

      if (userId == null || userId < 1) {
        return;
      }

      context.read<PostViewModel>().fetchPosts(userId: userId);
      context.read<StoryViewModel>().fetchStories(userId: userId);
      context.read<NotificationViewModel>().fetchNotifications();
      context.read<ChatViewModel>().fetchConversations(userId: userId);

      // Inisialisasi Pusher dan hubungkan event realtime
      _pusherService.init(currentUserId: userId).then((_) {
        _pusherService.subscribeToFeed();

        _pusherService.onPostCreated = (data) {
          if (mounted) {
            context.read<PostViewModel>().handleRealtimePostCreated(data);
          }
        };
        _pusherService.onPostDeleted = (postId) {
          if (mounted) {
            context.read<PostViewModel>().handleRealtimePostDeleted(postId);
          }
        };
        _pusherService.onPostLiked = (postId, likedUserId, count) {
          if (mounted) {
            context.read<PostViewModel>().handleRealtimePostLiked(
              postId,
              likedUserId,
              count,
              userId,
            );
          }
        };
        _pusherService.onPostUnliked = (postId, unlikedUserId, count) {
          if (mounted) {
            context.read<PostViewModel>().handleRealtimePostUnliked(
              postId,
              unlikedUserId,
              count,
              userId,
            );
          }
        };
        _pusherService.onCommentCreated = (postId, comment, count) {
          if (mounted) {
            context.read<PostViewModel>().handleRealtimeCommentCount(
              postId,
              count,
            );
            context.read<CommentViewModel>().handleRealtimeCommentCreated(
              postId,
              comment,
              count,
            );
          }
        };
        _pusherService.onCommentDeleted = (postId, commentId, count) {
          if (mounted) {
            context.read<PostViewModel>().handleRealtimeCommentCount(
              postId,
              count,
            );
            context.read<CommentViewModel>().handleRealtimeCommentDeleted(
              postId,
              commentId,
              count,
            );
          }
        };
        _pusherService.onStoryCreated = (data) {
          if (mounted) {
            context.read<StoryViewModel>().handleRealtimeStoryCreated(data);
          }
        };
        _pusherService.onStoryDeleted = (storyId, storyUserId) {
          if (mounted) {
            context.read<StoryViewModel>().handleRealtimeStoryDeleted(
              storyId,
              storyUserId,
            );
          }
        };
      });
    });
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 300) {
      final userId = int.tryParse(
        context.read<LoginViewModel>().user?.id ?? '',
      );
      if (userId != null && userId > 0) {
        context.read<PostViewModel>().fetchMorePosts(userId: userId);
      }
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _pusherService.unsubscribeFromFeed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: colors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: colors.pageBackground,
        extendBody: true,
        body: SafeArea(
          bottom: !widget.isEmbeddedInShell,
          child: RefreshIndicator(
            color: colors.accent,
            onRefresh: () async {
              final userId = int.tryParse(
                context.read<LoginViewModel>().user?.id ?? '',
              );
              if (userId != null && userId > 0) {
                await Future.wait([
                  context.read<PostViewModel>().fetchPosts(
                    userId: userId,
                    refresh: true,
                  ),
                  context.read<StoryViewModel>().fetchStories(userId: userId),
                  context.read<NotificationViewModel>().fetchNotifications(
                    refresh: true,
                  ),
                ]);
              }
            },
            child: CustomScrollView(
              controller: _scrollController,
              slivers: [
                const SliverToBoxAdapter(child: _HomeHeader()),
                const SliverToBoxAdapter(child: StoriesSection()),
                Consumer<PostViewModel>(
                  builder: (context, viewModel, child) {
                    if (viewModel.isLoading && viewModel.posts.isEmpty) {
                      return const SliverToBoxAdapter(
                        child: _HomeFeedSkeleton(),
                      );
                    }

                    if (viewModel.errorMessage != null &&
                        viewModel.posts.isEmpty) {
                      return SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 40,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.wifi_off_rounded,
                                size: 48,
                                color: Colors.redAccent,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Gagal memuat beranda',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                viewModel.errorMessage!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colors.accentButton,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () {
                                  final userId = int.tryParse(
                                    context.read<LoginViewModel>().user?.id ??
                                        '',
                                  );

                                  if (userId != null && userId > 0) {
                                    viewModel.fetchPosts(userId: userId);
                                  }
                                },
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                ),
                                label: const Text('Muat Ulang'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    if (viewModel.posts.isEmpty) {
                      return SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 48,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: colors.accent.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.photo_library_outlined,
                                  size: 42,
                                  color: colors.accent,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Belum ada postingan',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Tarik ke bawah untuk menyegarkan atau bagikan foto pertama Anda.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => PostCard(
                          key: ValueKey(viewModel.posts[index].id),
                          post: viewModel.posts[index],
                        ),
                        childCount: viewModel.posts.length,
                      ),
                    );
                  },
                ),
                Consumer<PostViewModel>(
                  builder: (context, vm, child) {
                    if (vm.isLoadingMore) {
                      return SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: colors.accent,
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                    final bottomInset = MediaQuery.paddingOf(context).bottom;
                    final spacerHeight = widget.isEmbeddedInShell
                        ? (bottomInset + 20 > 96.0 ? bottomInset + 20 : 96.0)
                        : 24.0;
                    return SliverToBoxAdapter(
                      child: SizedBox(height: spacerHeight),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final loggedInUser = context.watch<LoginViewModel>().user;
    final avatarUrl = (loggedInUser != null && loggedInUser.avatar.isNotEmpty)
        ? StoryItemModel.resolveStoryUrl(loggedInUser.avatar)
        : '';

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.dividerSubtle)),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: Text(
              'ZieSocial',
              style: TextStyle(
                color: colors.accent,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Profil saya',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ProfileView()),
                );
              },
              icon: CircleAvatar(
                radius: 16,
                backgroundColor: colors.avatarBg,
                backgroundImage: avatarUrl.isNotEmpty
                    ? NetworkImage(avatarUrl)
                    : null,
                child: avatarUrl.isEmpty
                    ? Icon(Icons.person_rounded, color: colors.accent, size: 20)
                    : null,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Cari pengguna',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const SearchView(isTab: false),
                      ),
                    );
                  },
                  icon: Icon(
                    Icons.search_rounded,
                    color: colors.accent,
                    size: 24,
                  ),
                ),
                Consumer<NotificationViewModel>(
                  builder: (context, notifVm, _) {
                    final unread = notifVm.unreadCount;
                    return IconButton(
                      tooltip: 'Notifikasi',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const NotificationsView(),
                          ),
                        );
                      },
                      icon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            Icons.notifications_none_rounded,
                            color: colors.accent,
                            size: 24,
                          ),
                          Positioned(
                            right: -6,
                            top: -5,
                            child: AnimatedBadgePop(
                              count: unread,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4.5,
                                  vertical: 1,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 16,
                                  minHeight: 16,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.chatAccent,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: colors.surface,
                                    width: 1.5,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    unread > 99 ? '99+' : '$unread',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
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

class StoriesSection extends StatelessWidget {
  const StoriesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Consumer<StoryViewModel>(
      builder: (context, storyVm, child) {
        final followingStories = storyVm.followingStories;
        final myStory = storyVm.myStory;
        final allGroups = storyVm.allGroups;

        return Container(
          height: 112,
          padding: const EdgeInsets.only(top: 12, bottom: 10),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(bottom: BorderSide(color: colors.dividerSubtle)),
          ),
          child: storyVm.isLoading && allGroups.isEmpty
              ? const _StoriesShimmerRow()
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  scrollDirection: Axis.horizontal,
                  itemCount: followingStories.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(width: 13),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return _YourStory(myStory: myStory, allGroups: allGroups);
                    }

                    final group = followingStories[index - 1];
                    final groupIndexInAll = allGroups.indexOf(group);

                    return _StoryItem(
                      group: group,
                      onTap: () {
                        if (allGroups.isNotEmpty && groupIndexInAll != -1) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StoryViewerView(
                                storyGroups: allGroups,
                                initialGroupIndex: groupIndexInAll,
                              ),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
        );
      },
    );
  }
}

class _YourStory extends StatelessWidget {
  final StoryGroupModel? myStory;
  final List<StoryGroupModel> allGroups;

  const _YourStory({this.myStory, required this.allGroups});

  Future<void> _pickImage(BuildContext context) async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );

    if (image == null) return;

    final file = File(image.path);
    final fileSize = await file.length();

    if (fileSize > 5 * 1024 * 1024) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ukuran gambar maksimal 5MB.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final ext = image.path.split('.').last.toLowerCase();
    const allowedExtensions = ['jpg', 'jpeg', 'png'];
    if (!allowedExtensions.contains(ext)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Format tidak didukung. Gunakan gambar JPG atau PNG.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (!context.mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CreateStoryView(initialImage: file)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final loggedInUser = context.watch<LoginViewModel>().user;
    final hasActiveStories = myStory != null && myStory!.stories.isNotEmpty;

    String avatarUrl = '';
    if (hasActiveStories && myStory!.avatarUrl.isNotEmpty) {
      avatarUrl = myStory!.avatarUrl;
    } else if (loggedInUser != null && loggedInUser.avatar.isNotEmpty) {
      avatarUrl = StoryItemModel.resolveStoryUrl(loggedInUser.avatar);
    }

    return SizedBox(
      width: 54,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              GestureDetector(
                onTap: () {
                  if (hasActiveStories) {
                    final myGroupIndex = allGroups.indexOf(myStory!);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => StoryViewerView(
                          storyGroups: allGroups,
                          initialGroupIndex: myGroupIndex != -1
                              ? myGroupIndex
                              : 0,
                        ),
                      ),
                    );
                  } else {
                    _pickImage(context);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: hasActiveStories
                        ? LinearGradient(
                            colors: [
                              colors.accent,
                              const Color(0xFF9B5DE5),
                              const Color(0xFFFFA45B),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    border: !hasActiveStories
                        ? Border.all(color: colors.border, width: 1.5)
                        : null,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      shape: BoxShape.circle,
                    ),
                    child: CircleAvatar(
                      radius: 21,
                      backgroundColor: colors.avatarBg,
                      backgroundImage: avatarUrl.isNotEmpty
                          ? NetworkImage(avatarUrl)
                          : null,
                      child: avatarUrl.isEmpty
                          ? Icon(
                              Icons.person,
                              color: colors.textSecondary,
                              size: 24,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -1,
                bottom: -1,
                child: GestureDetector(
                  onTap: () => _pickImage(context),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: colors.accentButton,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.surface, width: 2),
                    ),
                    child: const Icon(Icons.add, size: 13, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Your Story',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StoryItem extends StatelessWidget {
  final StoryGroupModel group;
  final VoidCallback onTap;

  const _StoryItem({required this.group, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isUnviewed = !group.allViewed;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 54,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: isUnviewed
                    ? LinearGradient(
                        colors: [
                          colors.accent,
                          const Color(0xFF9B5DE5),
                          const Color(0xFFFFA45B),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                border: !isUnviewed
                    ? Border.all(color: colors.border, width: 1.5)
                    : null,
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                ),
                child: CircleAvatar(
                  radius: 21,
                  backgroundColor: colors.avatarBg,
                  backgroundImage: group.avatarUrl.isNotEmpty
                      ? NetworkImage(group.avatarUrl)
                      : null,
                  child: group.avatarUrl.isEmpty
                      ? Icon(
                          Icons.person,
                          color: colors.textSecondary,
                          size: 24,
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              group.username.isNotEmpty ? group.username : group.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isUnviewed ? FontWeight.w600 : FontWeight.w500,
                color: isUnviewed ? colors.textPrimary : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoriesShimmerRow extends StatelessWidget {
  const _StoriesShimmerRow();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 5,
        separatorBuilder: (_, _) => const SizedBox(width: 13),
        itemBuilder: (context, index) {
          return const SizedBox(
            width: 54,
            child: Column(
              children: [
                ShimmerBox(width: 50, height: 50, isCircle: true),
                SizedBox(height: 8),
                ShimmerBox(width: 44, height: 10, borderRadius: 4),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HomeFeedSkeleton extends StatelessWidget {
  const _HomeFeedSkeleton();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppShimmer(
      child: Column(
        children: List.generate(2, (index) {
          return Container(
            margin: const EdgeInsets.only(top: 8),
            color: colors.surface,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    children: [
                      ShimmerBox(width: 32, height: 32, isCircle: true),
                      SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShimmerBox(width: 110, height: 11, borderRadius: 5),
                          SizedBox(height: 6),
                          ShimmerBox(width: 72, height: 9, borderRadius: 4),
                        ],
                      ),
                    ],
                  ),
                ),
                AspectRatio(
                  aspectRatio: 1,
                  child: ShimmerBox(
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: 0,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ShimmerBox(width: 22, height: 22, isCircle: true),
                          SizedBox(width: 14),
                          ShimmerBox(width: 22, height: 22, isCircle: true),
                          SizedBox(width: 14),
                          ShimmerBox(width: 22, height: 22, isCircle: true),
                          Spacer(),
                          ShimmerBox(width: 22, height: 22, isCircle: true),
                        ],
                      ),
                      SizedBox(height: 12),
                      ShimmerBox(width: 180, height: 11, borderRadius: 5),
                      SizedBox(height: 7),
                      ShimmerBox(width: 130, height: 10, borderRadius: 5),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}
