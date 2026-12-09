import 'package:flutter/foundation.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/explore_model.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/reel_model.dart';

class ExploreViewModel extends ChangeNotifier {
  static const int _pageLimit = 18;
  static const Set<String> _validFilters = {'all', 'posts', 'reels'};
  static const Set<String> _validSorts = {'popular', 'latest'};

  final ApiClient _apiClient;

  ExploreViewModel(this._apiClient);

  List<ExploreItemModel> _items = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String _filter = 'all';
  String _sort = 'popular';
  String? _errorMessage;
  int _requestToken = 0;
  bool _disposed = false;

  List<ExploreItemModel> get items => _items;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;
  String get filter => _filter;
  String get sort => _sort;
  String? get errorMessage => _errorMessage;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> fetchExplore({bool refresh = false}) async {
    if (_disposed) return;
    if (!refresh && _items.isNotEmpty) return;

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
          '${ApiConstants.exploreFeed}?page=1&limit=$_pageLimit&filter=$_filter&sort=$_sort';
      final response = await _apiClient.get(url);
      if (_disposed || token != _requestToken) return;

      final rawList = response['data'];
      if (rawList is! List) {
        throw const FormatException('Format data Explore tidak valid.');
      }

      _items = rawList
          .whereType<Map>()
          .map(
            (item) =>
                ExploreItemModel.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.isPost || item.isReel)
          .toList();
      _page = 1;
      _hasMore = response['has_more'] == true;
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

  Future<void> fetchMoreExplore() async {
    if (_disposed || _isLoading || _isLoadingMore || !_hasMore) return;

    final token = _requestToken;
    final nextPage = _page + 1;
    _isLoadingMore = true;
    _safeNotify();

    try {
      final url =
          '${ApiConstants.exploreFeed}?page=$nextPage&limit=$_pageLimit&filter=$_filter&sort=$_sort';
      final response = await _apiClient.get(url);
      if (_disposed || token != _requestToken) return;

      final rawList = response['data'];
      if (rawList is List) {
        final existingKeys = _items.map((item) => item.uniqueKey).toSet();
        final incoming = rawList
            .whereType<Map>()
            .map(
              (item) =>
                  ExploreItemModel.fromJson(Map<String, dynamic>.from(item)),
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
      debugPrint('fetchMoreExplore warning: $e');
    } finally {
      if (!_disposed && token == _requestToken) {
        _isLoadingMore = false;
        _safeNotify();
      }
    }
  }

  Future<void> setFilter(String newFilter) async {
    final normalized = newFilter.trim().toLowerCase();
    if (!_validFilters.contains(normalized)) return;
    if (_filter == normalized && _items.isNotEmpty) return;

    _filter = normalized;
    _items = [];
    await fetchExplore(refresh: true);
  }

  Future<void> setSort(String newSort) async {
    final normalized = newSort.trim().toLowerCase();
    if (!_validSorts.contains(normalized)) return;
    if (_sort == normalized && _items.isNotEmpty) return;

    _sort = normalized;
    _items = [];
    await fetchExplore(refresh: true);
  }

  void syncPost(PostModel updatedPost) {
    if (_disposed) return;
    var changed = false;
    _items = _items.map((item) {
      if (item.isPost && item.post!.id == updatedPost.id) {
        changed = true;
        return item.copyWith(post: updatedPost);
      }
      return item;
    }).toList();
    if (changed) _safeNotify();
  }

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

  void syncReel(ReelModel updatedReel) {
    if (_disposed) return;
    var changed = false;
    _items = _items.map((item) {
      if (item.isReel && item.reel!.id == updatedReel.id) {
        changed = true;
        return item.copyWith(reel: updatedReel);
      }
      return item;
    }).toList();
    if (changed) _safeNotify();
  }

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

  void clear() {
    _requestToken++;
    _items = [];
    _isLoading = false;
    _isLoadingMore = false;
    _hasMore = true;
    _page = 1;
    _filter = 'all';
    _sort = 'popular';
    _errorMessage = null;
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    _requestToken++;
    super.dispose();
  }
}
