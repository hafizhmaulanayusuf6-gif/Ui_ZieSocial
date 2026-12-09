import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/model/explore_model.dart';
import 'package:ziesocial/model/user_profile_model.dart';
import 'package:ziesocial/viewmodel/explore_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/search_viewmodel.dart';
import 'package:ziesocial/views/post_detail_view.dart';
import 'package:ziesocial/views/profile_view.dart';
import 'package:ziesocial/views/reels_view.dart';
import 'package:ziesocial/widget/motion_widgets.dart';

/// Halaman Jelajah (Explore Grid) dan pencarian akun pengguna.
///
/// Saat kolom pencarian kosong, menampilkan grid konten populer (Post & Reels).
/// Saat pengguna mengetik kata kunci, menampilkan daftar hasil pencarian akun.
class SearchView extends StatefulWidget {
  final bool isTab;

  const SearchView({super.key, this.isTab = false});

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _exploreScrollController = ScrollController();
  int _currentUserId = 0;

  @override
  void initState() {
    super.initState();
    _exploreScrollController.addListener(_onExploreScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _currentUserId =
          int.tryParse(context.read<LoginViewModel>().user?.id ?? '') ?? 0;
      context.read<ExploreViewModel>().fetchExplore();
    });
  }

  @override
  void dispose() {
    _exploreScrollController.removeListener(_onExploreScroll);
    _exploreScrollController.dispose();
    _controller.dispose();
    if (!widget.isTab) {
      // Bersihkan state pencarian saat halaman pop ditutup
      context.read<SearchViewModel>().clearSearch();
    }
    super.dispose();
  }

  void _onExploreScroll() {
    if (_exploreScrollController.hasClients &&
        _exploreScrollController.position.pixels >=
            _exploreScrollController.position.maxScrollExtent - 320) {
      context.read<ExploreViewModel>().fetchMoreExplore();
    }
  }

  void _navigateToProfile(UserSummaryModel user) {
    // Reset profil yang mungkin masih tersisa dari navigasi sebelumnya
    context.read<ProfileViewModel>().resetProfile();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProfileView(profileUserId: user.id, username: user.username),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.pageBackground,
      appBar: AppBar(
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
          'Jelajah',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Column(
        children: [
          // ── Search Bar ────────────────────────────────────────────────
          Container(
            color: colors.surface,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: TextField(
              controller: _controller,
              autofocus: false,
              textInputAction: TextInputAction.search,
              style: TextStyle(color: colors.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Cari username atau nama...',
                hintStyle: TextStyle(color: colors.textSecondary, fontSize: 14),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: colors.textSecondary,
                ),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _controller,
                  builder: (_, value, _) {
                    if (value.text.isEmpty) return const SizedBox.shrink();
                    return IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: colors.textSecondary,
                        size: 20,
                      ),
                      onPressed: () {
                        _controller.clear();
                        context.read<SearchViewModel>().onKeywordChanged(
                          '',
                          viewerId: _currentUserId,
                        );
                      },
                    );
                  },
                ),
                filled: true,
                fillColor: colors.surfaceSecondary,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 16,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(color: colors.accent, width: 1.5),
                ),
              ),
              onChanged: (value) {
                context.read<SearchViewModel>().onKeywordChanged(
                  value,
                  viewerId: _currentUserId,
                );
              },
            ),
          ),

          // ── Konten Explore Grid / Hasil Pencarian ─────────────────────
          Expanded(
            child: Consumer<SearchViewModel>(
              builder: (context, vm, _) {
                // Belum ada keyword -> tampilkan IG-style Explore Grid
                if (vm.currentKeyword.isEmpty) {
                  return _buildExploreSection(colors);
                }

                // Loading
                if (vm.isLoading) {
                  return Center(
                    child: CircularProgressIndicator(color: colors.accent),
                  );
                }

                // Error
                if (vm.errorMessage != null) {
                  return _buildErrorState(colors, vm.errorMessage!);
                }

                // Tidak ada hasil
                if (vm.results.isEmpty) {
                  return _buildEmptyState(colors, vm.currentKeyword);
                }

                // Daftar hasil
                return ListView.separated(
                  padding: EdgeInsets.only(
                    top: 8,
                    bottom: widget.isTab ? 92 : 8,
                  ),
                  itemCount: vm.results.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 72,
                    endIndent: 16,
                    color: colors.dividerSubtle,
                  ),
                  itemBuilder: (context, index) {
                    final user = vm.results[index];
                    return _UserResultTile(
                      user: user,
                      onTap: () => _navigateToProfile(user),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Explore Grid (saat belum mengetik keyword) ──────────────────────
  Widget _buildExploreSection(AppColorPalette colors) {
    return Consumer<ExploreViewModel>(
      builder: (context, exploreVm, _) {
        return Column(
          children: [
            _buildExploreFilterChips(colors, exploreVm),
            Expanded(child: _buildExploreBody(colors, exploreVm)),
          ],
        );
      },
    );
  }

  Widget _buildExploreFilterChips(
    AppColorPalette colors,
    ExploreViewModel exploreVm,
  ) {
    const filters = [
      ('all', 'Semua'),
      ('posts', 'Postingan'),
      ('reels', 'Reels'),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.dividerSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < filters.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _ExploreFilterChip(
                label: filters[i].$2,
                isSelected: exploreVm.filter == filters[i].$1,
                onTap: () => exploreVm.setFilter(filters[i].$1),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildExploreBody(AppColorPalette colors, ExploreViewModel exploreVm) {
    if (exploreVm.isLoading && exploreVm.items.isEmpty) {
      return const _ExploreGridSkeleton();
    }

    if (exploreVm.errorMessage != null && exploreVm.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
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
                'Gagal memuat Jelajah',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                exploreVm.errorMessage!,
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
                onPressed: () => exploreVm.fetchExplore(refresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (exploreVm.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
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
                  Icons.explore_outlined,
                  size: 42,
                  color: colors.accent,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Belum ada konten untuk dijelajahi',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Postingan dan reels terbaru dari pengguna lain akan tampil di sini.',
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
                onPressed: () => exploreVm.fetchExplore(refresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Muat Ulang'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: colors.accent,
      onRefresh: () => exploreVm.fetchExplore(refresh: true),
      child: CustomScrollView(
        controller: _exploreScrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverGrid(
            delegate: SliverChildBuilderDelegate((context, index) {
              final item = exploreVm.items[index];
              return _ExploreGridTile(
                key: ValueKey('explore_${item.uniqueKey}'),
                item: item,
                onTap: () => _openExploreItem(item),
              );
            }, childCount: exploreVm.items.length),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 1.5,
              mainAxisSpacing: 1.5,
              childAspectRatio: 0.78,
            ),
          ),
          if (exploreVm.isLoadingMore)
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
          SliverToBoxAdapter(
            child: SizedBox(
              height:
                  MediaQuery.paddingOf(context).bottom +
                  (widget.isTab ? 92 : 24),
            ),
          ),
        ],
      ),
    );
  }

  void _openExploreItem(ExploreItemModel item) {
    if (item.isPost) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PostDetailView(
            initialPost: item.post!,
            checkProfileDeletion: false,
          ),
        ),
      );
    } else if (item.isReel) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ReelsView(initialReel: item.reel!)),
      );
    }
  }

  // ── Empty state ───────────────────────────────────────────────────────
  Widget _buildEmptyState(AppColorPalette colors, String keyword) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 52,
              color: colors.textSecondary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 12),
            Text(
              'Pengguna tidak ditemukan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Tidak ada pengguna yang cocok\ndengan "$keyword".',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  // ── Error state ───────────────────────────────────────────────────────
  Widget _buildErrorState(AppColorPalette colors, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.wifi_off_rounded,
              size: 52,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            Text(
              'Pencarian gagal',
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
              onPressed: () {
                context.read<SearchViewModel>().onKeywordChanged(
                  _controller.text,
                  viewerId: _currentUserId,
                );
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Cari Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
/// Tile satu baris hasil pencarian: avatar, nama, dan username.
// ─────────────────────────────────────────────────────────────────────────────
class _UserResultTile extends StatelessWidget {
  final UserSummaryModel user;
  final VoidCallback onTap;

  const _UserResultTile({required this.user, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Avatar dengan fallback ikon person
            CircleAvatar(
              radius: 24,
              backgroundColor: colors.avatarBg,
              backgroundImage: user.avatarUrl.isNotEmpty
                  ? NetworkImage(user.avatarUrl)
                  : null,
              child: user.avatarUrl.isEmpty
                  ? Icon(
                      Icons.person_rounded,
                      size: 26,
                      color: colors.textSecondary,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            // Nama dan username
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name.isNotEmpty ? user.name : user.username,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${user.username}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: colors.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExploreFilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _ExploreFilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? colors.accentButton : colors.surfaceSecondary,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? colors.accentButton : colors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? Colors.white : colors.textBody,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExploreGridTile extends StatelessWidget {
  final ExploreItemModel item;
  final VoidCallback onTap;

  const _ExploreGridTile({super.key, required this.item, required this.onTap});

  String _formatCompactViews(int n) {
    if (n >= 1000000) {
      return '${(n / 1000000).toStringAsFixed(1).replaceAll('.0', '')}jt';
    }
    if (n >= 1000) {
      return '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '')}rb';
    }
    return '$n';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final thumbUrl = item.thumbnailUrl ?? '';
    final isReel = item.isReel;

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          color: isReel ? const Color(0xFF1A1F2C) : colors.surfaceSecondary,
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
              if (isReel) ...[
                const Positioned(
                  top: 6,
                  right: 6,
                  child: Icon(
                    Icons.smart_display_rounded,
                    color: Colors.white,
                    size: 16,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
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
                        Icons.visibility_outlined,
                        color: Colors.white,
                        size: 13,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          _formatCompactViews(item.viewsCount),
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

class _ExploreGridSkeleton extends StatelessWidget {
  const _ExploreGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 1.5,
          mainAxisSpacing: 1.5,
          childAspectRatio: 0.78,
        ),
        itemCount: 15,
        itemBuilder: (_, _) => const ShimmerBox(
          width: double.infinity,
          height: double.infinity,
          borderRadius: 0,
        ),
      ),
    );
  }
}
