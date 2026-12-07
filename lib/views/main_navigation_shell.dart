import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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

const Color _primaryColor = Color(0xFF4F46E5);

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
      final uid = int.tryParse(context.read<LoginViewModel>().user?.id ?? '');
      if (uid == null || uid < 1) return;

      context.read<CallViewModel>().bindSignaling(currentUserId: uid);
      final chatVm = context.read<ChatViewModel>();
      if (chatVm.conversations.isEmpty && !chatVm.isLoadingConversations) {
        chatVm.fetchConversations(userId: uid);
      }
    });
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

    try {
      final choice = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) {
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
                      color: const Color(0xFFD1D5DB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Buat Konten',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1F2937),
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
                        color: _primaryColor.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.add_photo_alternate_outlined,
                        color: _primaryColor,
                      ),
                    ),
                    title: const Text(
                      'Buat Postingan',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text('Bagikan foto atau cerita ke feed'),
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
                        color: _primaryColor.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.movie_creation_outlined,
                        color: _primaryColor,
                      ),
                    ),
                    title: const Text(
                      'Buat Reel',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text('Unggah video pendek vertikal'),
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

class _PersistentCapsuleNavBarState extends State<_PersistentCapsuleNavBar> {
  static const Color _inactiveColor = Color(0xFF64748B);
  bool _isCreatePressed = false;

  double _indicatorAlignmentX() {
    switch (widget.currentTabIndex) {
      case 1: // Chat (slot 1 of 5)
        return -0.5;
      case 2: // Search (slot 3 of 5)
        return 0.5;
      case 3: // Profile (slot 4 of 5)
        return 1.0;
      case 0: // Home (slot 0 of 5)
      default:
        return -1.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkBar = widget.currentTabIndex == 1;
    if (isDarkBar) {
      return _buildDarkReelsNavBar();
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: const Color(0xFFEDEEF2)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 20,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Indikator titik ungu di atas item tab aktif
              Positioned.fill(
                child: AnimatedAlign(
                  alignment: Alignment(_indicatorAlignmentX(), -1.0),
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: FractionallySizedBox(
                    widthFactor: 0.2,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Center(
                        heightFactor: 1,
                        child: Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(
                            color: _primaryColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  _buildNavItem(
                    tabIndex: 0,
                    icon: Icons.home_outlined,
                    label: 'Home',
                  ),
                  _buildNavItem(
                    tabIndex: 1,
                    icon: Icons.ondemand_video_rounded,
                    label: 'Reels',
                  ),
                  _buildCreatePostButton(),
                  _buildNavItem(
                    tabIndex: 2,
                    icon: Icons.chat_bubble_outline_rounded,
                    label: 'Chat',
                    showChatUnreadBadge: true,
                  ),
                  _buildNavItem(
                    tabIndex: 3,
                    icon: Icons.person_outline_rounded,
                    label: 'Profile',
                  ),
                ],
              ),
            ],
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
                        if (totalUnread <= 0) return iconWidget;
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            iconWidget,
                            Positioned(
                              right: -8,
                              top: -5,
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
                                  color: _primaryColor,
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
    required int tabIndex,
    required IconData icon,
    required String label,
    bool showChatUnreadBadge = false,
  }) {
    final isSelected = widget.currentTabIndex == tabIndex;
    final itemColor = isSelected ? _primaryColor : _inactiveColor;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => widget.onSelectTab(tabIndex),
          borderRadius: BorderRadius.circular(20),
          splashColor: _primaryColor.withValues(alpha: 0.08),
          highlightColor: Colors.transparent,
          child: SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: itemColor),
                    duration: const Duration(milliseconds: 200),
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
                          if (totalUnread <= 0) return iconWidget;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              iconWidget,
                              Positioned(
                                right: -8,
                                top: -5,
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
                                    color: _primaryColor,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Colors.white,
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
                            ],
                          );
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 2),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: isSelected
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

  Widget _buildCreatePostButton() {
    return Expanded(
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
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _primaryColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: _primaryColor.withValues(alpha: 0.34),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.add_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
