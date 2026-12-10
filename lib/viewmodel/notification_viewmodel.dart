import 'package:flutter/foundation.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/notification_model.dart';

// ViewModel untuk mengelola daftar notifikasi, paginasi cursor, dan status terbaca.
class NotificationViewModel extends ChangeNotifier {
  static const int _pageLimit = 20;

  final ApiClient _apiClient;

  NotificationViewModel(this._apiClient);

  List<NotificationModel> _notifications = [];
  int _unreadCount = 0;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int? _nextCursor;
  String? _errorMessage;

  List<NotificationModel> get notifications => _notifications;
  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;
  String? get errorMessage => _errorMessage;

  bool get _hasValidToken =>
      _apiClient.authToken != null && _apiClient.authToken!.isNotEmpty;

  // Memuat halaman pertama daftar notifikasi beserta jumlah belum dibaca.
  Future<void> fetchNotifications({bool refresh = false}) async {
    if (!_hasValidToken || _isLoading) return;

    _isLoading = true;
    _errorMessage = null;
    if (refresh) {
      _isLoadingMore = false;
    }
    notifyListeners();

    try {
      final res = await _apiClient.get(
        '${ApiConstants.notificationsList}?limit=$_pageLimit',
      );

      final rawList = res['data'];
      final items = rawList is List
          ? rawList
                .whereType<Map>()
                .map(
                  (item) => NotificationModel.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .where((n) => n.id > 0)
                .toList()
          : <NotificationModel>[];

      _notifications = items;
      _unreadCount =
          int.tryParse('${res['unread_count'] ?? 0}') ??
          items.where((n) => !n.isRead).length;
      _hasMore = res['has_more'] == true;
      _nextCursor = int.tryParse('${res['next_cursor'] ?? ''}');
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Memuat batch notifikasi lebih lama menggunakan cursor paginasi.
  Future<void> fetchMoreNotifications() async {
    if (!_hasValidToken ||
        _isLoading ||
        _isLoadingMore ||
        !_hasMore ||
        _nextCursor == null) {
      return;
    }

    _isLoadingMore = true;
    notifyListeners();

    try {
      final res = await _apiClient.get(
        '${ApiConstants.notificationsList}?limit=$_pageLimit&cursor=$_nextCursor',
      );

      final rawList = res['data'];
      final incoming = rawList is List
          ? rawList
                .whereType<Map>()
                .map(
                  (item) => NotificationModel.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .where((n) => n.id > 0)
                .toList()
          : <NotificationModel>[];

      final existingIds = _notifications.map((n) => n.id).toSet();
      for (final item in incoming) {
        if (existingIds.add(item.id)) {
          _notifications.add(item);
        }
      }

      if (res.containsKey('unread_count')) {
        _unreadCount = int.tryParse('${res['unread_count']}') ?? _unreadCount;
      }
      _hasMore = res['has_more'] == true;
      _nextCursor = int.tryParse('${res['next_cursor'] ?? ''}');
    } catch (e) {
      debugPrint('fetchMoreNotifications warning: $e');
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  // Menandai satu notifikasi sebagai sudah dibaca secara optimistis dengan rollback jika gagal.
  Future<void> markAsRead(int notificationId) async {
    if (!_hasValidToken || notificationId < 1) return;

    final index = _notifications.indexWhere((n) => n.id == notificationId);
    if (index != -1 && _notifications[index].isRead) return;

    final previousUnread = _unreadCount;
    if (index != -1) {
      _notifications[index] = _notifications[index].copyWith(isRead: true);
      if (_unreadCount > 0) {
        _unreadCount--;
      }
      notifyListeners();
    }

    try {
      final res = await _apiClient.post(
        ApiConstants.notificationsMarkRead,
        body: {'notification_id': notificationId},
      );
      if (res.containsKey('unread_count')) {
        _unreadCount = int.tryParse('${res['unread_count']}') ?? _unreadCount;
        notifyListeners();
      }
    } catch (e) {
      if (index != -1) {
        _notifications[index] = _notifications[index].copyWith(isRead: false);
        _unreadCount = previousUnread;
        notifyListeners();
      }
      debugPrint('markAsRead warning: $e');
    }
  }

  // Menandai semua notifikasi sebagai sudah dibaca secara optimistis dengan rollback jika gagal.
  Future<void> markAllAsRead() async {
    if (!_hasValidToken) return;
    if (_unreadCount <= 0 && _notifications.every((n) => n.isRead)) return;

    final previousList = List<NotificationModel>.from(_notifications);
    final previousUnread = _unreadCount;

    _notifications = _notifications
        .map((item) => item.isRead ? item : item.copyWith(isRead: true))
        .toList();
    _unreadCount = 0;
    notifyListeners();

    try {
      final res = await _apiClient.post(
        ApiConstants.notificationsMarkRead,
        body: {'mark_all': true},
      );
      if (res.containsKey('unread_count')) {
        _unreadCount = int.tryParse('${res['unread_count']}') ?? 0;
        notifyListeners();
      }
    } catch (e) {
      _notifications = previousList;
      _unreadCount = previousUnread;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  // Mereset seluruh state notifikasi dan jumlah belum dibaca saat logout.
  void clear() {
    _notifications = [];
    _unreadCount = 0;
    _isLoading = false;
    _isLoadingMore = false;
    _hasMore = false;
    _nextCursor = null;
    _errorMessage = null;
    notifyListeners();
  }
}
