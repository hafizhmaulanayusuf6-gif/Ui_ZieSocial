import 'package:flutter/foundation.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/post_model.dart';

// ViewModel untuk mengelola feed postingan, bookmark tersimpan, interaksi, dan event realtime.
class PostViewModel extends ChangeNotifier {
  final ApiClient _apiClient;

  PostViewModel(this._apiClient);

  List<PostModel> _posts = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int? _nextCursor;
  String? _errorMessage;

  final Set<int> _postsBeingLiked = {};
  final Set<int> _postsBeingSaved = {};
  final Set<int> _repostingPostIds = {};

  bool isReposting(int postId) => _repostingPostIds.contains(postId);

  List<PostModel> _savedPosts = [];
  bool _isLoadingSaved = false;
  bool _hasLoadedSavedOnce = false;
  String? _savedErrorMessage;

  List<PostModel> get posts => _posts;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;
  String? get errorMessage => _errorMessage;

  List<PostModel> get savedPosts => _savedPosts;
  bool get isLoadingSaved => _isLoadingSaved;
  bool get hasLoadedSavedOnce => _hasLoadedSavedOnce;
  String? get savedErrorMessage => _savedErrorMessage;

  // Memuat halaman pertama feed postingan untuk user aktif.
  Future<void> fetchPosts({required int userId, bool refresh = false}) async {
    if (refresh) {
      _hasMore = true;
      _nextCursor = null;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.get(
        '${ApiConstants.posts}?user_id=$userId&limit=15',
      );

      final rawPosts = response['data'];

      if (rawPosts is! List) {
        throw const FormatException(
          'Respons API tidak memiliki daftar data postingan.',
        );
      }

      _posts = rawPosts.map((item) {
        if (item is! Map) {
          throw const FormatException('Format data postingan tidak valid.');
        }

        return PostModel.fromJson(Map<String, dynamic>.from(item));
      }).toList();

      _hasMore = response['has_more'] == true;
      _nextCursor = int.tryParse('${response['next_cursor'] ?? ''}');
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Memuat batch postingan berikutnya menggunakan cursor untuk infinite scroll.
  Future<void> fetchMorePosts({required int userId}) async {
    if (_isLoading || _isLoadingMore || !_hasMore) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      final cursorParam = _nextCursor != null && _nextCursor! > 0
          ? '&cursor=$_nextCursor'
          : (_posts.isNotEmpty ? '&cursor=${_posts.last.id}' : '');

      final response = await _apiClient.get(
        '${ApiConstants.posts}?user_id=$userId&limit=15$cursorParam',
      );

      final rawPosts = response['data'];

      if (rawPosts is List) {
        final newPosts = rawPosts.map((item) {
          return PostModel.fromJson(Map<String, dynamic>.from(item as Map));
        }).toList();

        // Hindari duplikasi postingan
        for (final post in newPosts) {
          if (!_posts.any((p) => p.id == post.id)) {
            _posts.add(post);
          }
        }

        _hasMore = response['has_more'] == true;
        _nextCursor =
            int.tryParse('${response['next_cursor'] ?? ''}') ??
            (_posts.isNotEmpty ? _posts.last.id : null);
      }
    } catch (e) {
      debugPrint('Error fetching more posts: $e');
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  // Mengambil daftar postingan yang telah disimpan (bookmark) oleh pengguna.
  Future<void> fetchSavedPosts({required int userId}) async {
    if (userId < 1) return;

    _isLoadingSaved = true;
    _savedErrorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.get(
        '${ApiConstants.savedPosts}?user_id=$userId',
      );

      final rawPosts = response['data'];

      if (rawPosts is! List) {
        throw const FormatException(
          'Respons API tidak memiliki daftar data postingan tersimpan.',
        );
      }

      _savedPosts = rawPosts.map((item) {
        if (item is! Map) {
          throw const FormatException(
            'Format data postingan tersimpan tidak valid.',
          );
        }

        return PostModel.fromJson(Map<String, dynamic>.from(item));
      }).toList();
      _hasLoadedSavedOnce = true;
    } catch (e) {
      _savedErrorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoadingSaved = false;
      notifyListeners();
    }
  }

  // Menyimpan atau membatalkan simpan postingan serta menyelaraskan daftar bookmark.
  Future<bool> toggleSave({
    required int userId,
    required int postId,
    PostModel? fallbackPost,
  }) async {
    if (userId < 1 || _postsBeingSaved.contains(postId)) {
      return false;
    }

    final postIndex = _posts.indexWhere((post) => post.id == postId);
    final savedIndex = _savedPosts.indexWhere((post) => post.id == postId);

    if (postIndex == -1 && savedIndex == -1 && fallbackPost == null) {
      return false;
    }

    final targetPost = postIndex != -1
        ? _posts[postIndex]
        : (savedIndex != -1 ? _savedPosts[savedIndex] : fallbackPost!);
    final willSave = !targetPost.isSaved;

    _postsBeingSaved.add(postId);

    try {
      final endpoint = willSave
          ? ApiConstants.savePost
          : ApiConstants.unsavePost;

      final response = await _apiClient.post(
        endpoint,
        body: {'user_id': userId, 'post_id': postId},
      );

      final newIsSaved =
          response['is_saved'] == true ||
          response['is_saved'] == 1 ||
          response['is_saved'] == '1' ||
          (response['message'] != null && willSave);

      final currentPostIdx = _posts.indexWhere((post) => post.id == postId);
      final currentSavedIdx = _savedPosts.indexWhere(
        (post) => post.id == postId,
      );

      if (currentPostIdx != -1) {
        _posts[currentPostIdx] = _posts[currentPostIdx].copyWith(
          isSaved: newIsSaved,
        );
      }

      if (newIsSaved) {
        if (currentSavedIdx != -1) {
          _savedPosts[currentSavedIdx] = _savedPosts[currentSavedIdx].copyWith(
            isSaved: true,
          );
        } else if (_hasLoadedSavedOnce) {
          final postToSave = currentPostIdx != -1
              ? _posts[currentPostIdx]
              : targetPost;
          _savedPosts.insert(0, postToSave.copyWith(isSaved: true));
        }
      } else {
        _savedPosts.removeWhere((post) => post.id == postId);
      }

      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _postsBeingSaved.remove(postId);
      notifyListeners();
    }
  }

  // Melakukan like atau unlike postingan serta memperbarui jumlah suka.
  Future<bool> toggleLike({
    required int userId,
    required int postId,
    PostModel? fallbackPost,
  }) async {
    if (userId < 1 || _postsBeingLiked.contains(postId)) {
      return false;
    }

    final index = _posts.indexWhere((post) => post.id == postId);
    final savedIndex = _savedPosts.indexWhere((post) => post.id == postId);

    if (index == -1 && savedIndex == -1 && fallbackPost == null) {
      return false;
    }

    final post = index != -1
        ? _posts[index]
        : (savedIndex != -1 ? _savedPosts[savedIndex] : fallbackPost!);
    _postsBeingLiked.add(postId);

    try {
      final endpoint = post.isLiked ? ApiConstants.unlike : ApiConstants.like;

      final response = await _apiClient.post(
        endpoint,
        body: {'user_id': userId, 'post_id': postId},
      );

      final newIsLiked =
          response['is_liked'] == true ||
          response['is_liked'] == 1 ||
          response['is_liked'] == '1';

      final newLikesCount =
          int.tryParse('${response['like_count'] ?? post.likesCount}') ??
          (post.likesCount + (newIsLiked ? 1 : -1)).clamp(0, 999999);

      if (index != -1) {
        _posts[index] = _posts[index].copyWith(
          isLiked: newIsLiked,
          likesCount: newLikesCount,
        );
      }

      if (savedIndex != -1) {
        _savedPosts[savedIndex] = _savedPosts[savedIndex].copyWith(
          isLiked: newIsLiked,
          likesCount: newLikesCount,
        );
      }

      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _postsBeingLiked.remove(postId);
      notifyListeners();
    }
  }

  // Melakukan toggle repost postingan secara optimistis dengan rollback jika gagal.
  Future<Map<String, dynamic>?> toggleRepost({
    required int postId,
    PostModel? fallbackPost,
  }) async {
    if (postId < 1 || _repostingPostIds.contains(postId)) {
      return null;
    }

    final index = _posts.indexWhere((post) => post.id == postId);
    final savedIndex = _savedPosts.indexWhere((post) => post.id == postId);

    if (index == -1 && savedIndex == -1 && fallbackPost == null) {
      return null;
    }

    final previous = index != -1
        ? _posts[index]
        : (savedIndex != -1 ? _savedPosts[savedIndex] : fallbackPost!);

    final nextReposted = !previous.isReposted;
    final nextCount = nextReposted
        ? previous.repostsCount + 1
        : (previous.repostsCount > 0 ? previous.repostsCount - 1 : 0);

    _repostingPostIds.add(postId);
    if (index != -1) {
      _posts[index] = _posts[index].copyWith(
        isReposted: nextReposted,
        repostsCount: nextCount,
      );
    }
    if (savedIndex != -1) {
      _savedPosts[savedIndex] = _savedPosts[savedIndex].copyWith(
        isReposted: nextReposted,
        repostsCount: nextCount,
      );
    }
    notifyListeners();

    try {
      final response = await _apiClient.post(
        ApiConstants.repostToggle,
        body: {'target_type': 'post', 'target_id': postId},
      );

      final serverReposted = response.containsKey('is_reposted')
          ? (response['is_reposted'] == true ||
                response['is_reposted'] == 1 ||
                response['is_reposted'] == '1')
          : nextReposted;
      final serverCount =
          int.tryParse('${response['repost_count'] ?? ''}') ?? nextCount;

      final currentIdx = _posts.indexWhere((post) => post.id == postId);
      if (currentIdx != -1) {
        _posts[currentIdx] = _posts[currentIdx].copyWith(
          isReposted: serverReposted,
          repostsCount: serverCount,
        );
      }
      final currentSavedIdx = _savedPosts.indexWhere(
        (post) => post.id == postId,
      );
      if (currentSavedIdx != -1) {
        _savedPosts[currentSavedIdx] = _savedPosts[currentSavedIdx].copyWith(
          isReposted: serverReposted,
          repostsCount: serverCount,
        );
      }
      _errorMessage = null;
      return {'is_reposted': serverReposted, 'repost_count': serverCount};
    } catch (e) {
      final currentIdx = _posts.indexWhere((post) => post.id == postId);
      if (currentIdx != -1) {
        _posts[currentIdx] = _posts[currentIdx].copyWith(
          isReposted: previous.isReposted,
          repostsCount: previous.repostsCount,
        );
      }
      final currentSavedIdx = _savedPosts.indexWhere(
        (post) => post.id == postId,
      );
      if (currentSavedIdx != -1) {
        _savedPosts[currentSavedIdx] = _savedPosts[currentSavedIdx].copyWith(
          isReposted: previous.isReposted,
          repostsCount: previous.repostsCount,
        );
      }
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _repostingPostIds.remove(postId);
      notifyListeners();
    }
  }

  // Memperbarui teks caption postingan di server dan state lokal.
  Future<bool> updateCaption({
    required int userId,
    required int postId,
    required String newCaption,
  }) async {
    if (userId < 1 || postId < 1) return false;

    final index = _posts.indexWhere((post) => post.id == postId);
    final savedIndex = _savedPosts.indexWhere((post) => post.id == postId);

    try {
      final response = await _apiClient.post(
        ApiConstants.updatePost,
        body: {'user_id': userId, 'post_id': postId, 'caption': newCaption},
      );

      final updatedCaption = response['caption']?.toString() ?? newCaption;

      if (index != -1) {
        _posts[index] = _posts[index].copyWith(caption: updatedCaption);
      }
      if (savedIndex != -1) {
        _savedPosts[savedIndex] = _savedPosts[savedIndex].copyWith(
          caption: updatedCaption,
        );
      }

      _errorMessage = null;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  // Menghapus postingan dari server serta mengeluarkannya dari feed dan bookmark.
  Future<bool> deletePost({required int userId, required int postId}) async {
    if (userId < 1 || postId < 1) return false;

    try {
      await _apiClient.post(
        ApiConstants.deletePost,
        body: {'user_id': userId, 'post_id': postId},
      );

      _posts.removeWhere((post) => post.id == postId);
      _savedPosts.removeWhere((post) => post.id == postId);
      _errorMessage = null;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  // Menyesuaikan jumlah komentar lokal pada feed dan daftar tersimpan.
  void updateCommentCount({required int postId, required int delta}) {
    final index = _posts.indexWhere((post) => post.id == postId);
    if (index != -1) {
      final currentCount = _posts[index].commentsCount;
      final newCount = (currentCount + delta) < 0 ? 0 : currentCount + delta;
      _posts[index] = _posts[index].copyWith(commentsCount: newCount);
    }

    final savedIndex = _savedPosts.indexWhere((post) => post.id == postId);
    if (savedIndex != -1) {
      final currentCount = _savedPosts[savedIndex].commentsCount;
      final newCount = (currentCount + delta) < 0 ? 0 : currentCount + delta;
      _savedPosts[savedIndex] = _savedPosts[savedIndex].copyWith(
        commentsCount: newCount,
      );
    }

    notifyListeners();
  }

  // --- Realtime Pusher Handlers ---

  // Menyisipkan postingan baru di urutan teratas feed saat menerima event realtime.
  void handleRealtimePostCreated(Map<String, dynamic> data) {
    try {
      final post = PostModel.fromJson(data);
      if (!_posts.any((p) => p.id == post.id)) {
        _posts.insert(0, post);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Failed to handle realtime post-created: $e');
    }
  }

  // Menghapus postingan dari daftar lokal saat menerima event realtime penghapusan.
  void handleRealtimePostDeleted(int postId) {
    _posts.removeWhere((p) => p.id == postId);
    _savedPosts.removeWhere((p) => p.id == postId);
    notifyListeners();
  }

  // Memperbarui status dan jumlah like postingan dari event realtime Pusher.
  void handleRealtimePostLiked(
    int postId,
    int userId,
    int likesCount,
    int currentUserId,
  ) {
    final isCurrentUser = userId == currentUserId;
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index != -1) {
      _posts[index] = _posts[index].copyWith(
        likesCount: likesCount,
        isLiked: isCurrentUser ? true : _posts[index].isLiked,
      );
    }
    final savedIndex = _savedPosts.indexWhere((p) => p.id == postId);
    if (savedIndex != -1) {
      _savedPosts[savedIndex] = _savedPosts[savedIndex].copyWith(
        likesCount: likesCount,
        isLiked: isCurrentUser ? true : _savedPosts[savedIndex].isLiked,
      );
    }
    notifyListeners();
  }

  // Memperbarui status dan jumlah unlike postingan dari event realtime Pusher.
  void handleRealtimePostUnliked(
    int postId,
    int userId,
    int likesCount,
    int currentUserId,
  ) {
    final isCurrentUser = userId == currentUserId;
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index != -1) {
      _posts[index] = _posts[index].copyWith(
        likesCount: likesCount,
        isLiked: isCurrentUser ? false : _posts[index].isLiked,
      );
    }
    final savedIndex = _savedPosts.indexWhere((p) => p.id == postId);
    if (savedIndex != -1) {
      _savedPosts[savedIndex] = _savedPosts[savedIndex].copyWith(
        likesCount: likesCount,
        isLiked: isCurrentUser ? false : _savedPosts[savedIndex].isLiked,
      );
    }
    notifyListeners();
  }

  // Memperbarui jumlah komentar postingan dari event realtime Pusher.
  void handleRealtimeCommentCount(int postId, int commentCount) {
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index != -1) {
      _posts[index] = _posts[index].copyWith(commentsCount: commentCount);
    }
    final savedIndex = _savedPosts.indexWhere((p) => p.id == postId);
    if (savedIndex != -1) {
      _savedPosts[savedIndex] = _savedPosts[savedIndex].copyWith(
        commentsCount: commentCount,
      );
    }
    notifyListeners();
  }

  // Mereset seluruh state feed, bookmark, dan aksi yang sedang berjalan.
  void clear() {
    _posts = [];
    _savedPosts = [];
    _isLoading = false;
    _isLoadingMore = false;
    _isLoadingSaved = false;
    _hasLoadedSavedOnce = false;
    _hasMore = true;
    _nextCursor = null;
    _errorMessage = null;
    _savedErrorMessage = null;
    _postsBeingLiked.clear();
    _postsBeingSaved.clear();
    _repostingPostIds.clear();
    notifyListeners();
  }
}
