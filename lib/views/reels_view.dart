import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/model/chat_model.dart';
import 'package:ziesocial/model/reel_model.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';
import 'package:ziesocial/viewmodel/explore_viewmodel.dart';
import 'package:ziesocial/viewmodel/liked_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';
import 'package:ziesocial/viewmodel/search_viewmodel.dart';
import 'package:ziesocial/views/chat_detail_view.dart';
import 'package:ziesocial/views/create_reel_view.dart';
import 'package:ziesocial/views/profile_view.dart';
import 'package:ziesocial/widget/motion_widgets.dart';
import 'package:ziesocial/widget/share_post_bottom_sheet.dart';

const Color _primaryColor = Color(0xFF4F46E5);

class ReelsView extends StatefulWidget {
  final bool isTab;
  final bool isActiveTab;
  final ReelModel? initialReel;

  const ReelsView({
    super.key,
    this.isTab = false,
    this.isActiveTab = true,
    this.initialReel,
  });

  @override
  State<ReelsView> createState() => _ReelsViewState();
}

class _ReelsViewState extends State<ReelsView> with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  final Map<int, VideoPlayerController> _controllers = {};
  final Map<int, String> _controllerErrors = {};
  final Set<int> _initializingIds = {};
  final Set<int> _expandedCaptions = {};
  final List<_DoubleTapHeart> _doubleTapHearts = [];

  int _currentIndex = 0;
  int _heartSeed = 0;
  Offset? _lastDoubleTapPosition;
  bool _isRouteActive = true;
  bool _isAppResumed = true;
  bool _isMuted = false;
  bool _isManuallyPaused = false;
  bool _showPlayPauseIndicator = false;
  bool _hasActiveCall = false;
  CallViewModel? _callViewModel;
  ReelModel? _singleModeOverride;

  Timer? _viewRecordTimer;
  Timer? _indicatorTimer;

  bool get _isSingleMode => widget.initialReel != null;
  bool get _isPlaybackAllowed =>
      widget.isActiveTab &&
      _isRouteActive &&
      _isAppResumed &&
      !_isManuallyPaused &&
      !_hasActiveCall;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final callVm = context.read<CallViewModel>();
      _callViewModel = callVm;
      _hasActiveCall = callVm.hasActiveCall;
      callVm.addListener(_onCallStateChanged);
      _initializeData();
    });
  }

  void _onCallStateChanged() {
    final hasCall = _callViewModel?.hasActiveCall ?? false;
    if (hasCall == _hasActiveCall) return;
    _hasActiveCall = hasCall;
    if (hasCall) {
      _pauseAllControllers();
    } else if (mounted) {
      _syncPlaybackForCurrent();
    }
  }

  Future<void> _initializeData() async {
    final reelVm = context.read<ReelViewModel>();
    if (_isSingleMode) {
      reelVm.ensureReelLoaded(widget.initialReel!);
      _syncControllersWindow();
      return;
    }

    final userId = int.tryParse(context.read<LoginViewModel>().user?.id ?? '');
    if (reelVm.reels.isEmpty) {
      await reelVm.fetchReels(userId: userId, refresh: true);
    }
    if (mounted) {
      _syncControllersWindow();
    }
  }

  @override
  void didUpdateWidget(covariant ReelsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActiveTab != widget.isActiveTab) {
      if (widget.isActiveTab) {
        _isManuallyPaused = false;
        final reelVm = context.read<ReelViewModel>();
        if (!_isSingleMode && reelVm.reels.isEmpty && !reelVm.isLoading) {
          final userId = int.tryParse(
            context.read<LoginViewModel>().user?.id ?? '',
          );
          reelVm.fetchReels(userId: userId, refresh: true).then((_) {
            if (mounted) _syncControllersWindow();
          });
        } else {
          _syncControllersWindow();
        }
      } else {
        _pauseAllControllers();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isAppResumed = false;
      _pauseAllControllers();
    } else if (state == AppLifecycleState.resumed) {
      _isAppResumed = true;
      _syncPlaybackForCurrent();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _callViewModel?.removeListener(_onCallStateChanged);
    _viewRecordTimer?.cancel();
    _indicatorTimer?.cancel();
    _pageController.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _controllers.clear();
    super.dispose();
  }

  List<ReelModel> _visibleReels(ReelViewModel vm) {
    if (_isSingleMode) {
      final target = _singleModeOverride ?? widget.initialReel!;
      for (final item in vm.reels) {
        if (item.id == target.id) return [item];
      }
      return [target];
    }
    return vm.reels;
  }

  Map<String, String> _buildVideoHeaders(String url) {
    if (!url.startsWith(ApiConstants.serverRoot)) {
      return const {};
    }
    final token = context.read<LoginViewModel>().token;
    return <String, String>{
      'ngrok-skip-browser-warning': 'true',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  void _syncControllersWindow() {
    if (!mounted) return;
    final vm = context.read<ReelViewModel>();
    final items = _visibleReels(vm);
    if (items.isEmpty) {
      _disposeAllControllers();
      return;
    }

    if (_currentIndex >= items.length) {
      _currentIndex = items.length - 1;
    }

    final start = math.max(0, _currentIndex - 1);
    final end = math.min(items.length - 1, _currentIndex + 1);
    final keepIds = <int>{};
    for (int i = start; i <= end; i++) {
      keepIds.add(items[i].id);
    }

    // Dispose controller di luar rentang [index-1 .. index+1]
    final idsToRemove = _controllers.keys
        .where((id) => !keepIds.contains(id))
        .toList();
    for (final id in idsToRemove) {
      final removed = _controllers.remove(id);
      removed?.pause();
      removed?.dispose();
      _controllerErrors.remove(id);
    }

    // Sequential Priority Preloading:
    // 1. Inisialisasi dan putar currentIndex lebih dulu agar tidak berebut bandwidth.
    final currentReel = items[_currentIndex];
    final currentController = _controllers[currentReel.id];
    if (currentController == null) {
      if (!_initializingIds.contains(currentReel.id) &&
          !_controllerErrors.containsKey(currentReel.id)) {
        _initControllerForReel(currentReel, isPriorityCurrent: true);
      }
      _pauseAllControllers();
      return;
    }

    // 2. Setelah currentIndex siap, putar lalu preload maksimal 1 video berikutnya (index+1).
    _syncPlaybackForCurrent();
    _preloadNextReel();
  }

  void _preloadNextReel() {
    if (!mounted || _isSingleMode) return;
    final items = _visibleReels(context.read<ReelViewModel>());
    final nextIndex = _currentIndex + 1;
    if (nextIndex >= items.length) return;

    final nextReel = items[nextIndex];
    if (_controllers.containsKey(nextReel.id) ||
        _initializingIds.contains(nextReel.id) ||
        _controllerErrors.containsKey(nextReel.id)) {
      return;
    }

    _initControllerForReel(nextReel, isPriorityCurrent: false);
  }

  Future<void> _initControllerForReel(
    ReelModel reel, {
    bool isPriorityCurrent = false,
  }) async {
    final url = reel.playbackUrl.trim();
    if (url.isEmpty) {
      if (mounted) {
        setState(() {
          _controllerErrors[reel.id] = 'URL video tidak tersedia.';
        });
      }
      return;
    }

    _initializingIds.add(reel.id);
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: _buildVideoHeaders(url),
    );

    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume((isPriorityCurrent && !_isMuted) ? 1.0 : 0.0);

      if (!mounted) {
        await controller.dispose();
        return;
      }

      final vm = context.read<ReelViewModel>();
      final items = _visibleReels(vm);
      final stillInWindow = items.asMap().entries.any(
        (e) => e.value.id == reel.id && (e.key - _currentIndex).abs() <= 1,
      );

      if (!stillInWindow) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controllers[reel.id] = controller;
        _controllerErrors.remove(reel.id);
      });

      final isStillCurrent =
          items.isNotEmpty &&
          _currentIndex < items.length &&
          items[_currentIndex].id == reel.id;
      if (isStillCurrent) {
        _syncPlaybackForCurrent();
        _preloadNextReel();
      }
    } catch (_) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _controllerErrors[reel.id] = 'Video gagal dimuat.';
        });
      }
    } finally {
      _initializingIds.remove(reel.id);
    }
  }

  void _syncPlaybackForCurrent() {
    if (!mounted) return;
    final items = _visibleReels(context.read<ReelViewModel>());
    if (items.isEmpty || _currentIndex >= items.length) {
      _pauseAllControllers();
      return;
    }

    final currentReelId = items[_currentIndex].id;
    _viewRecordTimer?.cancel();

    for (final entry in _controllers.entries) {
      final controller = entry.value;
      if (!controller.value.isInitialized) continue;

      if (entry.key == currentReelId && _isPlaybackAllowed) {
        controller.setVolume(_isMuted ? 0.0 : 1.0);
        if (!controller.value.isPlaying) {
          controller.play();
        }
        _scheduleViewRecord(currentReelId);
      } else if (controller.value.isPlaying) {
        controller.pause();
      }
    }
  }

  void _pauseAllControllers() {
    _viewRecordTimer?.cancel();
    for (final controller in _controllers.values) {
      if (controller.value.isInitialized && controller.value.isPlaying) {
        controller.pause();
      }
    }
  }

  void _disposeAllControllers() {
    _viewRecordTimer?.cancel();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _controllers.clear();
    _controllerErrors.clear();
    _initializingIds.clear();
  }

  void _scheduleViewRecord(int reelId) {
    _viewRecordTimer?.cancel();
    _viewRecordTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted || !_isPlaybackAllowed) return;
      final items = _visibleReels(context.read<ReelViewModel>());
      if (_currentIndex < items.length && items[_currentIndex].id == reelId) {
        context.read<ReelViewModel>().recordView(reelId);
      }
    });
  }

  void _onPageChanged(int index) {
    final vm = context.read<ReelViewModel>();
    final items = _visibleReels(vm);

    setState(() {
      _currentIndex = index;
      _isManuallyPaused = false;
      _showPlayPauseIndicator = false;
    });

    _syncControllersWindow();

    if (!_isSingleMode && index >= items.length - 2) {
      final userId = int.tryParse(
        context.read<LoginViewModel>().user?.id ?? '',
      );
      vm.fetchMoreReels(userId: userId).then((_) {
        if (mounted) _syncControllersWindow();
      });
    }
  }

  void _togglePlayPause() {
    setState(() {
      _isManuallyPaused = !_isManuallyPaused;
      _showPlayPauseIndicator = true;
    });
    _syncPlaybackForCurrent();

    _indicatorTimer?.cancel();
    _indicatorTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) {
        setState(() => _showPlayPauseIndicator = false);
      }
    });
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
    });
    for (final controller in _controllers.values) {
      if (controller.value.isInitialized) {
        controller.setVolume(_isMuted ? 0.0 : 1.0);
      }
    }
  }

  void _retryVideo(ReelModel reel) {
    setState(() {
      _controllerErrors.remove(reel.id);
    });
    _initControllerForReel(reel, isPriorityCurrent: true);
  }

  Future<void> _runWhilePaused(Future<void> Function() action) async {
    _isRouteActive = false;
    _pauseAllControllers();
    try {
      await action();
    } finally {
      if (mounted) {
        _isRouteActive = true;
        _syncPlaybackForCurrent();
      }
    }
  }

  Future<void> _openCreateReel() async {
    await _runWhilePaused(() async {
      final created = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const CreateReelView()),
      );
      if (created == true && mounted && !_isSingleMode) {
        setState(() => _currentIndex = 0);
        if (_pageController.hasClients) {
          _pageController.jumpToPage(0);
        }
        _syncControllersWindow();
      }
    });
  }

  Future<void> _openAuthorProfile(ReelModel reel) async {
    if (reel.userId < 1) return;
    await _runWhilePaused(() async {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ProfileView(profileUserId: reel.userId, username: reel.username),
        ),
      );
    });
  }

  Future<void> _openCommentsSheet(ReelModel reel) async {
    await _runWhilePaused(() async {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ReelCommentsBottomSheet(reel: reel),
      );
    });
  }

  Future<void> _openShareSheet(ReelModel reel) async {
    final currentUserId =
        int.tryParse(context.read<LoginViewModel>().user?.id ?? '') ?? 0;
    if (currentUserId < 1) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Silakan login kembali.')));
      return;
    }

    final parentSearchVm = context.read<SearchViewModel>();
    await _runWhilePaused(() async {
      final sentConversation = await showModalBottomSheet<ConversationModel>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => ChangeNotifierProvider<SearchViewModel>(
          create: (_) => parentSearchVm.createScopedCopy(),
          child: SharePostBottomSheet(reel: reel, currentUserId: currentUserId),
        ),
      );

      if (!mounted || sentConversation == null) return;
      final targetName = sentConversation.peer.name.isNotEmpty
          ? sentConversation.peer.name
          : '@${sentConversation.peer.username}';
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reel dibagikan ke $targetName.'),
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
    });
  }

  Future<void> _toggleLike(ReelModel reel, ReelViewModel vm) async {
    HapticFeedback.lightImpact();
    final result = await vm.toggleLike(reel.id, fallbackReel: reel);
    if (!mounted) return;

    if (result != null) {
      final isLiked = result['is_liked'] == true;
      final likesCount = (result['like_count'] as int?) ?? reel.likesCount;
      final updatedReel = reel.copyWith(
        isLiked: isLiked,
        likesCount: likesCount,
      );

      if (_isSingleMode) {
        setState(() => _singleModeOverride = updatedReel);
      }

      try {
        context.read<LikedViewModel>().syncReelLike(
          reelId: reel.id,
          isLiked: isLiked,
          reel: updatedReel,
        );
      } catch (_) {}

      try {
        context.read<ExploreViewModel>().syncReel(updatedReel);
      } catch (_) {}
    } else if ((vm.errorMessage ?? '').isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(vm.errorMessage!)));
    }
  }

  Future<void> _toggleRepost(ReelModel reel, ReelViewModel vm) async {
    HapticFeedback.lightImpact();
    final currentUserId =
        int.tryParse(context.read<LoginViewModel>().user?.id ?? '') ?? 0;

    final result = await vm.toggleRepost(reel.id, fallbackReel: reel);
    if (!mounted) return;

    if (result != null) {
      final isReposted = result['is_reposted'] == true;
      final repostsCount =
          (result['repost_count'] as int?) ?? reel.repostsCount;
      final updatedReel = reel.copyWith(
        isReposted: isReposted,
        repostsCount: repostsCount,
      );

      if (_isSingleMode) {
        setState(() => _singleModeOverride = updatedReel);
      }

      try {
        context.read<ProfileViewModel>().syncReelRepost(
          reelId: reel.id,
          isReposted: isReposted,
          repostsCount: repostsCount,
          reel: updatedReel,
          currentUserId: currentUserId,
        );
      } catch (_) {}

      try {
        context.read<ExploreViewModel>().syncReelRepost(
          reelId: reel.id,
          isReposted: isReposted,
          repostsCount: repostsCount,
        );
        context.read<LikedViewModel>().syncReelRepost(
          reelId: reel.id,
          isReposted: isReposted,
          repostsCount: repostsCount,
        );
      } catch (_) {}
    } else if ((vm.errorMessage ?? '').isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(vm.errorMessage!)));
    }
  }

  Future<void> _confirmDeleteReel(ReelModel reel) async {
    bool isDeleting = false;
    await _runWhilePaused(() async {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return PopScope(
                canPop: !isDeleting,
                child: AlertDialog(
                  title: const Text('Hapus Reel?'),
                  content: const Text(
                    'Reel ini akan dihapus permanen beserta suka dan komentarnya.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: isDeleting
                          ? null
                          : () => Navigator.pop(dialogContext),
                      child: const Text('Batal'),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: isDeleting
                          ? null
                          : () async {
                              setDialogState(() => isDeleting = true);
                              final reelVm = context.read<ReelViewModel>();
                              final success = await reelVm.deleteReel(reel.id);
                              if (dialogContext.mounted) {
                                Navigator.pop(dialogContext);
                              }
                              if (!mounted) return;
                              if (success) {
                                final removed = _controllers.remove(reel.id);
                                removed?.dispose();
                                if (_isSingleMode) {
                                  Navigator.pop(this.context);
                                  return;
                                }
                                _syncControllersWindow();
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Reel berhasil dihapus.'),
                                  ),
                                );
                              } else {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      reelVm.errorMessage ??
                                          'Gagal menghapus reel.',
                                    ),
                                  ),
                                );
                              }
                            },
                      child: isDeleting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Hapus'),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId =
        int.tryParse(context.watch<LoginViewModel>().user?.id ?? '') ?? 0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 600;
          final content = Consumer<ReelViewModel>(
            builder: (context, vm, _) {
              final items = _visibleReels(vm);

              if (!_isSingleMode && vm.isLoading && items.isEmpty) {
                return const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Colors.white),
                      SizedBox(height: 12),
                      Text(
                        'Memuat Reels...',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ),
                );
              }

              if (!_isSingleMode && vm.errorMessage != null && items.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 46,
                          color: Colors.white54,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Gagal memuat Reels',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          vm.errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryColor,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            vm
                                .fetchReels(
                                  userId: currentUserId,
                                  refresh: true,
                                )
                                .then((_) {
                                  if (mounted) _syncControllersWindow();
                                });
                          },
                          child: const Text('Muat Ulang'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              if (items.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.movie_creation_outlined,
                            size: 44,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Belum ada Reels',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Bagikan video pendek pertama Anda untuk tampil di sini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: _openCreateReel,
                          icon: const Icon(Icons.video_call_rounded),
                          label: const Text('Buat Reel'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return Stack(
                children: [
                  RefreshIndicator(
                    color: _primaryColor,
                    onRefresh: _isSingleMode
                        ? () async {}
                        : () async {
                            await vm.fetchReels(
                              userId: currentUserId,
                              refresh: true,
                            );
                            if (mounted) {
                              setState(() => _currentIndex = 0);
                              _syncControllersWindow();
                            }
                          },
                    child: PageView.builder(
                      controller: _pageController,
                      scrollDirection: Axis.vertical,
                      itemCount: items.length,
                      onPageChanged: _onPageChanged,
                      itemBuilder: (context, index) {
                        final reel = items[index];
                        return _buildReelPage(
                          reel: reel,
                          currentUserId: currentUserId,
                          vm: vm,
                        );
                      },
                    ),
                  ),
                  // Scrim atas tipis agar header Reels terbaca di atas video terang
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 92,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.45),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Top bar minimalis ala IG Reels
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          if (_isSingleMode)
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black.withValues(
                                  alpha: 0.35,
                                ),
                              ),
                              icon: const Icon(
                                Icons.arrow_back_ios_new_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            )
                          else
                            const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Text(
                                'Reels',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const Spacer(),
                          if (!_isSingleMode)
                            IconButton(
                              tooltip: 'Buat Reel',
                              onPressed: _openCreateReel,
                              icon: const Icon(
                                Icons.camera_alt_outlined,
                                color: Colors.white,
                                size: 25,
                                shadows: [
                                  Shadow(color: Colors.black54, blurRadius: 8),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );

          if (!isWide) return content;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: content,
            ),
          );
        },
      ),
    );
  }

  void _handleDoubleTap(ReelModel reel, ReelViewModel vm) {
    HapticFeedback.mediumImpact();
    if (!reel.isLiked) {
      _toggleLike(reel, vm);
    }
    final size = MediaQuery.sizeOf(context);
    final pos =
        _lastDoubleTapPosition ?? Offset(size.width / 2, size.height * 0.46);
    setState(() {
      _doubleTapHearts.add(
        _DoubleTapHeart(id: ++_heartSeed, reelId: reel.id, position: pos),
      );
    });
  }

  Widget _buildReelPage({
    required ReelModel reel,
    required int currentUserId,
    required ReelViewModel vm,
  }) {
    final controller = _controllers[reel.id];
    final videoError = _controllerErrors[reel.id];
    final isExpanded = _expandedCaptions.contains(reel.id);
    final bottomInset = widget.isTab
        ? 0.0
        : MediaQuery.paddingOf(context).bottom;
    final bottomPadding = 16.0 + bottomInset;
    final isOwner = currentUserId > 0 && reel.userId == currentUserId;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlayPause,
      onDoubleTapDown: (details) {
        _lastDoubleTapPosition = details.localPosition;
      },
      onDoubleTap: () => _handleDoubleTap(reel, vm),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Video surface atau thumbnail loading / error fallback
          if (videoError != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Colors.white70,
                      size: 42,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      videoError,
                      style: const TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryColor,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _retryVideo(reel),
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            )
          else if (controller != null && controller.value.isInitialized)
            Stack(
              fit: StackFit.expand,
              children: [
                ClipRect(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: controller.value.size.width > 0
                          ? controller.value.size.width
                          : 720,
                      height: controller.value.size.height > 0
                          ? controller.value.size.height
                          : 1280,
                      child: VideoPlayer(controller),
                    ),
                  ),
                ),
                // Buffering halus hanya saat benar-benar buffering (tanpa menutupi playback)
                ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: controller,
                  builder: (_, value, _) {
                    if (!value.isBuffering || value.isPlaying) {
                      return const SizedBox.shrink();
                    }
                    return const Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white70,
                        ),
                      ),
                    );
                  },
                ),
              ],
            )
          else
            Stack(
              fit: StackFit.expand,
              children: [
                if (reel.thumbnailUrl.isNotEmpty)
                  Image.network(
                    reel.thumbnailUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ],
            ),

          // Scrim gradient bawah agar @username, caption, dan ikon tetap kontras
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 210,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.78),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Indikator fade singkat Play/Pause saat tap layar
          Center(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _showPlayPauseIndicator ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.52),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isManuallyPaused
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
            ),
          ),

          // Kolom aksi kanan bawah rapat sejajar info kiri bawah (gaya IG Reels)
          Positioned(
            right: 12,
            bottom: bottomPadding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ReelActionButton(
                  icon: reel.isLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  iconColor: reel.isLiked
                      ? const Color(0xFFFF3B5C)
                      : Colors.white,
                  iconSize: 28,
                  label: '${reel.likesCount}',
                  useSpringBounce: true,
                  isActive: reel.isLiked,
                  onTap: () => _toggleLike(reel, vm),
                ),
                const SizedBox(height: 12),
                _ReelActionButton(
                  icon: Icons.mode_comment_outlined,
                  iconSize: 26,
                  label: '${reel.commentsCount}',
                  onTap: () => _openCommentsSheet(reel),
                ),
                const SizedBox(height: 12),
                _ReelActionButton(
                  icon: Icons.repeat_rounded,
                  iconColor: reel.isReposted
                      ? const Color(0xFF10B981)
                      : Colors.white,
                  iconSize: 26,
                  label: '${reel.repostsCount}',
                  useSpringBounce: true,
                  isActive: reel.isReposted,
                  onTap: () => _toggleRepost(reel, vm),
                ),
                const SizedBox(height: 12),
                _ReelActionButton(
                  icon: Icons.send_outlined,
                  iconSize: 26,
                  onTap: () => _openShareSheet(reel),
                ),
                const SizedBox(height: 12),
                _ReelActionButton(
                  icon: _isMuted
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                  iconSize: 24,
                  onTap: _toggleMute,
                ),
                if (isOwner) ...[
                  const SizedBox(height: 12),
                  _ReelActionButton(
                    icon: Icons.more_horiz_rounded,
                    iconSize: 24,
                    onTap: () => _confirmDeleteReel(reel),
                  ),
                ],
              ],
            ),
          ),

          // Blok info kiri bawah (Avatar, @username, Caption, Tayangan)
          Positioned(
            left: 14,
            right: 72,
            bottom: bottomPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () => _openAuthorProfile(reel),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: const Color(0xFF334155),
                        backgroundImage: reel.avatarUrl.isNotEmpty
                            ? NetworkImage(reel.avatarUrl)
                            : null,
                        child: reel.avatarUrl.isEmpty
                            ? Text(
                                reel.displayName.isNotEmpty
                                    ? reel.displayName[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          '@${reel.username}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 8),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                if (reel.caption.trim().isNotEmpty) ...[
                  const SizedBox(height: 7),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        if (isExpanded) {
                          _expandedCaptions.remove(reel.id);
                        } else {
                          _expandedCaptions.add(reel.id);
                        }
                      });
                    },
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topLeft,
                      child: Text(
                        reel.caption.trim(),
                        maxLines: isExpanded ? 6 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          height: 1.35,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 6),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_arrow_rounded,
                      size: 14,
                      color: Colors.white70,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${reel.viewsCount} tayangan',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Progress bar tipis 2px tepat di tepi bawah video
          if (controller != null && controller.value.isInitialized)
            Positioned(
              left: 0,
              right: 0,
              bottom: bottomInset,
              child: SizedBox(
                height: 2,
                child: VideoProgressIndicator(
                  controller,
                  allowScrubbing: false,
                  padding: EdgeInsets.zero,
                  colors: const VideoProgressColors(
                    playedColor: Colors.white,
                    bufferedColor: Colors.white38,
                    backgroundColor: Colors.white12,
                  ),
                ),
              ),
            ),
          // Animasi hati double-tap tepat di koordinat jari
          for (final heart in _doubleTapHearts)
            if (heart.reelId == reel.id)
              _FloatingHeartBurst(
                key: ValueKey('double_heart_${heart.id}'),
                position: heart.position,
                onComplete: () {
                  if (!mounted) return;
                  setState(() {
                    _doubleTapHearts.removeWhere((h) => h.id == heart.id);
                  });
                },
              ),
        ],
      ),
    );
  }
}

class _DoubleTapHeart {
  final int id;
  final int reelId;
  final Offset position;

  const _DoubleTapHeart({
    required this.id,
    required this.reelId,
    required this.position,
  });
}

class _FloatingHeartBurst extends StatefulWidget {
  final Offset position;
  final VoidCallback onComplete;

  const _FloatingHeartBurst({
    super.key,
    required this.position,
    required this.onComplete,
  });

  @override
  State<_FloatingHeartBurst> createState() => _FloatingHeartBurstState();
}

class _FloatingHeartBurstState extends State<_FloatingHeartBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;
  late final Animation<double> _liftY;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.35,
          end: 1.25,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.25,
          end: 0.96,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.96,
          end: 1.08,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 30,
      ),
    ]).animate(_controller);
    _opacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 1.0), weight: 18),
      TweenSequenceItem(tween: ConstantTween<double>(1.0), weight: 44),
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 0.0), weight: 38),
    ]).animate(_controller);
    _liftY = Tween<double>(
      begin: 0.0,
      end: -28.0,
    ).chain(CurveTween(curve: Curves.easeOut)).animate(_controller);

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.position.dx - 44,
      top: widget.position.dy - 44,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return Transform.translate(
                offset: Offset(0, _liftY.value),
                child: Opacity(
                  opacity: _opacity.value,
                  child: Transform.scale(scale: _scale.value, child: child),
                ),
              );
            },
            child: const Icon(
              Icons.favorite_rounded,
              size: 88,
              color: Color(0xFFFF3B5C),
              shadows: [Shadow(color: Colors.black45, blurRadius: 16)],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReelActionButton extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final double iconSize;
  final String? label;
  final VoidCallback onTap;
  final bool useSpringBounce;
  final bool isActive;

  const _ReelActionButton({
    required this.icon,
    this.iconColor = Colors.white,
    this.iconSize = 27,
    this.label,
    required this.onTap,
    this.useSpringBounce = false,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconWidget = Icon(
      icon,
      color: iconColor,
      size: iconSize,
      shadows: const [Shadow(color: Colors.black54, blurRadius: 8)],
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            useSpringBounce
                ? SpringBounceIcon(isActive: isActive, child: iconWidget)
                : iconWidget,
            if (label != null && label!.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                label!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReelCommentsBottomSheet extends StatefulWidget {
  final ReelModel reel;

  const _ReelCommentsBottomSheet({required this.reel});

  @override
  State<_ReelCommentsBottomSheet> createState() =>
      _ReelCommentsBottomSheetState();
}

class _ReelCommentsBottomSheetState extends State<_ReelCommentsBottomSheet> {
  final TextEditingController _commentController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ReelViewModel>().fetchComments(widget.reel.id);
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submitComment() async {
    if (_isSubmitting) return;
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isSubmitting = true);
    final vm = context.read<ReelViewModel>();
    final success = await vm.addComment(reelId: widget.reel.id, text: text);
    if (!mounted) return;

    setState(() => _isSubmitting = false);
    if (success) {
      _commentController.clear();
    } else if (vm.errorMessage != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(vm.errorMessage!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final currentUserId =
        int.tryParse(context.watch<LoginViewModel>().user?.id ?? '') ?? 0;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.handleBar,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Komentar',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: colors.dividerSubtle),
              Expanded(
                child: Consumer<ReelViewModel>(
                  builder: (context, vm, _) {
                    final comments = vm.commentsFor(widget.reel.id);
                    final isLoading = vm.isLoadingCommentsFor(widget.reel.id);

                    if (isLoading && comments.isEmpty) {
                      return Center(
                        child: CircularProgressIndicator(color: colors.accent),
                      );
                    }

                    if (comments.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Belum ada komentar. Jadilah yang pertama berkomentar.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: comments.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: 64,
                        color: colors.dividerSubtle,
                      ),
                      itemBuilder: (context, index) {
                        final item = comments[index];
                        final canDelete =
                            currentUserId > 0 &&
                            (item.userId == currentUserId ||
                                widget.reel.userId == currentUserId);

                        return ListTile(
                          leading: CircleAvatar(
                            radius: 18,
                            backgroundColor: colors.avatarBg,
                            backgroundImage: item.avatarUrl.isNotEmpty
                                ? NetworkImage(item.avatarUrl)
                                : null,
                            child: item.avatarUrl.isEmpty
                                ? Text(
                                    item.displayName.isNotEmpty
                                        ? item.displayName[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(
                                      color: colors.accent,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                          title: Text(
                            '@${item.username}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              item.text,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: colors.textBody,
                              ),
                            ),
                          ),
                          trailing: canDelete
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: Colors.redAccent,
                                  ),
                                  onPressed: () => vm.deleteComment(
                                    reelId: widget.reel.id,
                                    commentId: item.id,
                                  ),
                                )
                              : null,
                        );
                      },
                    );
                  },
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.dividerSubtle)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: colors.surfaceSecondary,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: TextField(
                          controller: _commentController,
                          maxLength: ReelViewModel.maxCommentLength,
                          minLines: 1,
                          maxLines: 3,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Tulis komentar...',
                            hintStyle: TextStyle(color: colors.textSecondary),
                            counterText: '',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      style: IconButton.styleFrom(
                        backgroundColor: colors.accentButton,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _isSubmitting ? null : _submitComment,
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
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
