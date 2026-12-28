import '../models/category.dart';
import 'sample_categories.dart';

class CategoryException implements Exception {
  const CategoryException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Dùng chung cho biểu mẫu đăng tin (#3), bộ lọc (#5) và quản trị (#7).
abstract interface class CategoryRepository {
  Future<List<Category>> getActiveCategories();
  Future<List<Category>> getAllCategories();
  Future<void> addCategory(Category category);
  Future<void> updateCategory({
    required String id,
    required String label,
    required bool isHidden,
  });
}

/// Kho mẫu dùng khi chạy độc lập. Quyền ghi qua HTTP do máy chủ kiểm tra.
class InMemoryCategoryRepository implements CategoryRepository {
  InMemoryCategoryRepository() {
    seed();
  }

  final _byId = <String, Category>{};

  /// Chỉ bổ sung mã thiếu, không ghi đè thay đổi của quản trị viên.
  void seed() {
    for (final category in sampleCategories) {
      _byId.putIfAbsent(category.id, () => category);
    }
  }

  @override
  Future<List<Category>> getActiveCategories() async =>
      List.unmodifiable(_byId.values.where((c) => !c.isHidden));

  @override
  Future<List<Category>> getAllCategories() async =>
      List.unmodifiable(_byId.values);

  @override
  Future<void> addCategory(Category category) async {
    final id = category.id.trim();
    final error = Category.validateId(id);
    if (error != null) throw CategoryException(error);
    if (_byId.containsKey(id)) {
      throw const CategoryException('Mã danh mục đã tồn tại.');
    }
    _save(id, category.label, category.isHidden);
  }

  @override
  Future<void> updateCategory({
    required String id,
    required String label,
    required bool isHidden,
  }) async {
    if (!_byId.containsKey(id)) {
      throw const CategoryException('Không tìm thấy danh mục.');
    }
    _save(id, label, isHidden);
  }

  void _save(String id, String label, bool isHidden) {
    final error = Category.validateLabel(label);
    if (error != null) throw CategoryException(error);
    _byId[id] = Category(id: id, label: label.trim(), isHidden: isHidden);
  }
}
