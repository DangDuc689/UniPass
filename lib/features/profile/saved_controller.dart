import 'package:flutter/widgets.dart';

import 'saved_service.dart';

/// Một controller cho mỗi phiên sinh viên, dùng chung giữa các route.
class SavedController extends ChangeNotifier {
  SavedController(this.service);
  final SavedService service;
  final _pending = <String>{};
  final _items = <String, SavedListing>{};
  Iterable<SavedListing> get items => _items.values;
  bool contains(String id) => _items.containsKey(id);
  bool busy(String id) => _pending.contains(id);
  bool loading = false;
  bool failed = false;
  int _request = 0;
  bool _disposed = false;
  final _routes = <Route<void>>{};

  // Navigator ở trên StudentShell nên route có thể sống lâu hơn phiên đăng nhập.
  Future<void> push(BuildContext context, Route<void> route) async {
    if (_disposed) return;
    _routes.add(route);
    try {
      await Navigator.of(context).push(route);
    } finally {
      _routes.remove(route);
    }
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final request = ++_request;
    loading = true;
    failed = false;
    notifyListeners();
    try {
      final rows = await service.read();
      if (request != _request) return;
      _items
        ..clear()
        ..addEntries(rows.map((row) => MapEntry(row.id, row)));
    } catch (_) {
      if (request == _request) failed = true;
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  // Chủ tin có thể vừa bán trong lúc người mua đang xem danh sách.
  Future<bool> canOpen(String id) async {
    if (_disposed || loading || !contains(id) || !_pending.add(id)) {
      return false;
    }
    final request = _request;
    notifyListeners();
    try {
      final item = await service.readOne(id);
      if (request != _request) return false;
      if (item == null) {
        _items.remove(id);
        return false;
      }
      _items[id] = item;
      return item.title != null;
    } finally {
      _pending.remove(id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> toggle(String id) async {
    if (_disposed || loading || !_pending.add(id)) return;
    final remove = contains(id);
    final requestBeforeWrite = _request;
    notifyListeners();
    try {
      if (remove) {
        await service.remove(id);
      } else {
        await service.save(id);
      }
      if (_disposed) return;
      if (remove) {
        _items.remove(id);
      } else {
        // Chỉ cần mã cho tim. Khi mở danh sách sẽ đọc lại nội dung theo RLS.
        _items[id] = SavedListing(id, DateTime.now());
      }
      // Lần đọc bắt đầu trước khi ghi xong có thể trả về dữ liệu cũ.
      if (_request != requestBeforeWrite) await refresh();
    } finally {
      _pending.remove(id);
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    _items.clear();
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
