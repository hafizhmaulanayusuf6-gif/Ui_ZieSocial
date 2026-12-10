import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/reel_model.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/model/user_profile_model.dart';

// ViewModel untuk mengelola data profil pengguna, edit profil, follow, dan sinkronisasi konten.
class ProfileViewModel extends ChangeNotifier {
  final ApiClient _apiClient;

  ProfileViewModel(this._apiClient);

  // ─── State profil (untuk halaman profil yang di-push) ─────────────────
  UserProfileModel? _profile;
  bool _isLoading = false;
  String? _errorMessage;

  UserProfileModel? get profile => _profile;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  // ─── State profil milik sendiri (terisolasi untuk tab Profile utama) ──
  UserProfileModel? _ownProfile;
  bool _isLoadingOwnProfile = false;
  String? _ownProfileError;

  UserProfileModel? get ownProfile => _ownProfile;
  bool get isLoadingOwnProfile => _isLoadingOwnProfile;
  String? get ownProfileError => _ownProfileError;

  // ─── State daftar followers / following ──────────────────────────────
  List<UserSummaryModel> _followList = [];
  bool _isLoadingFollowList = false;
  String? _followListError;

  List<UserSummaryModel> get followList => _followList;
  bool get isLoadingFollowList => _isLoadingFollowList;
  String? get followListError => _followListError;

  // ─── State tombol follow (mencegah double-tap) ───────────────────────
  bool _isTogglingFollow = false;
  bool get isTogglingFollow => _isTogglingFollow;

  // ─── State edit profil ───────────────────────────────────────────────
  bool _isUpdatingProfile = false;
  String? _updateError;
  bool get isUpdatingProfile => _isUpdatingProfile;
  String? get updateError => _updateError;

  // Menghapus pesan error edit profil agar tidak tampil ulang di form.
  void clearUpdateError() {
    if (_updateError != null) {
      _updateError = null;
      notifyListeners();
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  /// Ambil profil pengguna beserta postingannya.
  /// [profileId]  : id profil yang ingin dilihat.
  /// [viewerId]   : id pengguna yang sedang login (untuk cek is_following).
  Future<void> fetchProfile({
    required int profileId,
    required int viewerId,
  }) async {
    if (profileId < 1) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.get(
        '${ApiConstants.userProfile}?profile_id=$profileId&viewer_id=$viewerId',
      );

      _profile = UserProfileModel.fromJson(Map<String, dynamic>.from(response));
      if (profileId == viewerId) {
        _ownProfile = _profile;
      }
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Ambil profil milik pengguna yang sedang login untuk tab Profile utama.
  Future<void> fetchOwnProfile({
    required int userId,
    bool silent = false,
  }) async {
    if (userId < 1) return;

    if (_ownProfile != null && _ownProfile!.id != userId) {
      _ownProfile = null;
    }

    if (!silent) {
      _isLoadingOwnProfile = true;
      _ownProfileError = null;
      notifyListeners();
    }

    try {
      final response = await _apiClient.get(
        '${ApiConstants.userProfile}?profile_id=$userId&viewer_id=$userId',
      );

      _ownProfile = UserProfileModel.fromJson(
        Map<String, dynamic>.from(response),
      );
      if (_profile != null && _profile!.id == userId) {
        _profile = _ownProfile;
      }
    } catch (e) {
      if (!silent) {
        _ownProfileError = e.toString().replaceFirst('Exception: ', '');
      }
    } finally {
      if (!silent) {
        _isLoadingOwnProfile = false;
      }
      notifyListeners();
    }
  }

  // Memvalidasi dan memperbarui nama, username, bio, serta avatar profil pengguna ke server.
  Future<UserModel?> updateProfile({
    required String name,
    required String username,
    String bio = '',
    String? avatarFilePath,
    bool removeAvatar = false,
  }) async {
    if (_isUpdatingProfile) return null;

    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.runes.length > 100) {
      _updateError = 'Nama wajib diisi (1 hingga 100 karakter).';
      notifyListeners();
      return null;
    }

    final cleanUsername = username.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9._]{3,50}$').hasMatch(cleanUsername)) {
      _updateError =
          'Username harus 3 hingga 50 karakter (huruf kecil, angka, titik, atau garis bawah).';
      notifyListeners();
      return null;
    }

    final cleanBio = bio.trim();
    if (cleanBio.runes.length > 500) {
      _updateError = 'Bio maksimal 500 karakter.';
      notifyListeners();
      return null;
    }

    final cleanAvatarPath = avatarFilePath?.trim() ?? '';
    if (cleanAvatarPath.isNotEmpty) {
      final avatarFile = File(cleanAvatarPath);
      if (!await avatarFile.exists()) {
        _updateError = 'File foto profil tidak ditemukan di perangkat.';
        notifyListeners();
        return null;
      }
      final fileSize = await avatarFile.length();
      if (fileSize < 1 || fileSize > 5 * 1024 * 1024) {
        _updateError = 'Ukuran foto profil maksimal 5 MB.';
        notifyListeners();
        return null;
      }
    }

    _isUpdatingProfile = true;
    _updateError = null;
    notifyListeners();

    try {
      final Map<String, dynamic> response;
      if (cleanAvatarPath.isNotEmpty) {
        response = await _apiClient.upload(
          ApiConstants.updateProfile,
          filePath: cleanAvatarPath,
          fieldName: 'avatar',
          fields: {
            'name': cleanName,
            'username': cleanUsername,
            'bio': cleanBio,
          },
        );
      } else {
        response = await _apiClient.post(
          ApiConstants.updateProfile,
          body: {
            'name': cleanName,
            'username': cleanUsername,
            'bio': cleanBio,
            'remove_avatar': removeAvatar ? '1' : '0',
          },
        );
      }

      final rawUser = response['user'];
      if (rawUser is! Map) {
        throw const FormatException(
          'Data pengguna tidak ditemukan di respons.',
        );
      }

      final updatedUser = UserModel.fromJson(
        Map<String, dynamic>.from(rawUser),
      );
      _applyUpdatedUserToCache(updatedUser);
      return updatedUser;
    } catch (e) {
      _updateError = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _isUpdatingProfile = false;
      notifyListeners();
    }
  }

  // Menerapkan perubahan data pengguna ke cache profil, postingan, dan reel lokal.
  void _applyUpdatedUserToCache(UserModel updatedUser) {
    final targetId = int.tryParse(updatedUser.id) ?? 0;
    final resolvedAvatar = PostModel.resolveImageUrl(updatedUser.avatar);

    UserProfileModel? patchProfile(UserProfileModel? p) {
      if (p == null || (targetId > 0 && p.id != targetId)) return p;
      final patchedPosts = p.posts
          .map(
            (post) => post.userId == p.id
                ? post.copyWith(
                    username: updatedUser.username,
                    avatarUrl: resolvedAvatar,
                  )
                : post,
          )
          .toList();
      final patchedReels = p.reels
          .map(
            (reel) => reel.userId == p.id
                ? reel.copyWith(
                    username: updatedUser.username,
                    name: updatedUser.name,
                    avatarUrl: resolvedAvatar,
                  )
                : reel,
          )
          .toList();
      return p.copyWith(
        username: updatedUser.username,
        name: updatedUser.name,
        avatarUrl: resolvedAvatar,
        bio: updatedUser.bio,
        posts: patchedPosts,
        reels: patchedReels,
      );
    }

    _ownProfile = patchProfile(_ownProfile);
    _profile = patchProfile(_profile);
  }

  // ─────────────────────────────────────────────────────────────────────
  /// Toggle follow / unfollow pengguna.
  /// Mengembalikan [true] jika berhasil.
  Future<bool> toggleFollow({
    required int followerId,
    required int followingId,
  }) async {
    if (followerId < 1 || followingId < 1) return false;
    if (_isTogglingFollow) return false;

    if (_profile == null) return false;

    final willFollow = !_profile!.isFollowing;
    _isTogglingFollow = true;
    notifyListeners();

    try {
      final endpoint = willFollow
          ? ApiConstants.followUser
          : ApiConstants.unfollowUser;

      final response = await _apiClient.post(
        endpoint,
        body: {'follower_id': followerId, 'following_id': followingId},
      );

      final newIsFollowing =
          response['is_following'] == true ||
          response['is_following'] == 1 ||
          response['is_following'] == '1';

      final newFollowersCount =
          int.tryParse('${response['followers_count'] ?? ''}') ??
          (_profile!.followersCount + (willFollow ? 1 : -1)).clamp(0, 999999);

      _profile = _profile!.copyWith(
        isFollowing: newIsFollowing,
        followersCount: newFollowersCount,
      );

      // Sinkronisasi ke daftar follow jika ada
      final listIdx = _followList.indexWhere((u) => u.id == followingId);
      if (listIdx != -1) {
        _followList[listIdx] = _followList[listIdx].copyWith(
          isFollowing: newIsFollowing,
        );
      }

      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isTogglingFollow = false;
      notifyListeners();
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  /// Toggle follow untuk pengguna di dalam daftar followers/following.
  /// [currentUserId] : pengguna yang sedang login.
  /// [targetUserId]  : pengguna yang ingin di-follow/unfollow.
  Future<bool> toggleFollowInList({
    required int currentUserId,
    required int targetUserId,
  }) async {
    if (currentUserId < 1 || targetUserId < 1) return false;

    final idx = _followList.indexWhere((u) => u.id == targetUserId);
    if (idx == -1) return false;

    final willFollow = !_followList[idx].isFollowing;

    try {
      final endpoint = willFollow
          ? ApiConstants.followUser
          : ApiConstants.unfollowUser;

      final response = await _apiClient.post(
        endpoint,
        body: {'follower_id': currentUserId, 'following_id': targetUserId},
      );

      final newIsFollowing =
          response['is_following'] == true ||
          response['is_following'] == 1 ||
          response['is_following'] == '1';

      _followList[idx] = _followList[idx].copyWith(isFollowing: newIsFollowing);

      // Perbarui profil jika yang di-follow adalah pemilik profil aktif
      if (_profile != null && _profile!.id == targetUserId) {
        final newFollowersCount =
            int.tryParse('${response['followers_count'] ?? ''}') ??
            (_profile!.followersCount + (willFollow ? 1 : -1)).clamp(0, 999999);
        _profile = _profile!.copyWith(
          isFollowing: newIsFollowing,
          followersCount: newFollowersCount,
        );
      }

      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  /// Ambil daftar followers atau following.
  /// [type] : "followers" atau "following".
  Future<void> fetchFollowList({
    required int userId,
    required int viewerId,
    required String type,
  }) async {
    if (userId < 1) return;

    _isLoadingFollowList = true;
    _followListError = null;
    _followList = [];
    notifyListeners();

    try {
      final response = await _apiClient.get(
        '${ApiConstants.followList}?user_id=$userId&viewer_id=$viewerId&type=$type',
      );

      final raw = response['data'];
      if (raw is! List) {
        throw const FormatException('Format data daftar tidak valid.');
      }

      _followList = raw.map((item) {
        if (item is! Map) {
          throw const FormatException('Item data tidak valid.');
        }
        return UserSummaryModel.fromJson(Map<String, dynamic>.from(item));
      }).toList();
    } catch (e) {
      _followListError = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoadingFollowList = false;
      notifyListeners();
    }
  }

  /// Sinkronkan status like postingan di halaman profil
  void syncPostLike({
    required int postId,
    required bool isLiked,
    required int likesCount,
  }) {
    var changed = false;
    if (_profile != null) {
      final updatedPosts = _profile!.posts.map((p) {
        if (p.id == postId) {
          changed = true;
          return p.copyWith(isLiked: isLiked, likesCount: likesCount);
        }
        return p;
      }).toList();
      _profile = _profile!.copyWith(posts: updatedPosts);
    }
    if (_ownProfile != null) {
      final updatedOwnPosts = _ownProfile!.posts.map((p) {
        if (p.id == postId) {
          changed = true;
          return p.copyWith(isLiked: isLiked, likesCount: likesCount);
        }
        return p;
      }).toList();
      _ownProfile = _ownProfile!.copyWith(posts: updatedOwnPosts);
    }
    if (changed) notifyListeners();
  }

  /// Sinkronkan status simpan postingan di halaman profil
  void syncPostSave({required int postId, required bool isSaved}) {
    var changed = false;
    if (_profile != null) {
      final updatedPosts = _profile!.posts.map((p) {
        if (p.id == postId) {
          changed = true;
          return p.copyWith(isSaved: isSaved);
        }
        return p;
      }).toList();
      _profile = _profile!.copyWith(posts: updatedPosts);
    }
    if (_ownProfile != null) {
      final updatedOwnPosts = _ownProfile!.posts.map((p) {
        if (p.id == postId) {
          changed = true;
          return p.copyWith(isSaved: isSaved);
        }
        return p;
      }).toList();
      _ownProfile = _ownProfile!.copyWith(posts: updatedOwnPosts);
    }
    if (changed) notifyListeners();
  }

  /// Sinkronkan caption postingan yang baru diperbarui di halaman profil
  void syncPostCaption({required int postId, required String caption}) {
    var changed = false;
    if (_profile != null) {
      final updatedPosts = _profile!.posts.map((p) {
        if (p.id == postId) {
          changed = true;
          return p.copyWith(caption: caption);
        }
        return p;
      }).toList();
      _profile = _profile!.copyWith(posts: updatedPosts);
    }
    if (_ownProfile != null) {
      final updatedOwnPosts = _ownProfile!.posts.map((p) {
        if (p.id == postId) {
          changed = true;
          return p.copyWith(caption: caption);
        }
        return p;
      }).toList();
      _ownProfile = _ownProfile!.copyWith(posts: updatedOwnPosts);
    }
    if (changed) notifyListeners();
  }

  /// Sinkronkan jumlah komentar postingan di halaman profil
  void syncPostCommentCount({required int postId, required int delta}) {
    var changed = false;
    if (_profile != null) {
      final updatedPosts = _profile!.posts.map((p) {
        if (p.id == postId) {
          changed = true;
          final nextCount = (p.commentsCount + delta).clamp(0, 999999);
          return p.copyWith(commentsCount: nextCount);
        }
        return p;
      }).toList();
      _profile = _profile!.copyWith(posts: updatedPosts);
    }
    if (_ownProfile != null) {
      final updatedOwnPosts = _ownProfile!.posts.map((p) {
        if (p.id == postId) {
          changed = true;
          final nextCount = (p.commentsCount + delta).clamp(0, 999999);
          return p.copyWith(commentsCount: nextCount);
        }
        return p;
      }).toList();
      _ownProfile = _ownProfile!.copyWith(posts: updatedOwnPosts);
    }
    if (changed) notifyListeners();
  }

  /// Sinkronkan penghapusan postingan di halaman profil
  void syncPostDeleted({required int postId}) {
    var changed = false;
    if (_profile != null) {
      final filtered = _profile!.posts.where((p) => p.id != postId).toList();
      if (filtered.length != _profile!.posts.length) {
        changed = true;
        final nextCount = (_profile!.postsCount - 1).clamp(0, 999999);
        _profile = _profile!.copyWith(posts: filtered, postsCount: nextCount);
      }
    }
    if (_ownProfile != null) {
      final filtered = _ownProfile!.posts.where((p) => p.id != postId).toList();
      if (filtered.length != _ownProfile!.posts.length) {
        changed = true;
        final nextCount = (_ownProfile!.postsCount - 1).clamp(0, 999999);
        _ownProfile = _ownProfile!.copyWith(
          posts: filtered,
          postsCount: nextCount,
        );
      }
    }
    if (changed) notifyListeners();
  }

  /// Sinkronkan status repost postingan di halaman profil & daftar repost
  void syncPostRepost({
    required int postId,
    required bool isReposted,
    required int repostsCount,
    PostModel? post,
    int? currentUserId,
  }) {
    if (postId < 1) return;
    var changed = false;

    UserProfileModel? patch(UserProfileModel? pModel) {
      if (pModel == null) return null;
      PostModel? matchedPost = post;

      final updatedPosts = pModel.posts.map((item) {
        if (item.id == postId) {
          changed = true;
          final next = item.copyWith(
            isReposted: isReposted,
            repostsCount: repostsCount,
          );
          matchedPost ??= next;
          return next;
        }
        return item;
      }).toList();

      var updatedReposts = pModel.reposts.map((rep) {
        if (rep.isPost && rep.post!.id == postId) {
          changed = true;
          final next = rep.post!.copyWith(
            isReposted: isReposted,
            repostsCount: repostsCount,
          );
          matchedPost ??= next;
          return rep.copyWith(post: next);
        }
        return rep;
      }).toList();

      var nextRepostsCount = pModel.repostsCount;
      if (currentUserId != null &&
          currentUserId > 0 &&
          pModel.id == currentUserId) {
        if (isReposted) {
          final exists = updatedReposts.any(
            (rep) => rep.isPost && rep.post!.id == postId,
          );
          if (!exists && matchedPost != null) {
            changed = true;
            updatedReposts = [
              RepostItemModel(
                id: 0,
                targetType: 'post',
                repostedAt: DateTime.now().toIso8601String(),
                post: matchedPost!.copyWith(
                  isReposted: true,
                  repostsCount: repostsCount,
                ),
              ),
              ...updatedReposts,
            ];
            nextRepostsCount = pModel.repostsCount + 1;
          }
        } else {
          final beforeLen = updatedReposts.length;
          updatedReposts = updatedReposts
              .where((rep) => !(rep.isPost && rep.post!.id == postId))
              .toList();
          if (updatedReposts.length != beforeLen) {
            changed = true;
            nextRepostsCount = (pModel.repostsCount - 1).clamp(0, 999999);
          }
        }
      }

      return pModel.copyWith(
        posts: updatedPosts,
        reposts: updatedReposts,
        repostsCount: nextRepostsCount,
      );
    }

    _profile = patch(_profile);
    _ownProfile = patch(_ownProfile);
    if (changed) notifyListeners();
  }

  /// Sinkronkan status repost reel di halaman profil & daftar repost
  void syncReelRepost({
    required int reelId,
    required bool isReposted,
    required int repostsCount,
    ReelModel? reel,
    int? currentUserId,
  }) {
    if (reelId < 1) return;
    var changed = false;

    UserProfileModel? patch(UserProfileModel? pModel) {
      if (pModel == null) return null;
      ReelModel? matchedReel = reel;

      final updatedReels = pModel.reels.map((item) {
        if (item.id == reelId) {
          changed = true;
          final next = item.copyWith(
            isReposted: isReposted,
            repostsCount: repostsCount,
          );
          matchedReel ??= next;
          return next;
        }
        return item;
      }).toList();

      var updatedReposts = pModel.reposts.map((rep) {
        if (rep.isReel && rep.reel!.id == reelId) {
          changed = true;
          final next = rep.reel!.copyWith(
            isReposted: isReposted,
            repostsCount: repostsCount,
          );
          matchedReel ??= next;
          return rep.copyWith(reel: next);
        }
        return rep;
      }).toList();

      var nextRepostsCount = pModel.repostsCount;
      if (currentUserId != null &&
          currentUserId > 0 &&
          pModel.id == currentUserId) {
        if (isReposted) {
          final exists = updatedReposts.any(
            (rep) => rep.isReel && rep.reel!.id == reelId,
          );
          if (!exists && matchedReel != null) {
            changed = true;
            updatedReposts = [
              RepostItemModel(
                id: 0,
                targetType: 'reel',
                repostedAt: DateTime.now().toIso8601String(),
                reel: matchedReel!.copyWith(
                  isReposted: true,
                  repostsCount: repostsCount,
                ),
              ),
              ...updatedReposts,
            ];
            nextRepostsCount = pModel.repostsCount + 1;
          }
        } else {
          final beforeLen = updatedReposts.length;
          updatedReposts = updatedReposts
              .where((rep) => !(rep.isReel && rep.reel!.id == reelId))
              .toList();
          if (updatedReposts.length != beforeLen) {
            changed = true;
            nextRepostsCount = (pModel.repostsCount - 1).clamp(0, 999999);
          }
        }
      }

      return pModel.copyWith(
        reels: updatedReels,
        reposts: updatedReposts,
        repostsCount: nextRepostsCount,
      );
    }

    _profile = patch(_profile);
    _ownProfile = patch(_ownProfile);
    if (changed) notifyListeners();
  }

  /// Reset state profil yang sedang di-push (tidak menghapus _ownProfile).
  void resetProfile() {
    _profile = null;
    _errorMessage = null;
    _isLoading = false;
    _updateError = null;
    _followList = [];
    _followListError = null;
    _isLoadingFollowList = false;
  }

  /// Reset seluruh state profil termasuk _ownProfile (misal saat logout).
  void clearAll() {
    resetProfile();
    _ownProfile = null;
    _ownProfileError = null;
    _isLoadingOwnProfile = false;
    _isUpdatingProfile = false;
  }
}
