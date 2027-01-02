import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/widgets.dart';

import 'app_notification.dart';
import 'notification_service.dart';

/// Chuông và trang thông báo dùng chung một controller của phiên sinh viên.
class NotificationController extends ChangeNotifier {
  NotificationController(this.service);

  final NotificationService service;
  static const _pageSize = 30;
  StreamSubscription<void>? _subscription;
  Timer? _debounce;
  final _routes = <Route<void>>{};
  int _request = 0;
  bool _disposed = false;
  bool _marking = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  int _unreadCount = 0;
  List<AppNotification> _items = const [];

  bool get isDisposed => _disposed;
  bool get isMarking => _marking;
  bool get isLoading => _loading;
  bool get isLoadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  String? get error => _error;
  int get unreadCount => _unreadCount;
  List<AppNotification> get items => _items;

  void start() {
    if (_disposed || _subscription != null) return;
    try {
      _subscription = service.watchNotifications().listen(
        (_) {
          // Đánh dấu tất cả có thể tạo nhiều sự kiện UPDATE cùng lúc.
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 150), refresh);
        },
        onError: (Object _) {
          // Giữ nguyên dữ liệu khi Realtime gián đoạn, cho phép kéo làm mới.
        },
      );
    } catch (_) {
      // Vẫn có thể tải bằng tay khi chưa kết nối được Realtime.
    }
    unawaited(refresh());
  }

  Future<void> refresh() => _load(more: false);

  Future<void> loadMore() => _load(more: true);

  Future<void> _load({required bool more}) async {
    if (_disposed || (more && (!_hasMore || _loading || _loadingMore))) return;
    if (!more) _debounce?.cancel();
    final request = ++_request;
    _loading = !more;
    _loadingMore = more;
    _error = null;
    notifyListeners();

    try {
      final result = <AppNotification>[if (more) ..._items];
      // Giữ số trang đã mở khi Realtime làm mới danh sách.
      final target = more ? _items.length + _pageSize : _items.length;
      bool hasMore;
      do {
        final rows = await service.fetchNotifications(
          before: result.isEmpty ? null : result.last,
          limit: _pageSize + 1,
        );
        if (request != _request) return;
        hasMore = rows.length > _pageSize;
        result.addAll(rows.take(_pageSize));
      } while (hasMore && result.length < target);

      final count = await service.getUnreadCount();
      if (request != _request) return;
      _items = List.unmodifiable(result);
      _hasMore = hasMore;
      _unreadCount = count;
    } catch (_) {
      if (request == _request) {
        _error = 'Không thể tải thông báo. Vui lòng thử lại.';
      }
    } finally {
      if (request == _request) {
        _loading = false;
        _loadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<bool> markAsRead(String id) => _mark(id);

  Future<bool> markAllAsRead() => _mark(null);

  Future<bool> _mark(String? id) async {
    if (_disposed || _marking) return false;
    if (id != null) {
      final item = _items.where((item) => item.id == id).firstOrNull;
      if (item == null) return false;
      if (item.isRead) return true;
    }
    final countBefore = _unreadCount;
    final affected = {
      for (final item in _items)
        if (!item.isRead && (id == null || item.id == id)) item.id,
    };
    _marking = true;
    notifyListeners();
    try {
      if (id == null) {
        await service.markAllAsRead();
      } else {
        await service.markAsRead(id);
      }
      if (_disposed) return false;
      // Giữ kết quả ghi nếu lần tải lại bị lỗi. Bỏ qua thông báo mới đến.
      var changed = 0;
      _items = List.unmodifiable(
        _items.map((item) {
          if (item.isRead || !affected.contains(item.id)) return item;
          changed++;
          return item.asRead();
        }),
      );
      if (id == null) {
        final remaining = _items.where((item) => !item.isRead).length;
        _unreadCount = max(remaining, _unreadCount - countBefore);
      } else if (changed > 0 && _unreadCount > 0) {
        _unreadCount--;
      }
      await refresh();
      return !_disposed;
    } catch (_) {
      return false;
    } finally {
      _marking = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> push(BuildContext context, Route<void> route) async {
    if (_disposed) return;
    _routes.add(route);
    try {
      await Navigator.of(context).push(route);
    } finally {
      _routes.remove(route);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    _debounce?.cancel();
    _subscription?.cancel();
    _items = const [];
    _unreadCount = 0;
    // Navigator nằm trên StudentShell, nên phải đóng cả các trang của phiên cũ.
    if (_routes.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final route in _routes.toList().reversed) {
          if (route.isActive) route.navigator?.removeRoute(route);
        }
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    super.dispose();
  }
}
