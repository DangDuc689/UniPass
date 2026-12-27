import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/category.dart';
import 'category_repository.dart';

class SupabaseCategoryRepository implements CategoryRepository {
  SupabaseCategoryRepository(this.client);

  final SupabaseClient client;

  @override
  Future<List<Category>> getActiveCategories() => _read(onlyActive: true);

  @override
  Future<List<Category>> getAllCategories() => _read(onlyActive: false);

  Future<List<Category>> _read({required bool onlyActive}) async {
    var query = client.from('categories').select('id,label,is_hidden');
    if (onlyActive) query = query.eq('is_hidden', false);
    final rows = await query
        .order('label')
        .timeout(const Duration(seconds: 12));
    return [
      for (final row in rows)
        Category(
          id: row['id'] as String,
          label: row['label'] as String,
          isHidden: row['is_hidden'] as bool,
        ),
    ];
  }

  @override
  Future<void> addCategory(Category category) async {
    try {
      await client
          .from('categories')
          .insert({
            'id': category.id.trim(),
            'label': category.label.trim(),
            'is_hidden': category.isHidden,
          })
          .timeout(const Duration(seconds: 12));
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw const CategoryException('Mã danh mục đã tồn tại.');
      }
      rethrow;
    }
  }

  @override
  Future<void> updateCategory({
    required String id,
    required String label,
    required bool isHidden,
  }) async {
    final row = await client
        .from('categories')
        .update({'label': label.trim(), 'is_hidden': isHidden})
        .eq('id', id)
        .select('id')
        .maybeSingle()
        .timeout(const Duration(seconds: 12));
    if (row == null) {
      throw const CategoryException(
        'Không tìm thấy danh mục hoặc bạn không còn quyền sửa.',
      );
    }
  }
}
