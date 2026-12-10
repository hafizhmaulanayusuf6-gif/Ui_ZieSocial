import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/reel_model.dart';

// ViewModel untuk feed Reels, unggahan video, like, repost, view, dan komentar reel.
class ReelViewModel extends ChangeNotifier {
  static const int _pageLimit = 5;
  static const int maxVideoBytes = 30 * 1024 * 1024;
  static const int maxCaptionLength = 2000;
  static const int maxCommentLength = 1000;

  final ApiClient _apiClient;

  ReelViewModel(this._apiClient);

  List<ReelModel> _reels = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int? _nextCursor;
  bool _isUploading = false;
  double _uploadProgress = 0.0;
  String? _errorMessage;

  final Set<int> _likingReelIds = {};
  final Set<int> _repostingReelIds = {};
  final Set<int> _viewedReelIds = {};
  final Map<int, List<ReelCommentModel>> _commentsByReel = {};
  final Set<int> _loadingCommentReelIds = {};

  List<ReelModel> get reels => _reels;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;
  bool get isUploading => _isUploading;
  double get uploadProgress => _uploadProgress;
  String? get errorMessage => _errorMessage;
  bool get isLoadingComments => _loadingCommentReelIds.isNotEmpty;

  bool isLoadingCommentsFor(int reelId) =>
      _loadingCommentReelIds.contains(reelId);

  bool isReposting(int reelId) => _repostingReelIds.contains(reelId);

  List<ReelCommentModel> commentsFor(int reelId) =>
      _commentsByReel[reelId] ?? const [];

  bool get _hasAuthToken =>
      _apiClient.authToken != null && _apiClient.authToken!.isNotEmpty;

  // Memuat halaman awal feed Reels dari backend.
  Future<void> fetchReels({int? userId, bool refresh = false}) async {
    if (_isLoading) return;
    if (!_hasAuthToken && (userId == null || userId < 1)) return;

    _isLoading = true;
    _errorMessage = null;
    if (refresh) {
      _isLoadingMore = false;
    }
    notifyListeners();

    try {
      final queryParams = <String>['limit=$_pageLimit'];
      if (userId != null && userId > 0) {
        queryParams.add('user_id=$userId');
      }

      final res = await _apiClient.get(
        '${ApiConstants.reelsFeed}?${queryParams.join('&')}',
      );

      final rawList = res['data'];
      final items = rawList is List
          ? rawList
                .whereType<Map>()
                .map(
                  (item) => ReelModel.fromJson(Map<String, dynamic>.from(item)),
                )
                .where((r) => r.id > 0)
                .toList()
          : <ReelModel>[];

      _reels = items;
      _hasMore = res['has_more'] == true;
      _nextCursor = int.tryParse('${res['next_cursor'] ?? ''}');
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Memuat batch Reels selanjutnya menggunakan cursor paginasi.
  Future<void> fetchMoreReels({int? userId}) async {
    if (_isLoading || _isLoadingMore || !_hasMore || _nextCursor == null) {
      return;
    }
    if (!_hasAuthToken && (userId == null || userId < 1)) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      final queryParams = <String>['limit=$_pageLimit', 'cursor=$_nextCursor'];
      if (userId != null && userId > 0) {
        queryParams.add('user_id=$userId');
      }

      final res = await _apiClient.get(
        '${ApiConstants.reelsFeed}?${queryParams.join('&')}',
      );

      final rawList = res['data'];
      final incoming = rawList is List
          ? rawList
                .whereType<Map>()
                .map(
                  (item) => ReelModel.fromJson(Map<String, dynamic>.from(item)),
                )
                .where((r) => r.id > 0)
                .toList()
          : <ReelModel>[];

      final existingIds = _reels.map((r) => r.id).toSet();
      for (final item in incoming) {
        if (existingIds.add(item.id)) {
          _reels.add(item);
        }
      }

      _hasMore = res['has_more'] == true;
      _nextCursor = int.tryParse('${res['next_cursor'] ?? ''}');
    } catch (e) {
      debugPrint('fetchMoreReels warning: $e');
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  // Memvalidasi dan mengunggah video Reel via Cloudinary signed upload atau upload langsung.
  Future<bool> createReel({
    required String videoPath,
    String? thumbnailPath,
    String caption = '',
    int durationSec = 0,
  }) async {
    if (_isUploading) return false;
    if (!_hasAuthToken) {
      _errorMessage = 'Sesi login tidak ditemukan. Silakan login kembali.';
      notifyListeners();
      return false;
    }

    final cleanVideoPath = videoPath.trim();
    if (cleanVideoPath.isEmpty) {
      _errorMessage = 'File video wajib dipilih.';
      notifyListeners();
      return false;
    }

    final videoFile = File(cleanVideoPath);
    if (!await videoFile.exists()) {
      _errorMessage = 'File video tidak ditemukan di perangkat.';
      notifyListeners();
      return false;
    }

    final videoSize = await videoFile.length();
    if (videoSize < 1 || videoSize > maxVideoBytes) {
      _errorMessage = 'Ukuran video maksimal 30 MB.';
      notifyListeners();
      return false;
    }

    final cleanCaption = caption.trim();
    if (cleanCaption.runes.length > maxCaptionLength) {
      _errorMessage =
          'Caption terlalu panjang (maksimal $maxCaptionLength karakter).';
      notifyListeners();
      return false;
    }

    final clampedDuration = durationSec.clamp(0, 120);

    _isUploading = true;
    _uploadProgress = 0.0;
    _errorMessage = null;
    notifyListeners();

    try {
      final sigRes = await _apiClient.post(
        ApiConstants.reelUploadSignature,
        body: const {},
      );

      final isCloudinaryEnabled = sigRes['enabled'] == true;
      final uploadUrl = (sigRes['upload_url'] ?? '').toString().trim();
      final apiKey = (sigRes['api_key'] ?? '').toString().trim();
      final timestamp = (sigRes['timestamp'] ?? '').toString().trim();
      final folder = (sigRes['folder'] ?? '').toString().trim();
      final signature = (sigRes['signature'] ?? '').toString().trim();

      final Map<String, dynamic> res;
      if (isCloudinaryEnabled &&
          uploadUrl.isNotEmpty &&
          apiKey.isNotEmpty &&
          timestamp.isNotEmpty &&
          folder.isNotEmpty &&
          signature.isNotEmpty) {
        final cloudRes = await _apiClient.upload(
          uploadUrl,
          filePath: cleanVideoPath,
          fieldName: 'file',
          fields: {
            'api_key': apiKey,
            'timestamp': timestamp,
            'folder': folder,
            'signature': signature,
          },
          includeAuthHeader: false,
          includeNgrokHeader: false,
          onSendProgress: (progress) {
            _uploadProgress = (progress * 0.90).clamp(0.0, 0.90);
            notifyListeners();
          },
        );

        final secureUrl = (cloudRes['secure_url'] ?? '').toString().trim();
        if (secureUrl.isEmpty) {
          throw Exception('Cloudinary tidak mengembalikan URL video.');
        }

        final cloudDuration = double.tryParse(
          '${cloudRes['duration'] ?? ''}',
        )?.round();
        final resolvedDuration = clampedDuration > 0
            ? clampedDuration
            : (cloudDuration ?? 0).clamp(0, 120);

        _uploadProgress = 0.95;
        notifyListeners();

        res = await _apiClient.post(
          ApiConstants.reelCreate,
          body: {
            'video_url': secureUrl,
            'caption': cleanCaption,
            'duration_sec': resolvedDuration,
          },
        );
        _uploadProgress = 1.0;
      } else {
        final extraFiles = <String, String>{};
        final cleanThumbPath = thumbnailPath?.trim() ?? '';
        if (cleanThumbPath.isNotEmpty && await File(cleanThumbPath).exists()) {
          extraFiles['thumbnail'] = cleanThumbPath;
        }

        res = await _apiClient.upload(
          ApiConstants.reelCreate,
          filePath: cleanVideoPath,
          fieldName: 'video',
          extraFiles: extraFiles.isEmpty ? null : extraFiles,
          fields: {
            'caption': cleanCaption,
            'duration_sec': clampedDuration.toString(),
          },
          onSendProgress: (progress) {
            _uploadProgress = progress;
            notifyListeners();
          },
        );
      }

      final rawReel = res['data'];
      if (rawReel is Map) {
        final created = ReelModel.fromJson(Map<String, dynamic>.from(rawReel));
        if (created.id > 0) {
          _reels.removeWhere((r) => r.id == created.id);
          _reels.insert(0, created);
        }
      }
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isUploading = false;
      _uploadProgress = 0.0;
      notifyListeners();
    }
  }

  // Melakukan toggle like/unlike pada reel secara optimistis dengan rollback jika gagal.
  Future<Map<String, dynamic>?> toggleLike(
    int reelId, {
    ReelModel? fallbackReel,
  }) async {
    if (reelId < 1 || _likingReelIds.contains(reelId) || !_hasAuthToken) {
      return null;
    }

    final index = _reels.indexWhere((r) => r.id == reelId);
    if (index == -1 && fallbackReel == null) return null;

    final previous = index != -1 ? _reels[index] : fallbackReel!;
    final nextLiked = !previous.isLiked;
    final nextCount = nextLiked
        ? previous.likesCount + 1
        : (previous.likesCount > 0 ? previous.likesCount - 1 : 0);

    _likingReelIds.add(reelId);
    if (index != -1) {
      _reels[index] = previous.copyWith(
        isLiked: nextLiked,
        likesCount: nextCount,
      );
      notifyListeners();
    }

    try {
      final endpoint = nextLiked
          ? ApiConstants.reelLike
          : ApiConstants.reelUnlike;
      final res = await _apiClient.post(endpoint, body: {'reel_id': reelId});

      final serverLiked = res.containsKey('is_liked')
          ? (res['is_liked'] == true ||
                res['is_liked'] == 1 ||
                res['is_liked'] == '1')
          : nextLiked;
      final serverCount =
          int.tryParse('${res['like_count'] ?? ''}') ?? nextCount;

      final currentIdx = _reels.indexWhere((r) => r.id == reelId);
      if (currentIdx != -1) {
        _reels[currentIdx] = _reels[currentIdx].copyWith(
          isLiked: serverLiked,
          likesCount: serverCount,
        );
        notifyListeners();
      }
      _errorMessage = null;
      return {'is_liked': serverLiked, 'like_count': serverCount};
    } catch (e) {
      final currentIdx = _reels.indexWhere((r) => r.id == reelId);
      if (currentIdx != -1) {
        _reels[currentIdx] = previous;
      }
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return null;
    } finally {
      _likingReelIds.remove(reelId);
    }
  }

  // Melakukan toggle repost pada reel secara optimistis dengan rollback jika gagal.
  Future<Map<String, dynamic>?> toggleRepost(
    int reelId, {
    ReelModel? fallbackReel,
  }) async {
    if (reelId < 1 || _repostingReelIds.contains(reelId) || !_hasAuthToken) {
      return null;
    }

    final index = _reels.indexWhere((r) => r.id == reelId);
    if (index == -1 && fallbackReel == null) return null;

    final previous = index != -1 ? _reels[index] : fallbackReel!;
    final nextReposted = !previous.isReposted;
    final nextCount = nextReposted
        ? previous.repostsCount + 1
        : (previous.repostsCount > 0 ? previous.repostsCount - 1 : 0);

    _repostingReelIds.add(reelId);
    if (index != -1) {
      _reels[index] = previous.copyWith(
        isReposted: nextReposted,
        repostsCount: nextCount,
      );
    }
    notifyListeners();

    try {
      final res = await _apiClient.post(
        ApiConstants.repostToggle,
        body: {'target_type': 'reel', 'target_id': reelId},
      );

      final serverReposted = res.containsKey('is_reposted')
          ? (res['is_reposted'] == true ||
                res['is_reposted'] == 1 ||
                res['is_reposted'] == '1')
          : nextReposted;
      final serverCount =
          int.tryParse('${res['repost_count'] ?? ''}') ?? nextCount;

      final currentIdx = _reels.indexWhere((r) => r.id == reelId);
      if (currentIdx != -1) {
        _reels[currentIdx] = _reels[currentIdx].copyWith(
          isReposted: serverReposted,
          repostsCount: serverCount,
        );
      }
      _errorMessage = null;
      return {'is_reposted': serverReposted, 'repost_count': serverCount};
    } catch (e) {
      final currentIdx = _reels.indexWhere((r) => r.id == reelId);
      if (currentIdx != -1) {
        _reels[currentIdx] = _reels[currentIdx].copyWith(
          isReposted: previous.isReposted,
          repostsCount: previous.repostsCount,
        );
      }
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _repostingReelIds.remove(reelId);
      notifyListeners();
    }
  }

  // Mencatat penayangan reel sekali per sesi dan menyinkronkan jumlah tayangan.
  Future<void> recordView(int reelId) async {
    if (reelId < 1 || _viewedReelIds.contains(reelId)) return;
    _viewedReelIds.add(reelId);

    try {
      final res = await _apiClient.post(
        ApiConstants.reelView,
        body: {'reel_id': reelId},
      );
      final updatedViews = int.tryParse('${res['views_count'] ?? ''}');
      if (updatedViews != null) {
        final index = _reels.indexWhere((r) => r.id == reelId);
        if (index != -1) {
          _reels[index] = _reels[index].copyWith(viewsCount: updatedViews);
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('recordView warning: $e');
    }
  }

  // Menghapus reel dari server beserta cache komentarnya secara lokal.
  Future<bool> deleteReel(int reelId) async {
    if (reelId < 1 || !_hasAuthToken) return false;

    try {
      await _apiClient.post(ApiConstants.reelDelete, body: {'reel_id': reelId});
      _reels.removeWhere((r) => r.id == reelId);
      _commentsByReel.remove(reelId);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  // Mengambil detail satu reel berdasarkan ID dari backend.
  Future<ReelModel?> fetchReelDetail(int reelId, {int? userId}) async {
    if (reelId < 1) return null;

    try {
      final queryParams = <String>['reel_id=$reelId'];
      if (userId != null && userId > 0) {
        queryParams.add('user_id=$userId');
      }

      final res = await _apiClient.get(
        '${ApiConstants.reelDetail}?${queryParams.join('&')}',
      );
      if (res['data'] is Map) {
        return ReelModel.fromJson(
          Map<String, dynamic>.from(res['data'] as Map),
        );
      }
      return null;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  // Mengambil daftar komentar untuk satu reel dan menyelaraskan jumlah komentarnya.
  Future<void> fetchComments(int reelId) async {
    if (reelId < 1 || _loadingCommentReelIds.contains(reelId)) return;

    _loadingCommentReelIds.add(reelId);
    notifyListeners();

    try {
      final res = await _apiClient.get(
        '${ApiConstants.reelComments}?reel_id=$reelId',
      );
      final rawList = res['data'];
      final parsed = rawList is List
          ? rawList
                .whereType<Map>()
                .map(
                  (item) => ReelCommentModel.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .where((c) => c.id > 0)
                .toList()
          : <ReelCommentModel>[];

      _commentsByReel[reelId] = parsed;

      final serverCount =
          int.tryParse('${res['comment_count'] ?? ''}') ?? parsed.length;
      _syncCommentCount(reelId, serverCount);
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _loadingCommentReelIds.remove(reelId);
      notifyListeners();
    }
  }

  // Mengirim komentar baru ke sebuah reel dan menambahkannya ke cache lokal.
  Future<bool> addComment({required int reelId, required String text}) async {
    if (!_hasAuthToken || reelId < 1) return false;

    final cleanText = text.trim();
    if (cleanText.isEmpty) {
      _errorMessage = 'Komentar tidak boleh kosong.';
      notifyListeners();
      return false;
    }
    if (cleanText.runes.length > maxCommentLength) {
      _errorMessage =
          'Komentar terlalu panjang (maksimal $maxCommentLength karakter).';
      notifyListeners();
      return false;
    }

    try {
      final res = await _apiClient.post(
        ApiConstants.reelCommentCreate,
        body: {'reel_id': reelId, 'text': cleanText},
      );

      final rawComment = res['comment'];
      if (rawComment is Map) {
        final comment = ReelCommentModel.fromJson(
          Map<String, dynamic>.from(rawComment),
        );
        if (comment.id > 0) {
          final list = _commentsByReel.putIfAbsent(reelId, () => []);
          if (!list.any((c) => c.id == comment.id)) {
            list.add(comment);
          }
        }
      }

      final serverCount = int.tryParse('${res['comment_count'] ?? ''}');
      if (serverCount != null) {
        _syncCommentCount(reelId, serverCount);
      } else {
        final idx = _reels.indexWhere((r) => r.id == reelId);
        if (idx != -1) {
          _syncCommentCount(reelId, _reels[idx].commentsCount + 1);
        }
      }
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  // Menghapus komentar tertentu pada reel dari server dan cache lokal.
  Future<bool> deleteComment({
    required int reelId,
    required int commentId,
  }) async {
    if (!_hasAuthToken || reelId < 1 || commentId < 1) return false;

    try {
      final res = await _apiClient.post(
        ApiConstants.reelCommentDelete,
        body: {'comment_id': commentId},
      );

      _commentsByReel[reelId]?.removeWhere((c) => c.id == commentId);
      final serverCount = int.tryParse('${res['comment_count'] ?? ''}');
      if (serverCount != null) {
        _syncCommentCount(reelId, serverCount);
      } else {
        final idx = _reels.indexWhere((r) => r.id == reelId);
        if (idx != -1 && _reels[idx].commentsCount > 0) {
          _syncCommentCount(reelId, _reels[idx].commentsCount - 1);
        }
      }
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  // Memastikan reel tertentu tersedia di daftar lokal (misal dari deep link atau profil).
  void ensureReelLoaded(ReelModel reel) {
    if (reel.id < 1) return;
    final exists = _reels.any((r) => r.id == reel.id);
    if (!exists) {
      _reels.insert(0, reel);
      notifyListeners();
    }
  }

  // Memperbarui jumlah komentar reel tertentu di daftar feed lokal.
  void _syncCommentCount(int reelId, int count) {
    final index = _reels.indexWhere((r) => r.id == reelId);
    if (index != -1) {
      _reels[index] = _reels[index].copyWith(commentsCount: count);
    }
  }

  // Mereset seluruh state Reels, unggahan, dan cache komentar saat logout.
  void clear() {
    _reels = [];
    _isLoading = false;
    _isLoadingMore = false;
    _hasMore = false;
    _nextCursor = null;
    _isUploading = false;
    _uploadProgress = 0.0;
    _errorMessage = null;
    _likingReelIds.clear();
    _repostingReelIds.clear();
    _viewedReelIds.clear();
    _commentsByReel.clear();
    _loadingCommentReelIds.clear();
    notifyListeners();
  }
}
