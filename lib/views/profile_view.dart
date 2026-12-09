import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/model/liked_item_model.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/reel_model.dart';
import 'package:ziesocial/model/user_profile_model.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/explore_viewmodel.dart';
import 'package:ziesocial/viewmodel/liked_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/notification_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';
import 'package:ziesocial/viewmodel/theme_viewmodel.dart';
import 'package:ziesocial/views/chat_detail_view.dart';
import 'package:ziesocial/views/edit_profile_view.dart';
import 'package:ziesocial/views/follow_list_view.dart';
import 'package:ziesocial/views/login_view.dart';
import 'package:ziesocial/views/post_detail_view.dart';
import 'package:ziesocial/views/reels_view.dart';
import 'package:ziesocial/widget/motion_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
/// Halaman profil yang dapat menampilkan profil sendiri maupun profil orang lain.
///
/// Jika [profileUserId] atau [userId] adalah null, maka menampilkan profil milik pengguna
/// yang sedang login.
// ─────────────────────────────────────────────────────────────────────────────
class ProfileView extends StatefulWidget {
  final int? profileUserId;
  final String? username;
  final bool isTab;

  const ProfileView({
    super.key,
    int? userId,
    int? profileUserId,
    this.username,
    this.isTab = false,
  }) : profileUserId = profileUserId ?? userId;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  final ScrollController _scrollController = ScrollController();
  final List<GlobalKey> _tabKeys = List.generate(5, (_) => GlobalKey());
  int _currentUserId = 0;
  int _targetProfileId = 0;
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_isOwnProfile &&
        _selectedTabIndex == 3 &&
        _scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 320) {
      context.read<LikedViewModel>().fetchMoreLiked();
    }
  }

  Future<void> _init() async {
    if (!mounted) return;
    _currentUserId =
        int.tryParse(context.read<LoginViewModel>().user?.id ?? '') ?? 0;
    _targetProfileId = widget.isTab
        ? _currentUserId
        : (widget.profileUserId ?? _currentUserId);

    if (_targetProfileId < 1) return;

    final profileVm = context.read<ProfileViewModel>();

    if (widget.isTab) {
      if (profileVm.ownProfile == null ||
          profileVm.ownProfile!.id != _currentUserId) {
        await _loadAll();
      }
      return;
    }

    // Reset agar tidak tampil profil lama pada halaman push
    profileVm.resetProfile();

    await _loadAll();
  }

  Future<void> _loadAll() async {
    if (!mounted) return;
    final profileVm = context.read<ProfileViewModel>();
    if (widget.isTab) {
      await profileVm.fetchOwnProfile(userId: _currentUserId);
    } else {
      await profileVm.fetchProfile(
        profileId: _targetProfileId,
        viewerId: _currentUserId,
      );
    }
  }

  Future<void> _handleRefresh() async {
    if (_isOwnProfile && _selectedTabIndex == 3) {
      await Future.wait([
        _loadAll(),
        context.read<LikedViewModel>().fetchLiked(refresh: true),
      ]);
      return;
    }
    if (_isOwnProfile && _selectedTabIndex == 4 && _currentUserId > 0) {
      await Future.wait([
        _loadAll(),
        context.read<PostViewModel>().fetchSavedPosts(userId: _currentUserId),
      ]);
      return;
    }
    await _loadAll();
  }

  Future<void> _logout() async {
    final navigator = Navigator.of(context);
    final notificationVm = context.read<NotificationViewModel>();
    final reelVm = context.read<ReelViewModel>();
    final callVm = context.read<CallViewModel>();
    final exploreVm = context.read<ExploreViewModel>();
    final likedVm = context.read<LikedViewModel>();
    context.read<ProfileViewModel>().clearAll();
    context.read<ChatViewModel>().clear();
    context.read<PostViewModel>().clear();
    await context.read<LoginViewModel>().logout(
      notificationViewModel: notificationVm,
      reelViewModel: reelVm,
      callViewModel: callVm,
      exploreViewModel: exploreVm,
      likedViewModel: likedVm,
    );
    if (!mounted) return;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginView()),
      (route) => false,
    );
  }

  void _openPostDetail(
    PostModel post, {
    String? heroTag,
    bool checkProfileDeletion = true,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PostDetailView(
          initialPost: post,
          isFromOwnProfileTab: widget.isTab,
          checkProfileDeletion: checkProfileDeletion,
          heroTag: heroTag,
        ),
      ),
    );
  }

  void _openReel(ReelModel reel) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReelsView(initialReel: reel)),
    );
  }

  Future<void> _openEditProfile(UserProfileModel profile) async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileView(initialProfile: profile),
      ),
    );
    if (updated == true && mounted) {
      await _loadAll();
    }
  }

  bool get _isOwnProfile => widget.isTab || _targetProfileId == _currentUserId;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.pageBackground,
      appBar: _buildAppBar(colors),
      body: Consumer<ProfileViewModel>(
        builder: (context, vm, _) {
          final isLoading = widget.isTab
              ? vm.isLoadingOwnProfile
              : vm.isLoading;
          final errorMessage = widget.isTab
              ? vm.ownProfileError
              : vm.errorMessage;
          final profile = widget.isTab ? vm.ownProfile : vm.profile;

          if (isLoading && profile == null) {
            return const _ProfileSkeleton();
          }

          if (errorMessage != null && profile == null) {
            return _buildError(colors, errorMessage);
          }

          if (profile == null) {
            return Center(
              child: Text(
                'Profil tidak tersedia.',
                style: TextStyle(color: colors.textSecondary),
              ),
            );
          }

          return RefreshIndicator(
            color: colors.accent,
            onRefresh: _handleRefresh,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _buildProfileHeader(context, colors, profile),
                ),
                SliverToBoxAdapter(child: _buildContentTabBar(colors)),
                ..._buildActiveTabSlivers(colors, profile),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: widget.isTab
                        ? MediaQuery.paddingOf(context).bottom + 92
                        : 32,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showThemePickerSheet(BuildContext context) async {
    final colors = AppColors.of(context);
    final themeVm = context.read<ThemeViewModel>();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final sheetColors = AppColors.of(sheetContext);
        final currentMode = sheetContext.watch<ThemeViewModel>().themeMode;

        Widget buildOption({
          required ThemeMode mode,
          required IconData icon,
          required String title,
          required String subtitle,
        }) {
          final isSelected = currentMode == mode;
          return ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            tileColor: isSelected
                ? sheetColors.accent.withValues(alpha: 0.1)
                : null,
            leading: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: sheetColors.accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: sheetColors.accent, size: 20),
            ),
            title: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: sheetColors.textPrimary,
              ),
            ),
            subtitle: Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: sheetColors.textSecondary),
            ),
            trailing: isSelected
                ? Icon(
                    Icons.check_circle_rounded,
                    color: sheetColors.accent,
                    size: 22,
                  )
                : null,
            onTap: () async {
              await themeVm.setThemeMode(mode);
              if (sheetContext.mounted) {
                Navigator.pop(sheetContext);
              }
            },
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sheetColors.handleBar,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Tema Tampilan',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: sheetColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                buildOption(
                  mode: ThemeMode.light,
                  icon: Icons.light_mode_outlined,
                  title: 'Terang',
                  subtitle: 'Selalu gunakan tampilan terang',
                ),
                const SizedBox(height: 4),
                buildOption(
                  mode: ThemeMode.dark,
                  icon: Icons.dark_mode_outlined,
                  title: 'Gelap',
                  subtitle: 'Nyaman di lingkungan minim cahaya',
                ),
                const SizedBox(height: 4),
                buildOption(
                  mode: ThemeMode.system,
                  icon: Icons.brightness_auto_outlined,
                  title: 'Ikuti Sistem',
                  subtitle: 'Menyesuaikan pengaturan perangkat',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(AppColorPalette colors) {
    final loginUser = context.watch<LoginViewModel>().user;
    final profileVm = context.watch<ProfileViewModel>();
    final themeVm = context.watch<ThemeViewModel>();
    final profileUser = widget.isTab ? profileVm.ownProfile : profileVm.profile;
    final title = _isOwnProfile
        ? (loginUser?.username.isNotEmpty == true
              ? loginUser!.username
              : 'Profil')
        : (widget.username?.isNotEmpty == true
              ? widget.username!
              : (profileUser?.username.isNotEmpty == true
                    ? profileUser!.username
                    : 'Profil'));

    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0.5,
      automaticallyImplyLeading: !widget.isTab,
      leading: widget.isTab
          ? null
          : IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: colors.textPrimary,
                size: 20,
              ),
              onPressed: () => Navigator.pop(context),
            ),
      title: Text(
        title,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      actions: [
        if (_isOwnProfile) ...[
          IconButton(
            tooltip: 'Tema tampilan (${themeVm.modeLabel})',
            icon: Icon(themeVm.modeIcon, color: colors.textPrimary),
            onPressed: () => _showThemePickerSheet(context),
          ),
          PopupMenuButton<String>(
            tooltip: 'Menu akun',
            icon: Icon(Icons.more_vert_rounded, color: colors.textBody),
            onSelected: (val) {
              if (val == 'logout') _logout();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(
                      Icons.logout_rounded,
                      size: 20,
                      color: Colors.redAccent,
                    ),
                    SizedBox(width: 10),
                    Text('Keluar'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  // ─── Header kartu profil ─────────────────────────────────────────────
  Widget _buildProfileHeader(
    BuildContext context,
    AppColorPalette colors,
    UserProfileModel profile,
  ) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        children: [
          // Avatar
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: profile.isFollowing || _isOwnProfile
                  ? LinearGradient(
                      colors: [colors.accent, const Color(0xFF9B5DE5)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              border: (!profile.isFollowing && !_isOwnProfile)
                  ? Border.all(color: colors.border, width: 2)
                  : null,
            ),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
              ),
              child: CircleAvatar(
                radius: 44,
                backgroundColor: colors.avatarBg,
                backgroundImage: profile.avatarUrl.isNotEmpty
                    ? NetworkImage(profile.avatarUrl)
                    : null,
                child: profile.avatarUrl.isEmpty
                    ? Icon(Icons.person, size: 40, color: colors.textSecondary)
                    : null,
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Nama & username
          Text(
            profile.name.isNotEmpty ? profile.name : profile.username,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '@${profile.username}',
            style: TextStyle(
              fontSize: 13.5,
              color: colors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),

          // Bio
          if (profile.bio.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              profile.bio,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: colors.textBody,
                height: 1.4,
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Statistik: Posts · Followers · Following
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _StatItem(
                label: 'Postingan',
                count: profile.postsCount,
                onTap: null,
              ),
              _Divider(),
              _StatItem(
                label: 'Followers',
                count: profile.followersCount,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FollowListView(
                      profileUserId: profile.id,
                      type: 'followers',
                      title: 'Followers',
                    ),
                  ),
                ),
              ),
              _Divider(),
              _StatItem(
                label: 'Following',
                count: profile.followingCount,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FollowListView(
                      profileUserId: profile.id,
                      type: 'following',
                      title: 'Following',
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          if (_isOwnProfile)
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: colors.surfaceSecondary,
                  foregroundColor: colors.textPrimary,
                  side: BorderSide(color: colors.border, width: 1.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _openEditProfile(profile),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text(
                  'Edit Profil',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: _FollowButton(
                    profile: profile,
                    currentUserId: _currentUserId,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MessageButton(
                    profile: profile,
                    currentUserId: _currentUserId,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  void _selectTab(int index) {
    if (_selectedTabIndex != index) {
      setState(() => _selectedTabIndex = index);
    }

    if (_isOwnProfile) {
      if (index == 3) {
        final likedVm = context.read<LikedViewModel>();
        if (!likedVm.hasLoadedOnce && !likedVm.isLoading) {
          likedVm.fetchLiked();
        }
      } else if (index == 4 && _currentUserId > 0) {
        final postVm = context.read<PostViewModel>();
        if (!postVm.hasLoadedSavedOnce && !postVm.isLoadingSaved) {
          postVm.fetchSavedPosts(userId: _currentUserId);
        }
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        final tabContext = _tabKeys[index].currentContext;
        if (mounted && tabContext != null) {
          Scrollable.ensureVisible(
            tabContext,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: 0.5,
          );
        }
      });
    }
  }

  Widget _buildContentTabBar(AppColorPalette colors) {
    final effectiveTab = (!_isOwnProfile && _selectedTabIndex >= 3)
        ? 0
        : _selectedTabIndex;

    Widget buildTabItem({
      required int index,
      required IconData icon,
      required String label,
      required bool scrollable,
    }) {
      final isSelected = effectiveTab == index;
      final fgColor = isSelected ? colors.accent : colors.textSecondary;

      final tabContent = SizedBox(
        key: scrollable ? _tabKeys[index] : null,
        height: 48,
        child: InkWell(
          onTap: () => _selectTab(index),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: scrollable ? 14 : 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 18, color: fgColor),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.visible,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: fgColor,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 2.5,
                  width: scrollable ? 52 : double.infinity,
                  decoration: BoxDecoration(
                    color: isSelected ? colors.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      return scrollable ? tabContent : Expanded(child: tabContent);
    }

    if (!_isOwnProfile) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(bottom: BorderSide(color: colors.dividerSubtle)),
        ),
        child: Row(
          children: [
            buildTabItem(
              index: 0,
              icon: Icons.grid_on_rounded,
              label: 'Postingan',
              scrollable: false,
            ),
            buildTabItem(
              index: 1,
              icon: Icons.smart_display_outlined,
              label: 'Reels',
              scrollable: false,
            ),
            buildTabItem(
              index: 2,
              icon: Icons.repeat_rounded,
              label: 'Repost',
              scrollable: false,
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.dividerSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            buildTabItem(
              index: 0,
              icon: Icons.grid_on_rounded,
              label: 'Postingan',
              scrollable: true,
            ),
            buildTabItem(
              index: 1,
              icon: Icons.smart_display_outlined,
              label: 'Reels',
              scrollable: true,
            ),
            buildTabItem(
              index: 2,
              icon: Icons.repeat_rounded,
              label: 'Repost',
              scrollable: true,
            ),
            buildTabItem(
              index: 3,
              icon: effectiveTab == 3
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              label: 'Disukai',
              scrollable: true,
            ),
            buildTabItem(
              index: 4,
              icon: effectiveTab == 4
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              label: 'Disimpan',
              scrollable: true,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildActiveTabSlivers(
    AppColorPalette colors,
    UserProfileModel profile,
  ) {
    final effectiveTab = (!_isOwnProfile && _selectedTabIndex >= 3)
        ? 0
        : _selectedTabIndex;

    if (effectiveTab == 4 && _isOwnProfile) {
      return [
        Consumer<PostViewModel>(
          builder: (context, postVm, _) {
            return SliverMainAxisGroup(
              slivers: _buildSavedTabSlivers(colors, postVm),
            );
          },
        ),
      ];
    }

    if (effectiveTab == 3 && _isOwnProfile) {
      return [
        Consumer<LikedViewModel>(
          builder: (context, likedVm, _) {
            return SliverMainAxisGroup(
              slivers: _buildLikedTabSlivers(colors, likedVm),
            );
          },
        ),
      ];
    }

    if (effectiveTab == 1) {
      if (profile.reels.isEmpty) {
        return [
          SliverToBoxAdapter(
            child: _buildEmptyTabState(
              colors,
              icon: Icons.smart_display_outlined,
              title: 'Belum ada reels',
              subtitle: _isOwnProfile
                  ? 'Unggah video singkat pertama Anda agar tampil di sini.'
                  : 'Pengguna ini belum mengunggah reels.',
            ),
          ),
        ];
      }
      return [
        SliverGrid(
          delegate: SliverChildBuilderDelegate((context, index) {
            final reel = profile.reels[index];
            return _ProfileReelGridItem(
              key: ValueKey('profile_reel_${reel.id}'),
              reel: reel,
              onTap: () => _openReel(reel),
            );
          }, childCount: profile.reels.length),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 2,
            mainAxisSpacing: 2,
            childAspectRatio: 0.72,
          ),
        ),
      ];
    }

    if (effectiveTab == 2) {
      if (profile.reposts.isEmpty) {
        return [
          SliverToBoxAdapter(
            child: _buildEmptyTabState(
              colors,
              icon: Icons.repeat_rounded,
              title: 'Belum ada repost',
              subtitle: _isOwnProfile
                  ? 'Postingan atau reels yang Anda repost akan tampil di sini.'
                  : 'Pengguna ini belum merepost konten apa pun.',
            ),
          ),
        ];
      }
      return [
        SliverGrid(
          delegate: SliverChildBuilderDelegate((context, index) {
            final item = profile.reposts[index];
            return _ProfileRepostGridItem(
              key: ValueKey(
                'profile_repost_${item.targetType}_${item.post?.id ?? item.reel?.id ?? index}',
              ),
              item: item,
              onTap: () {
                if (item.isPost) {
                  _openPostDetail(item.post!, checkProfileDeletion: false);
                } else if (item.isReel) {
                  _openReel(item.reel!);
                }
              },
            );
          }, childCount: profile.reposts.length),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 2,
            mainAxisSpacing: 2,
            childAspectRatio: 0.85,
          ),
        ),
      ];
    }

    if (profile.posts.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _buildEmptyTabState(
            colors,
            icon: Icons.camera_alt_outlined,
            title: 'Belum ada postingan',
            subtitle: _isOwnProfile
                ? 'Bagikan foto pertama Anda agar tampil di profil.'
                : 'Pengguna ini belum membagikan postingan.',
          ),
        ),
      ];
    }

    return [
      SliverGrid(
        delegate: SliverChildBuilderDelegate((context, index) {
          final post = profile.posts[index];
          final heroTag =
              '${widget.isTab ? 'profile_tab' : 'profile_push_$_targetProfileId'}_post_${post.id}';
          return _ProfilePostGridItem(
            key: ValueKey('profile_grid_${post.id}'),
            post: post,
            heroTag: heroTag,
            onTap: () => _openPostDetail(post, heroTag: heroTag),
          );
        }, childCount: profile.posts.length),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 2,
          mainAxisSpacing: 2,
          childAspectRatio: 1,
        ),
      ),
    ];
  }

  List<Widget> _buildLikedTabSlivers(
    AppColorPalette colors,
    LikedViewModel likedVm,
  ) {
    final slivers = <Widget>[
      SliverToBoxAdapter(child: _buildLikedFilterBar(colors, likedVm)),
    ];

    if (likedVm.isLoading && likedVm.items.isEmpty) {
      slivers.add(const SliverToBoxAdapter(child: _LikedGridSkeleton()));
      return slivers;
    }

    if (likedVm.errorMessage != null && likedVm.items.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 44,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 12),
                Text(
                  'Gagal memuat konten disukai',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  likedVm.errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accentButton,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => likedVm.fetchLiked(refresh: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      );
      return slivers;
    }

    if (likedVm.items.isEmpty) {
      final emptyTitle = switch (likedVm.filter) {
        'posts' => 'Belum ada postingan yang disukai',
        'reels' => 'Belum ada reels yang disukai',
        _ => 'Belum ada konten yang disukai',
      };
      final emptySubtitle = likedVm.filter == 'all'
          ? 'Postingan dan reels yang Anda sukai akan muncul di sini.'
          : 'Ubah filter atau sukai konten untuk melihatnya di sini.';

      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.favorite_border_rounded,
                    size: 40,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  emptyTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  emptySubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.accent,
                    side: BorderSide(color: colors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => likedVm.filter != 'all'
                      ? likedVm.setFilter('all')
                      : likedVm.fetchLiked(refresh: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    likedVm.filter != 'all'
                        ? 'Tampilkan Semua'
                        : 'Muat Ulang',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return slivers;
    }

    slivers.add(
      SliverGrid(
        delegate: SliverChildBuilderDelegate((context, index) {
          final item = likedVm.items[index];
          return _ProfileLikedGridItem(
            key: ValueKey('profile_liked_${item.uniqueKey}'),
            item: item,
            onTap: () {
              if (item.isPost) {
                _openPostDetail(item.post!, checkProfileDeletion: false);
              } else if (item.isReel) {
                _openReel(item.reel!);
              }
            },
          );
        }, childCount: likedVm.items.length),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 1.5,
          mainAxisSpacing: 1.5,
          childAspectRatio: 1.0,
        ),
      ),
    );

    if (likedVm.isLoadingMore) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: colors.accent,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return slivers;
  }

  List<Widget> _buildSavedTabSlivers(
    AppColorPalette colors,
    PostViewModel postVm,
  ) {
    if (postVm.isLoadingSaved && postVm.savedPosts.isEmpty) {
      return const [SliverToBoxAdapter(child: _LikedGridSkeleton())];
    }

    if (postVm.savedErrorMessage != null && postVm.savedPosts.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 44,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 12),
                Text(
                  'Gagal memuat postingan tersimpan',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  postVm.savedErrorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accentButton,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    if (_currentUserId > 0) {
                      postVm.fetchSavedPosts(userId: _currentUserId);
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    if (postVm.savedPosts.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.bookmark_border_rounded,
                    size: 40,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Belum ada postingan yang disimpan',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ketuk ikon simpan pada postingan yang ingin Anda lihat kembali di sini.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.accent,
                    side: BorderSide(color: colors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    if (_currentUserId > 0) {
                      postVm.fetchSavedPosts(userId: _currentUserId);
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Muat Ulang'),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    return [
      SliverGrid(
        delegate: SliverChildBuilderDelegate((context, index) {
          final post = postVm.savedPosts[index];
          return _ProfileSavedGridItem(
            key: ValueKey('profile_saved_${post.id}'),
            post: post,
            onTap: () => _openPostDetail(post, checkProfileDeletion: false),
          );
        }, childCount: postVm.savedPosts.length),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 1.5,
          mainAxisSpacing: 1.5,
          childAspectRatio: 1.0,
        ),
      ),
    ];
  }

  Widget _buildLikedFilterBar(
    AppColorPalette colors,
    LikedViewModel likedVm,
  ) {
    final sortLabel = likedVm.sort == 'oldest' ? 'Terlama' : 'Terbaru';
    const filters = [
      ('all', 'Semua'),
      ('posts', 'Postingan'),
      ('reels', 'Reels'),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.dividerSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            _LikedFilterChip(
              label: sortLabel,
              isSelected: true,
              useSoftActiveStyle: true,
              trailingIcon: Icons.keyboard_arrow_down_rounded,
              onTap: () => _showLikedSortSheet(likedVm),
            ),
            const SizedBox(width: 8),
            for (var i = 0; i < filters.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _LikedFilterChip(
                label: filters[i].$2,
                isSelected: likedVm.filter == filters[i].$1,
                onTap: () => likedVm.setFilter(filters[i].$1),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showLikedSortSheet(LikedViewModel likedVm) async {
    final colors = AppColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final sheetColors = AppColors.of(sheetContext);
        Widget buildSortOption({
          required String value,
          required String title,
          required IconData icon,
        }) {
          final isSelected = likedVm.sort == value;
          return ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            tileColor: isSelected
                ? sheetColors.accent.withValues(alpha: 0.1)
                : null,
            leading: Icon(icon, color: sheetColors.accent, size: 22),
            title: Text(
              title,
              style: TextStyle(
                color: sheetColors.textPrimary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 14.5,
              ),
            ),
            trailing: isSelected
                ? Icon(
                    Icons.check_circle_rounded,
                    color: sheetColors.accent,
                    size: 20,
                  )
                : null,
            onTap: () {
              Navigator.pop(sheetContext);
              likedVm.setSort(value);
            },
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sheetColors.handleBar,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Urutkan Konten Disukai',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: sheetColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                buildSortOption(
                  value: 'latest',
                  title: 'Paling baru ke paling lama',
                  icon: Icons.south_rounded,
                ),
                const SizedBox(height: 4),
                buildSortOption(
                  value: 'oldest',
                  title: 'Paling lama ke paling baru',
                  icon: Icons.north_rounded,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyTabState(
    AppColorPalette colors, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 40, color: colors.accent),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  // ─── Error state ──────────────────────────────────────────────────────
  Widget _buildError(AppColorPalette colors, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 52,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            Text(
              'Gagal memuat profil',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colors.textSecondary),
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
              onPressed: _loadAll,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
/// Widget item statistik (Postingan / Followers / Following).
// ─────────────────────────────────────────────────────────────────────────────
class _StatItem extends StatelessWidget {
  final String label;
  final int count;
  final VoidCallback? onTap;

  const _StatItem({required this.label, required this.count, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _formatCount(count),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: onTap != null ? colors.accent : colors.textSecondary,
              fontWeight: onTap != null ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }

  String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(height: 36, width: 1, color: colors.border);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
/// Tombol Follow / Mengikuti dengan animasi.
// ─────────────────────────────────────────────────────────────────────────────
class _FollowButton extends StatelessWidget {
  final UserProfileModel profile;
  final int currentUserId;

  const _FollowButton({required this.profile, required this.currentUserId});

  Future<void> _toggle(BuildContext context) async {
    final success = await context.read<ProfileViewModel>().toggleFollow(
      followerId: currentUserId,
      followingId: profile.id,
    );

    if (!context.mounted) return;

    if (!success) {
      final err = context.read<ProfileViewModel>().errorMessage ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err.isEmpty ? 'Gagal memperbarui status mengikuti.' : err,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Consumer<ProfileViewModel>(
      builder: (context, vm, _) {
        final isFollowing = vm.profile?.isFollowing ?? profile.isFollowing;
        final isLoading = vm.isTogglingFollow;

        return SizedBox(
          width: double.infinity,
          height: 44,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            decoration: BoxDecoration(
              color: isFollowing
                  ? colors.surfaceSecondary
                  : colors.accentButton,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isFollowing ? colors.border : colors.accentButton,
                width: 1.5,
              ),
              boxShadow: isFollowing
                  ? null
                  : [
                      BoxShadow(
                        color: colors.accentButton.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: isLoading ? null : () => _toggle(context),
                child: Center(
                  child: isLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isFollowing ? colors.accent : Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isFollowing
                                  ? Icons.check_rounded
                                  : Icons.person_add_alt_1_rounded,
                              size: 18,
                              color: isFollowing
                                  ? colors.textPrimary
                                  : Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isFollowing ? 'Mengikuti' : 'Ikuti',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: isFollowing
                                    ? colors.textPrimary
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MessageButton extends StatefulWidget {
  final UserProfileModel profile;
  final int currentUserId;

  const _MessageButton({required this.profile, required this.currentUserId});

  @override
  State<_MessageButton> createState() => _MessageButtonState();
}

class _MessageButtonState extends State<_MessageButton> {
  bool _isLoading = false;

  Future<void> _openChat() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    final chatVm = context.read<ChatViewModel>();
    final conversation = await chatVm.getOrCreateConversation(
      userId: widget.currentUserId,
      targetUserId: widget.profile.id,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (conversation != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatDetailView(
            conversationId: conversation.conversationId,
            peer: conversation.peer,
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal membuka percakapan.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: colors.border, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: colors.surfaceSecondary,
          foregroundColor: colors.textPrimary,
        ),
        onPressed: _isLoading ? null : _openChat,
        icon: _isLoading
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.accent,
                ),
              )
            : const Icon(Icons.chat_bubble_outline_rounded, size: 18),
        label: const Text(
          'Pesan',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
    );
  }
}

class _ProfilePostGridItem extends StatelessWidget {
  final PostModel post;
  final String? heroTag;
  final VoidCallback onTap;

  const _ProfilePostGridItem({
    super.key,
    required this.post,
    this.heroTag,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget buildGridImage() {
      final image = Image.network(
        post.imageUrl,
        cacheWidth: 400,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        frameBuilder: smoothImageFrameBuilder,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return ColoredBox(color: colors.avatarBg);
        },
        errorBuilder: (_, _, _) => Center(
          child: Icon(
            Icons.image_not_supported_outlined,
            size: 26,
            color: colors.textSecondary,
          ),
        ),
      );
      if (heroTag == null) return image;
      return Hero(tag: heroTag!, child: image);
    }

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: ColoredBox(
          color: colors.avatarBg,
          child: post.imageUrl.isEmpty
              ? Center(
                  child: Icon(
                    Icons.image_not_supported_outlined,
                    size: 26,
                    color: colors.textSecondary,
                  ),
                )
              : buildGridImage(),
        ),
      ),
    );
  }
}

String _formatCompactViews(int n) {
  if (n >= 1000000) {
    return '${(n / 1000000).toStringAsFixed(1).replaceAll('.0', '')}jt';
  }
  if (n >= 1000) {
    return '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '')}rb';
  }
  return '$n';
}

class _ProfileReelGridItem extends StatelessWidget {
  final ReelModel reel;
  final VoidCallback onTap;

  const _ProfileReelGridItem({
    super.key,
    required this.reel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          color: const Color(0xFF1A1F2C),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (reel.thumbnailUrl.isNotEmpty)
                Image.network(
                  reel.thumbnailUrl,
                  cacheWidth: 360,
                  fit: BoxFit.cover,
                  frameBuilder: smoothImageFrameBuilder,
                  errorBuilder: (_, _, _) => const Center(
                    child: Icon(
                      Icons.play_circle_outline_rounded,
                      color: Colors.white54,
                      size: 32,
                    ),
                  ),
                )
              else
                const Center(
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    color: Colors.white54,
                    size: 32,
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.65),
                      ],
                      stops: const [0.55, 1.0],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 6,
                bottom: 6,
                right: 6,
                child: Row(
                  children: [
                    const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 15,
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        _formatCompactViews(reel.viewsCount),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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
}

class _ProfileRepostGridItem extends StatelessWidget {
  final RepostItemModel item;
  final VoidCallback onTap;

  const _ProfileRepostGridItem({
    super.key,
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final imageUrl = item.isPost
        ? item.post!.imageUrl
        : (item.isReel ? item.reel!.thumbnailUrl : '');
    final isReel = item.isReel;

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          color: isReel ? const Color(0xFF1A1F2C) : colors.avatarBg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (imageUrl.isNotEmpty)
                Image.network(
                  imageUrl,
                  cacheWidth: 360,
                  fit: BoxFit.cover,
                  frameBuilder: smoothImageFrameBuilder,
                  errorBuilder: (_, _, _) => Center(
                    child: Icon(
                      isReel
                          ? Icons.play_circle_outline_rounded
                          : Icons.image_not_supported_outlined,
                      size: 28,
                      color: isReel ? Colors.white54 : colors.textSecondary,
                    ),
                  ),
                )
              else
                Center(
                  child: Icon(
                    isReel
                        ? Icons.play_circle_outline_rounded
                        : Icons.image_not_supported_outlined,
                    size: 28,
                    color: isReel ? Colors.white54 : colors.textSecondary,
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.58),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.repeat_rounded,
                    size: 13,
                    color: Colors.white,
                  ),
                ),
              ),
              if (isReel) ...[
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.65),
                        ],
                        stops: const [0.55, 1.0],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 6,
                  bottom: 6,
                  right: 6,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 15,
                      ),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Text(
                          _formatCompactViews(item.reel!.viewsCount),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LikedFilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final bool useSoftActiveStyle;
  final IconData? trailingIcon;
  final VoidCallback onTap;

  const _LikedFilterChip({
    required this.label,
    required this.isSelected,
    this.useSoftActiveStyle = false,
    this.trailingIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final bgColor = useSoftActiveStyle
        ? colors.surfaceSecondary
        : (isSelected ? colors.accentButton : colors.surfaceSecondary);
    final textColor = useSoftActiveStyle
        ? colors.textPrimary
        : (isSelected ? Colors.white : colors.textBody);
    final borderColor = useSoftActiveStyle
        ? colors.border
        : (isSelected ? colors.accentButton : colors.border);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: EdgeInsets.only(
            left: 14,
            right: trailingIcon != null ? 10 : 14,
            top: 7,
            bottom: 7,
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: textColor,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 2),
                Icon(trailingIcon, size: 17, color: textColor),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileLikedGridItem extends StatelessWidget {
  final LikedItemModel item;
  final VoidCallback onTap;

  const _ProfileLikedGridItem({
    super.key,
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final thumbUrl = item.thumbnailUrl ?? '';
    final isReel = item.isReel;

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          color: isReel ? const Color(0xFF1A1F2C) : colors.avatarBg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (thumbUrl.isNotEmpty)
                Image.network(
                  thumbUrl,
                  cacheWidth: 360,
                  fit: BoxFit.cover,
                  frameBuilder: smoothImageFrameBuilder,
                  errorBuilder: (_, _, _) => Center(
                    child: Icon(
                      isReel
                          ? Icons.play_circle_outline_rounded
                          : Icons.image_not_supported_outlined,
                      size: 26,
                      color: isReel ? Colors.white54 : colors.textSecondary,
                    ),
                  ),
                )
              else
                Center(
                  child: Icon(
                    isReel
                        ? Icons.play_circle_outline_rounded
                        : Icons.image_not_supported_outlined,
                    size: 26,
                    color: isReel ? Colors.white54 : colors.textSecondary,
                  ),
                ),
              if (isReel)
                const Positioned(
                  top: 6,
                  right: 6,
                  child: Icon(
                    Icons.smart_display_rounded,
                    color: Colors.white,
                    size: 18,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LikedGridSkeleton extends StatelessWidget {
  const _LikedGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 1.5,
          mainAxisSpacing: 1.5,
          childAspectRatio: 1.0,
        ),
        itemCount: 12,
        itemBuilder: (_, _) => const ShimmerBox(
          width: double.infinity,
          height: double.infinity,
          borderRadius: 0,
        ),
      ),
    );
  }
}

class _ProfileSavedGridItem extends StatelessWidget {
  final PostModel post;
  final VoidCallback onTap;

  const _ProfileSavedGridItem({
    super.key,
    required this.post,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          color: colors.avatarBg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (post.imageUrl.isNotEmpty)
                Image.network(
                  post.imageUrl,
                  cacheWidth: 360,
                  fit: BoxFit.cover,
                  frameBuilder: smoothImageFrameBuilder,
                  errorBuilder: (_, _, _) => Center(
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      size: 26,
                      color: colors.textSecondary,
                    ),
                  ),
                )
              else
                Center(
                  child: Icon(
                    Icons.image_not_supported_outlined,
                    size: 26,
                    color: colors.textSecondary,
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.58),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.bookmark_rounded,
                    size: 13,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            Container(
              color: colors.surface,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: const Column(
                children: [
                  ShimmerBox(width: 94, height: 94, isCircle: true),
                  SizedBox(height: 14),
                  ShimmerBox(width: 140, height: 18, borderRadius: 6),
                  SizedBox(height: 8),
                  ShimmerBox(width: 96, height: 12, borderRadius: 5),
                  SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ShimmerBox(width: 64, height: 34, borderRadius: 6),
                      ShimmerBox(width: 64, height: 34, borderRadius: 6),
                      ShimmerBox(width: 64, height: 34, borderRadius: 6),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 2,
                mainAxisSpacing: 2,
                childAspectRatio: 1,
              ),
              itemCount: 9,
              itemBuilder: (_, _) => const ShimmerBox(
                width: double.infinity,
                height: double.infinity,
                borderRadius: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
