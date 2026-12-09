import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/core/pusher_service.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/views/conversations_view.dart';
import 'package:ziesocial/views/create_post_view.dart';
import 'package:ziesocial/views/create_reel_view.dart';
import 'package:ziesocial/views/home_view.dart';
import 'package:ziesocial/views/profile_view.dart';
import 'package:ziesocial/views/reels_view.dart';
import 'package:ziesocial/widget/motion_widgets.dart';

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _currentTabIndex = 0;
  bool _isOpeningCreate = false;
  bool _hasInitializedReelsTab = false;

  // Lazy initialization: hanya Home (index 0) yang dibuat saat startup.
  // Tab Reels (1), Chat (2), dan Profile (3) baru dibuat saat pertama kali dibuka.
  final List<Widget?> _pages = [
    const HomeView(isEmbeddedInShell: true),
    null,
    null,
    null,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final loginVm = context.read<LoginViewModel>();
      final uid = int.tryParse(loginVm.user?.id ?? '');
      if (uid == null || uid < 1) return;

      unawaited(_bootstrapRealtime(uid, loginVm.token));
    });
  }

  Future<void> _bootstrapRealtime(int uid, String? token) async {
    final callVm = context.read<CallViewModel>();
    final chatVm = context.read<ChatViewModel>();
    callVm.bindSignaling(currentUserId: uid);
    chatVm.initRealtime(currentUserId: uid);

    final pusherFuture = PusherService().init(
      currentUserId: uid,
      authToken: token,
    );

    if (chatVm.conversations.isEmpty && !chatVm.isLoadingConversations) {
      await Future.wait([pusherFuture, chatVm.fetchConversations(userId: uid)]);
    } else {
      await pusherFuture;
    }

    if (!mounted || chatVm.conversations.isEmpty) return;
    await PusherService().subscribeToConversations(
      chatVm.conversations.map((c) => c.conversationId).toList(),
    );
  }

  void _selectTab(int tabIndex) {
    if (tabIndex < 0 || tabIndex >= _pages.length) return;
    setState(() {
      if (tabIndex == 1) {
        _hasInitializedReelsTab = true;
      } else if (_pages[tabIndex] == null) {
        switch (tabIndex) {
          case 2:
            _pages[2] = const ConversationsView(isTab: true);
            break;
          case 3:
            _pages[3] = const ProfileView(isTab: true);
            break;
        }
      }
      _currentTabIndex = tabIndex;
    });
  }

  Future<void> _openCreateMenu() async {
    if (_isOpeningCreate) return;
    setState(() => _isOpeningCreate = true);

    final colors = AppColors.of(context);
    try {
      final choice = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: colors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) {
          final sheetColors = AppColors.of(sheetContext);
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
                      'Buat Konten',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: sheetColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: sheetColors.accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.add_photo_alternate_outlined,
                        color: sheetColors.accent,
                      ),
                    ),
                    title: Text(
                      'Buat Postingan',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: sheetColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Bagikan foto atau cerita ke feed',
                      style: TextStyle(color: sheetColors.textSecondary),
                    ),
                    onTap: () => Navigator.pop(sheetContext, 'post'),
                  ),
                  const SizedBox(height: 4),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: sheetColors.accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.movie_creation_outlined,
                        color: sheetColors.accent,
                      ),
                    ),
                    title: Text(
                      'Buat Reel',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: sheetColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Unggah video pendek vertikal',
                      style: TextStyle(color: sheetColors.textSecondary),
                    ),
                    onTap: () => Navigator.pop(sheetContext, 'reel'),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (!mounted || choice == null) return;

      if (choice == 'post') {
        await _openCreatePost();
      } else if (choice == 'reel') {
        await _openCreateReel();
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningCreate = false);
      } else {
        _isOpeningCreate = false;
      }
    }
  }

  Future<void> _openCreatePost() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreatePostView()),
    );

    if (!mounted) return;

    final userId = int.tryParse(context.read<LoginViewModel>().user?.id ?? '');
    if (userId == null || userId < 1) return;

    await context.read<PostViewModel>().fetchPosts(userId: userId);

    if (!mounted) return;
    final profileVm = context.read<ProfileViewModel>();
    if (profileVm.ownProfile != null) {
      await profileVm.fetchOwnProfile(userId: userId, silent: true);
    }
  }

  Future<void> _openCreateReel() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateReelView()),
    );
    if (created == true && mounted) {
      _selectTab(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isReelsTab = _currentTabIndex == 1;

    return PopScope(
      canPop: _currentTabIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentTabIndex != 0) {
          setState(() => _currentTabIndex = 0);
        }
      },
      child: Scaffold(
        backgroundColor: isReelsTab ? const Color(0xFF0A0A0A) : null,
        extendBody: !isReelsTab,
        body: IndexedStack(
          index: _currentTabIndex,
          children: [
            _pages[0] ?? const SizedBox.shrink(),
            if (_hasInitializedReelsTab)
              ReelsView(
                key: const ValueKey('reels_tab'),
                isTab: true,
                isActiveTab: _currentTabIndex == 1 && !_isOpeningCreate,
              )
            else
              const SizedBox.shrink(),
            _pages[2] ?? const SizedBox.shrink(),
            _pages[3] ?? const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: _PersistentCapsuleNavBar(
          currentTabIndex: _currentTabIndex,
          onSelectTab: _selectTab,
          onCreatePost: _openCreateMenu,
        ),
      ),
    );
  }
}

class _PersistentCapsuleNavBar extends StatefulWidget {
  final int currentTabIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onCreatePost;

  const _PersistentCapsuleNavBar({
    required this.currentTabIndex,
    required this.onSelectTab,
    required this.onCreatePost,
  });

  @override
  State<_PersistentCapsuleNavBar> createState() =>
      _PersistentCapsuleNavBarState();
}

class _PersistentCapsuleNavBarState extends State<_PersistentCapsuleNavBar>
    with SingleTickerProviderStateMixin {
  static const double _innerPadX = 14.0;
  static const double _totalHeight = 76.0;
  static const double _bodyTopOffset = 10.0;

  late final AnimationController _notchController;
  final ValueNotifier<double> _notchXNotifier = ValueNotifier<double>(0.0);
  late final ValueNotifier<({int slot, bool isDragging})> _visualSlotNotifier;
  late double _notchSlotPos;
  double _animStartPos = 0.0;
  double _animTargetPos = 0.0;
  double _lastBarWidth = 0.0;

  bool _isDragging = false;
  bool _isCreatePressed = false;
  Timer? _createResetTimer;

  @override
  void initState() {
    super.initState();
    final initialSlot = _slotForTab(widget.currentTabIndex);
    _notchSlotPos = initialSlot.toDouble();
    _animStartPos = _notchSlotPos;
    _animTargetPos = _notchSlotPos;
    _visualSlotNotifier = ValueNotifier<({int slot, bool isDragging})>((
      slot: initialSlot,
      isDragging: false,
    ));
    _notchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..addListener(_onNotchAnimTick);
  }

  @override
  void didUpdateWidget(covariant _PersistentCapsuleNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentTabIndex != widget.currentTabIndex && !_isDragging) {
      final targetSlot = _slotForTab(widget.currentTabIndex);
      _updateVisualSlot(targetSlot, isDragging: false);
      _animateNotchTo(targetSlot.toDouble());
    }
  }

  @override
  void dispose() {
    _createResetTimer?.cancel();
    _notchController.removeListener(_onNotchAnimTick);
    _notchController.dispose();
    _notchXNotifier.dispose();
    _visualSlotNotifier.dispose();
    super.dispose();
  }

  double _centerXForSlot(double slotPos, double width) {
    final usableW = math.max(1.0, width - _innerPadX * 2);
    final slotW = usableW / 5.0;
    return _innerPadX + (slotPos + 0.5) * slotW;
  }

  void _updateVisualSlot(int slot, {required bool isDragging}) {
    final next = (slot: slot, isDragging: isDragging);
    if (_visualSlotNotifier.value != next) {
      _visualSlotNotifier.value = next;
    }
  }

  void _onNotchAnimTick() {
    if (!mounted) return;
    final t = Curves.easeOutCubic.transform(_notchController.value);
    _notchSlotPos = _animStartPos + (_animTargetPos - _animStartPos) * t;
    if (_lastBarWidth > 0) {
      _notchXNotifier.value = _centerXForSlot(_notchSlotPos, _lastBarWidth);
    }
  }

  void _animateNotchTo(
    double targetSlot, {
    Duration duration = const Duration(milliseconds: 320),
  }) {
    _createResetTimer?.cancel();
    _animStartPos = _notchSlotPos;
    _animTargetPos = targetSlot.clamp(0.0, 4.0);
    _notchController.duration = duration;
    _notchController.forward(from: 0.0);
  }

  int _slotForTab(int tabIndex) {
    switch (tabIndex) {
      case 1:
        return 1;
      case 2:
        return 3;
      case 3:
        return 4;
      case 0:
      default:
        return 0;
    }
  }

  int? _tabForSlot(int slotIndex) {
    switch (slotIndex) {
      case 0:
        return 0;
      case 1:
        return 1;
      case 3:
        return 2;
      case 4:
        return 3;
      default:
        return null;
    }
  }

  double _slotPosFromLocalDx(double dx, double width) {
    final usableW = math.max(1.0, width - _innerPadX * 2);
    final slotW = usableW / 5.0;
    final raw = (dx - _innerPadX) / slotW - 0.5;
    return raw.clamp(0.0, 4.0);
  }

  void _handleSlotTap(int slotIndex) {
    final tab = _tabForSlot(slotIndex);
    if (tab != null) {
      _animateNotchTo(slotIndex.toDouble());
      widget.onSelectTab(tab);
    } else {
      // Slot 2 (+): ayunkan notch sebentar lalu kembalikan ke tab aktif
      _animateNotchTo(2.0, duration: const Duration(milliseconds: 160));
      widget.onCreatePost();
      _createResetTimer?.cancel();
      _createResetTimer = Timer(const Duration(milliseconds: 220), () {
        if (!mounted || _isDragging) return;
        _animateNotchTo(_slotForTab(widget.currentTabIndex).toDouble());
      });
    }
  }

  void _handleDragStart(DragStartDetails details, double width) {
    _createResetTimer?.cancel();
    _notchController.stop();
    _lastBarWidth = width;
    final pos = _slotPosFromLocalDx(details.localPosition.dx, width);
    final hovered = pos.round().clamp(0, 4);
    _isDragging = true;
    _notchSlotPos = pos;
    _notchXNotifier.value = _centerXForSlot(pos, width);
    _updateVisualSlot(hovered, isDragging: true);
  }

  void _handleDragUpdate(DragUpdateDetails details, double width) {
    if (!_isDragging) return;
    _lastBarWidth = width;
    final pos = _slotPosFromLocalDx(details.localPosition.dx, width);
    final hovered = pos.round().clamp(0, 4);
    _notchSlotPos = pos;
    _notchXNotifier.value = _centerXForSlot(pos, width);
    _updateVisualSlot(hovered, isDragging: true);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    final targetSlot = _notchSlotPos.round().clamp(0, 4);
    final tab = _tabForSlot(targetSlot);
    _isDragging = false;
    _updateVisualSlot(
      tab != null ? targetSlot : _slotForTab(widget.currentTabIndex),
      isDragging: false,
    );

    if (tab != null) {
      _animateNotchTo(
        targetSlot.toDouble(),
        duration: const Duration(milliseconds: 220),
      );
      widget.onSelectTab(tab);
    } else {
      _animateNotchTo(2.0, duration: const Duration(milliseconds: 140));
      widget.onCreatePost();
      _createResetTimer?.cancel();
      _createResetTimer = Timer(const Duration(milliseconds: 220), () {
        if (!mounted || _isDragging) return;
        _animateNotchTo(_slotForTab(widget.currentTabIndex).toDouble());
      });
    }
  }

  void _handleDragCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    _updateVisualSlot(_slotForTab(widget.currentTabIndex), isDragging: false);
    _animateNotchTo(_slotForTab(widget.currentTabIndex).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final isDarkBar = widget.currentTabIndex == 1;
    final colors = AppColors.of(context);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.14),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: isDarkBar
          ? KeyedSubtree(
              key: const ValueKey('dark_reels_nav'),
              child: _buildDarkReelsNavBar(),
            )
          : KeyedSubtree(
              key: const ValueKey('floating_capsule_nav'),
              child: _buildFloatingCapsuleNavBar(colors),
            ),
    );
  }

  Widget _buildFloatingCapsuleNavBar(AppColorPalette colors) {
    return ColoredBox(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final barWidth = constraints.maxWidth;
              if (_lastBarWidth != barWidth) {
                _lastBarWidth = barWidth;
                if (!_isDragging) {
                  _notchXNotifier.value = _centerXForSlot(
                    _notchSlotPos,
                    barWidth,
                  );
                }
              }

              return GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (d) => _handleDragStart(d, barWidth),
                onHorizontalDragUpdate: (d) => _handleDragUpdate(d, barWidth),
                onHorizontalDragEnd: _handleDragEnd,
                onHorizontalDragCancel: _handleDragCancel,
                child: SizedBox(
                  height: _totalHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _NotchedCapsulePainter(
                              notchXNotifier: _notchXNotifier,
                              topOffset: _bodyTopOffset,
                              fillColor: colors.capsuleBg,
                              borderColor: colors.capsuleBorder,
                              dotColor: colors.accent,
                              shadowColor: colors.isDark
                                  ? const Color(0x88000000)
                                  : const Color(0x280F172A),
                              isDark: colors.isDark,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: _innerPadX,
                        right: _innerPadX,
                        top: _bodyTopOffset,
                        bottom: 0,
                        child:
                            ValueListenableBuilder<
                              ({int slot, bool isDragging})
                            >(
                              valueListenable: _visualSlotNotifier,
                              builder: (_, visual, _) {
                                final activeVisualSlot = visual.slot;
                                return Row(
                                  children: [
                                    _buildNavItem(
                                      colors: colors,
                                      slotIndex: 0,
                                      isHighlighted: activeVisualSlot == 0,
                                      icon: Icons.home_outlined,
                                      label: 'Home',
                                    ),
                                    _buildNavItem(
                                      colors: colors,
                                      slotIndex: 1,
                                      isHighlighted: activeVisualSlot == 1,
                                      icon: Icons.ondemand_video_rounded,
                                      label: 'Reels',
                                    ),
                                    _buildCreatePostButton(
                                      colors,
                                      isHighlighted:
                                          visual.isDragging &&
                                          activeVisualSlot == 2,
                                    ),
                                    _buildNavItem(
                                      colors: colors,
                                      slotIndex: 3,
                                      isHighlighted: activeVisualSlot == 3,
                                      icon: Icons.chat_bubble_outline_rounded,
                                      label: 'Chat',
                                      showChatUnreadBadge: true,
                                    ),
                                    _buildNavItem(
                                      colors: colors,
                                      slotIndex: 4,
                                      isHighlighted: activeVisualSlot == 4,
                                      icon: Icons.person_outline_rounded,
                                      label: 'Profile',
                                    ),
                                  ],
                                );
                              },
                            ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDarkReelsNavBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0A0A0A),
        border: Border(top: BorderSide(color: Colors.white12, width: 0.8)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              _buildDarkNavItem(
                tabIndex: 0,
                icon: Icons.home_outlined,
                label: 'Home',
              ),
              _buildDarkNavItem(
                tabIndex: 1,
                icon: Icons.ondemand_video_rounded,
                label: 'Reels',
              ),
              Expanded(
                child: Center(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (_) {
                      if (!_isCreatePressed) {
                        setState(() => _isCreatePressed = true);
                      }
                    },
                    onTapUp: (_) {
                      if (_isCreatePressed) {
                        setState(() => _isCreatePressed = false);
                      }
                    },
                    onTapCancel: () {
                      if (_isCreatePressed) {
                        setState(() => _isCreatePressed = false);
                      }
                    },
                    onTap: widget.onCreatePost,
                    child: AnimatedScale(
                      scale: _isCreatePressed ? 0.90 : 1.0,
                      duration: const Duration(milliseconds: 110),
                      curve: Curves.easeOut,
                      child: Container(
                        width: 40,
                        height: 32,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.85),
                            width: 1.8,
                          ),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _buildDarkNavItem(
                tabIndex: 2,
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Chat',
                showChatUnreadBadge: true,
              ),
              _buildDarkNavItem(
                tabIndex: 3,
                icon: Icons.person_outline_rounded,
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDarkNavItem({
    required int tabIndex,
    required IconData icon,
    required String label,
    bool showChatUnreadBadge = false,
  }) {
    final isSelected = widget.currentTabIndex == tabIndex;
    final itemColor = isSelected ? Colors.white : Colors.white60;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => widget.onSelectTab(tabIndex),
          splashColor: Colors.white12,
          highlightColor: Colors.transparent,
          child: SizedBox(
            height: 58,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Builder(
                  builder: (_) {
                    final iconWidget = Icon(icon, size: 23, color: itemColor);
                    if (!showChatUnreadBadge) return iconWidget;
                    return Selector<ChatViewModel, int>(
                      selector: (_, vm) => vm.totalUnread,
                      builder: (context, totalUnread, child) {
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            iconWidget,
                            Positioned(
                              right: -8,
                              top: -5,
                              child: AnimatedBadgePop(
                                count: totalUnread,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 15,
                                    minHeight: 15,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.light.accent,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFF0A0A0A),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      totalUnread > 99 ? '99+' : '$totalUnread',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        height: 1.05,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: itemColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required AppColorPalette colors,
    required int slotIndex,
    required bool isHighlighted,
    required IconData icon,
    required String label,
    bool showChatUnreadBadge = false,
  }) {
    final itemColor = isHighlighted ? colors.accent : colors.iconMuted;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _handleSlotTap(slotIndex),
          borderRadius: BorderRadius.circular(20),
          splashColor: colors.accent.withValues(alpha: 0.08),
          highlightColor: Colors.transparent,
          child: SizedBox(
            height: 66,
            child: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: isHighlighted ? 1.12 : 1.0,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    child: TweenAnimationBuilder<Color?>(
                      tween: ColorTween(end: itemColor),
                      duration: const Duration(milliseconds: 180),
                      builder: (context, color, _) {
                        final iconWidget = Icon(
                          icon,
                          size: 22,
                          color: color ?? itemColor,
                        );
                        if (!showChatUnreadBadge) return iconWidget;
                        return Selector<ChatViewModel, int>(
                          selector: (_, vm) => vm.totalUnread,
                          builder: (context, totalUnread, child) {
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                iconWidget,
                                Positioned(
                                  right: -8,
                                  top: -5,
                                  child: AnimatedBadgePop(
                                    count: totalUnread,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1,
                                      ),
                                      constraints: const BoxConstraints(
                                        minWidth: 15,
                                        minHeight: 15,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.accentButton,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: colors.capsuleBg,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          totalUnread > 99
                                              ? '99+'
                                              : '$totalUnread',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                            height: 1.05,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 2),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 180),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: isHighlighted
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: itemColor,
                        ),
                        child: Text(label, maxLines: 1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreatePostButton(
    AppColorPalette colors, {
    bool isHighlighted = false,
  }) {
    final targetScale = _isCreatePressed ? 0.90 : (isHighlighted ? 1.12 : 1.0);
    return Expanded(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) {
              if (!_isCreatePressed) {
                setState(() => _isCreatePressed = true);
              }
            },
            onTapUp: (_) {
              if (_isCreatePressed) {
                setState(() => _isCreatePressed = false);
              }
            },
            onTapCancel: () {
              if (_isCreatePressed) {
                setState(() => _isCreatePressed = false);
              }
            },
            onTap: () => _handleSlotTap(2),
            child: AnimatedScale(
              scale: targetScale,
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.accentButton,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: colors.accentButton.withValues(alpha: 0.34),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotchedCapsulePainter extends CustomPainter {
  final ValueListenable<double> notchXNotifier;
  final double topOffset;
  final Color fillColor;
  final Color borderColor;
  final Color dotColor;
  final Color shadowColor;
  final bool isDark;

  _NotchedCapsulePainter({
    required this.notchXNotifier,
    required this.topOffset,
    required this.fillColor,
    required this.borderColor,
    required this.dotColor,
    required this.shadowColor,
    required this.isDark,
  }) : super(repaint: notchXNotifier);

  @override
  void paint(Canvas canvas, Size size) {
    final r = 24.0;
    final bodyTop = topOffset;
    final bodyBottom = size.height;
    final maxCenter = math.max(r + 14.0, size.width - r - 14.0);
    final cx = notchXNotifier.value.clamp(r + 14.0, maxCenter);
    final halfW = math
        .min(22.0, math.min(cx - r - 1.5, size.width - r - 1.5 - cx))
        .clamp(12.0, 22.0);
    final notchLeft = cx - halfW;
    final notchRight = cx + halfW;
    const notchDepth = 11.5;
    final notchBottom = bodyTop + notchDepth;

    final path = Path()
      ..moveTo(r, bodyTop)
      ..lineTo(notchLeft, bodyTop)
      ..cubicTo(
        notchLeft + halfW * 0.45,
        bodyTop,
        cx - halfW * 0.42,
        notchBottom,
        cx,
        notchBottom,
      )
      ..cubicTo(
        cx + halfW * 0.42,
        notchBottom,
        notchRight - halfW * 0.45,
        bodyTop,
        notchRight,
        bodyTop,
      )
      ..lineTo(size.width - r, bodyTop)
      ..arcToPoint(Offset(size.width, bodyTop + r), radius: Radius.circular(r))
      ..lineTo(size.width, bodyBottom - r)
      ..arcToPoint(
        Offset(size.width - r, bodyBottom),
        radius: Radius.circular(r),
      )
      ..lineTo(r, bodyBottom)
      ..arcToPoint(Offset(0, bodyBottom - r), radius: Radius.circular(r))
      ..lineTo(0, bodyTop + r)
      ..arcToPoint(Offset(r, bodyTop), radius: Radius.circular(r))
      ..close();

    canvas.drawShadow(path, shadowColor, isDark ? 10.0 : 7.0, true);

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = isDark ? 1.1 : 0.9;
    canvas.drawPath(path, borderPaint);

    final dotPaint = Paint()
      ..color = dotColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, bodyTop + 1.5), 4.5, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _NotchedCapsulePainter oldDelegate) {
    return oldDelegate.notchXNotifier != notchXNotifier ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.dotColor != dotColor ||
        oldDelegate.isDark != isDark;
  }
}
