import 'package:flutter/foundation.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/liked_item_model.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/reel_model.dart';

// ViewModel untuk daftar konten (post & reel) yang disukai pengguna.
class LikedViewModel extends ChangeNotifier {
  static const int _pageLimit = 18;
  static const Set<String> _validFilters = {'all', 'posts', 'reels'};
  static const Set<String> _validSorts = {'latest', 'oldest'};

  final ApiClient _apiClient;

  LikedViewModel(this._apiClient);

  List<LikedItemModel> _items = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String _filter = 'all';
  String _sort = 'latest';
  String? _errorMessage;
  bool _hasLoadedOnce = false;
  int _requestToken = 0;
  bool _disposed = false;

  List<LikedItemModel> get items => _items;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;
  String get filter => _filter;
  String get sort => _sort;
  String? get errorMessage => _errorMessage;
  bool get hasLoadedOnce => _hasLoadedOnce;

  // Memanggil notifyListeners secara aman hanya jika ViewModel belum di-dispose.
  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  // Memuat halaman awal daftar konten yang disukai pengguna.
  Future<void> fetchLiked({bool refresh = false}) async {
    if (_disposed) return;
    if (!refresh && _hasLoadedOnce && _errorMessage == null) return;

    final token = ++_requestToken;
    _isLoading = true;
    _isLoadingMore = false;
    _errorMessage = null;
    if (refresh) {
      _page = 1;
      _hasMore = true;
    }
    _safeNotify();

    try {
      final url =
          '${ApiConstants.userLiked}?page=1&limit=$_pageLimit&filter=$_filter&sort=$_sort';
      final response = await _apiClient.get(url);
      if (_disposed || token != _requestToken) return;

      final rawList = response['data'];
      if (rawList is! List) {
        throw const FormatException('Format data konten disukai tidak valid.');
      }

      _items = rawList
          .whereType<Map>()
          .map(
            (item) => LikedItemModel.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.isPost || item.isReel)
          .toList();
      _page = 1;
      _hasMore = response['has_more'] == true;
      _hasLoadedOnce = true;
    } catch (e) {
      if (_disposed || token != _requestToken) return;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (!_disposed && token == _requestToken) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  // Memuat halaman selanjutnya dari daftar konten yang disukai.
  Future<void> fetchMoreLiked() async {
    if (_disposed || _isLoading || _isLoadingMore || !_hasMore) return;

    final token = _requestToken;
    final nextPage = _page + 1;
    _isLoadingMore = true;
    _safeNotify();

    try {
      final url =
          '${ApiConstants.userLiked}?page=$nextPage&limit=$_pageLimit&filter=$_filter&sort=$_sort';
      final response = await _apiClient.get(url);
      if (_disposed || token != _requestToken) return;

      final rawList = response['data'];
      if (rawList is List) {
        final existingKeys = _items.map((item) => item.uniqueKey).toSet();
        final incoming = rawList
            .whereType<Map>()
            .map(
              (item) =>
                  LikedItemModel.fromJson(Map<String, dynamic>.from(item)),
            )
            .where((item) => item.isPost || item.isReel);

        for (final item in incoming) {
          if (existingKeys.add(item.uniqueKey)) {
            _items.add(item);
          }
        }
        _page = nextPage;
      }
      _hasMore = response['has_more'] == true;
    } catch (e) {
      if (_disposed || token != _requestToken) return;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (!_disposed && token == _requestToken) {
        _isLoadingMore = false;
        _safeNotify();
      }
    }
  }

  // Mengubah filter tipe konten yang disukai (all/posts/reels) lalu refresh data.
  Future<void> setFilter(String newFilter) async {
    final normalized = newFilter.trim().toLowerCase();
    if (!_validFilters.contains(normalized) || normalized == _filter) return;
    _filter = normalized;
    _items = [];
    _page = 1;
    _hasMore = true;
    await fetchLiked(refresh: true);
  }

  // Mengubah urutan konten yang disukai (latest/oldest) lalu refresh data.
  Future<void> setSort(String newSort) async {
    final normalized = newSort.trim().toLowerCase();
    if (!_validSorts.contains(normalized) || normalized == _sort) return;
    _sort = normalized;
    _items = [];
    _page = 1;
    _hasMore = true;
    await fetchLiked(refresh: true);
  }

  // Menyinkronkan aksi like/unlike postingan secara langsung ke daftar lokal.
  void syncPostLike({
    required int postId,
    required bool isLiked,
    PostModel? post,
  }) {
    if (_disposed || postId < 1) return;
    if (!isLiked) {
      final before = _items.length;
      _items = _items
          .where((item) => !(item.isPost && item.post!.id == postId))
          .toList();
      if (_items.length != before) _safeNotify();
      return;
    }

    final idx = _items.indexWhere(
      (item) => item.isPost && item.post!.id == postId,
    );
    if (idx != -1) {
      if (post != null) {
        _items[idx] = _items[idx].copyWith(post: post.copyWith(isLiked: true));
        _safeNotify();
      }
      return;
    }

    if (_hasLoadedOnce &&
        _sort == 'latest' &&
        _filter != 'reels' &&
        post != null) {
      _items = [
        LikedItemModel(
          itemType: 'post',
          id: postId,
          likedAt: DateTime.now().toIso8601String(),
          post: post.copyWith(isLiked: true),
        ),
        ..._items,
      ];
      _safeNotify();
    }
  }

  // Menyinkronkan aksi like/unlike reel secara langsung ke daftar lokal.
  void syncReelLike({
    required int reelId,
    required bool isLiked,
    ReelModel? reel,
  }) {
    if (_disposed || reelId < 1) return;
    if (!isLiked) {
      final before = _items.length;
      _items = _items
          .where((item) => !(item.isReel && item.reel!.id == reelId))
          .toList();
      if (_items.length != before) _safeNotify();
      return;
    }

    final idx = _items.indexWhere(
      (item) => item.isReel && item.reel!.id == reelId,
    );
    if (idx != -1) {
      if (reel != null) {
        _items[idx] = _items[idx].copyWith(reel: reel.copyWith(isLiked: true));
        _safeNotify();
      }
      return;
    }

    if (_hasLoadedOnce &&
        _sort == 'latest' &&
        _filter != 'posts' &&
        reel != null) {
      _items = [
        LikedItemModel(
          itemType: 'reel',
          id: reelId,
          likedAt: DateTime.now().toIso8601String(),
          reel: reel.copyWith(isLiked: true),
        ),
        ..._items,
      ];
      _safeNotify();
    }
  }

  // Menyinkronkan status dan jumlah repost postingan di daftar konten disukai.
  void syncPostRepost({
    required int postId,
    required bool isReposted,
    required int repostsCount,
  }) {
    if (_disposed || postId < 1) return;
    var changed = false;
    _items = _items.map((item) {
      if (item.isPost && item.post!.id == postId) {
        changed = true;
        return item.copyWith(
          post: item.post!.copyWith(
            isReposted: isReposted,
            repostsCount: repostsCount,
          ),
        );
      }
      return item;
    }).toList();
    if (changed) _safeNotify();
  }

  // Menyinkronkan status dan jumlah repost reel di daftar konten disukai.
  void syncReelRepost({
    required int reelId,
    required bool isReposted,
    required int repostsCount,
  }) {
    if (_disposed || reelId < 1) return;
    var changed = false;
    _items = _items.map((item) {
      if (item.isReel && item.reel!.id == reelId) {
        changed = true;
        return item.copyWith(
          reel: item.reel!.copyWith(
            isReposted: isReposted,
            repostsCount: repostsCount,
          ),
        );
      }
      return item;
    }).toList();
    if (changed) _safeNotify();
  }

  // Mereset seluruh state daftar konten disukai saat sesi berakhir.
  void clear() {
    _requestToken++;
    _items = [];
    _isLoading = false;
    _isLoadingMore = false;
    _hasMore = true;
    _page = 1;
    _filter = 'all';
    _sort = 'latest';
    _errorMessage = null;
    _hasLoadedOnce = false;
    _safeNotify();
  }

  // Menandai ViewModel telah di-dispose dan membatalkan request aktif.
  @override
  void dispose() {
    _disposed = true;
    _requestToken++;
    super.dispose();
  }
}
