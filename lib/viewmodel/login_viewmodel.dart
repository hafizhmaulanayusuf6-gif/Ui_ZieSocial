import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/fcm_service.dart';
import 'package:ziesocial/core/google_auth_service.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/core/pusher_service.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';
import 'package:ziesocial/viewmodel/explore_viewmodel.dart';
import 'package:ziesocial/viewmodel/liked_viewmodel.dart';
import 'package:ziesocial/viewmodel/notification_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';

// ViewModel autentikasi untuk login email/password, Google Sign-In, sesi token, dan logout.
class LoginViewModel extends ChangeNotifier {
  final ApiClient _apiClient;
  final GoogleAuthService _googleAuthService = GoogleAuthService();

  LoginViewModel(this._apiClient);

  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _wasGoogleCancelled = false;
  String? _errorMessage;
  UserModel? _user;
  String? _token;

  bool get isLoading => _isLoading;
  bool get isGoogleLoading => _isGoogleLoading;
  bool get wasGoogleCancelled => _wasGoogleCancelled;
  String? get errorMessage => _errorMessage;
  UserModel? get user => _user;
  String? get token => _token;

  // Menyelaraskan token autentikasi ke state lokal, ApiClient, dan PusherService.
  void _syncAuthToken(String? rawToken) {
    final trimmed = rawToken?.trim();
    _token = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    _apiClient.setAuthToken(_token);
    PusherService().setAuthToken(_token);
  }

  // Menerapkan ulang token sesi aktif ke seluruh layanan jaringan.
  void restoreSessionToken() {
    _syncAuthToken(_token);
  }

  // Memperbarui data profil pengguna yang sedang login di state lokal.
  Future<void> updateCurrentUser(UserModel updatedUser) async {
    final current = _user;
    if (current == null) {
      _user = updatedUser;
    } else {
      _user = current.copyWith(
        id: updatedUser.id.isNotEmpty ? updatedUser.id : current.id,
        username: updatedUser.username.isNotEmpty
            ? updatedUser.username
            : current.username,
        email: updatedUser.email.isNotEmpty ? updatedUser.email : current.email,
        name: updatedUser.name,
        avatar: updatedUser.avatar,
        bio: updatedUser.bio,
      );
    }
    notifyListeners();
  }

  // Melakukan autentikasi pengguna menggunakan email dan password.
  Future<bool> login({required String email, required String password}) async {
    _isLoading = true;
    _isGoogleLoading = false;
    _wasGoogleCancelled = false;
    _errorMessage = null;

    notifyListeners();

    try {
      final response = await _apiClient.post(
        ApiConstants.login,
        body: {'email': email, 'password': password},
      );
      _user = UserModel.fromJson(response['user']);
      _syncAuthToken(response['token']?.toString());

      final uid = int.tryParse(_user?.id ?? '0') ?? 0;
      if (uid > 0) {
        FcmService().onUserLogin(uid);
      }

      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Melakukan login via Google Sign-In lalu memverifikasi Firebase ID Token ke backend.
  Future<bool> loginWithGoogle() async {
    if (_isLoading) return false;

    _isLoading = true;
    _isGoogleLoading = true;
    _wasGoogleCancelled = false;
    _errorMessage = null;
    notifyListeners();

    bool firebaseAuthenticated = false;

    try {
      final authResult = await _googleAuthService.signInAndGetFirebaseIdToken();

      if (authResult.isCancelled) {
        _wasGoogleCancelled = true;
        return false;
      }

      if (!authResult.isSuccess || authResult.firebaseIdToken == null) {
        _errorMessage =
            authResult.errorMessage ?? 'Gagal masuk dengan akun Google.';
        return false;
      }

      firebaseAuthenticated = true;

      final response = await _apiClient.post(
        ApiConstants.googleLogin,
        body: {'firebase_id_token': authResult.firebaseIdToken},
      );

      final rawUser = response['user'];
      if (rawUser is! Map) {
        throw const FormatException(
          'Data pengguna tidak ditemukan di respons.',
        );
      }

      final parsedUser = UserModel.fromJson(Map<String, dynamic>.from(rawUser));
      final uid = int.tryParse(parsedUser.id) ?? 0;
      if (uid < 1) {
        throw const FormatException('ID pengguna tidak valid.');
      }

      _user = parsedUser;
      _syncAuthToken(response['token']?.toString());
      FcmService().onUserLogin(uid);
      return true;
    } on SocketException {
      if (firebaseAuthenticated) {
        await _googleAuthService.signOut();
      }
      _errorMessage =
          'Koneksi internet terputus. Periksa jaringan Anda lalu coba lagi.';
      return false;
    } on http.ClientException {
      if (firebaseAuthenticated) {
        await _googleAuthService.signOut();
      }
      _errorMessage =
          'Tidak dapat terhubung ke server ZieSocial. Silakan coba lagi.';
      return false;
    } on FormatException {
      if (firebaseAuthenticated) {
        await _googleAuthService.signOut();
      }
      _errorMessage = 'Respons server tidak sesuai format. Silakan coba lagi.';
      return false;
    } catch (e) {
      if (firebaseAuthenticated) {
        await _googleAuthService.signOut();
      }
      final cleaned = e.toString().replaceFirst('Exception: ', '').trim();
      _errorMessage = cleaned.isNotEmpty
          ? cleaned
          : 'Login dengan Google gagal. Silakan coba lagi.';
      return false;
    } finally {
      _isLoading = false;
      _isGoogleLoading = false;
      notifyListeners();
    }
  }

  // Mengakhiri sesi pengguna, memutus layanan realtime/FCM, dan membersihkan state ViewModel.
  Future<void> logout({
    NotificationViewModel? notificationViewModel,
    ReelViewModel? reelViewModel,
    CallViewModel? callViewModel,
    ExploreViewModel? exploreViewModel,
    LikedViewModel? likedViewModel,
  }) async {
    final uid = int.tryParse(_user?.id ?? '0') ?? 0;
    final activeToken = _token;

    if (activeToken != null && activeToken.isNotEmpty) {
      try {
        await _apiClient
            .post(
              ApiConstants.logout,
              body: const {},
              headers: {'Authorization': 'Bearer $activeToken'},
            )
            .timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('Logout endpoint warning: $e');
      }
    }

    if (uid > 0) {
      try {
        await FcmService()
            .onUserLogout(uid)
            .timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('FCM logout warning: $e');
      }
    }

    _syncAuthToken(null);
    await PusherService().disconnect();
    unawaited(_googleAuthService.signOut());
    notificationViewModel?.clear();
    reelViewModel?.clear();
    callViewModel?.clear();
    exploreViewModel?.clear();
    likedViewModel?.clear();
    _user = null;

    notifyListeners();
  }
}
