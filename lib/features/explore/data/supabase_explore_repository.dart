import 'package:supabase_flutter/supabase_flutter.dart';

import '../../categories/data/supabase_category_repository.dart';
import '../logic/explore_query_engine.dart';
import '../models/explore_models.dart';
import 'explore_repository.dart';

/// Đọc danh mục và tin bán công khai trực tiếp từ Supabase cho màn Khám phá.
class SupabaseExploreRepository implements ExploreRepository {
  SupabaseExploreRepository(this._client);

  static const _timeout = Duration(seconds: 12);
  static const _listingColumns =
      'id,owner_id,title,category_id,post_type,price,condition,description,'
      'image_paths,sale_status,is_hidden_by_admin,created_at';

  final SupabaseClient _client;

  @override
  Future<List<ExploreCategory>> getActiveCategories() async {
    final categories = await SupabaseCategoryRepository(_client)
        .getActiveCategories();
    return List<ExploreCategory>.unmodifiable([
      for (final item in categories)
        ExploreCategory(
          id: item.id,
          label: item.label,
          isHidden: item.isHidden,
        ),
    ]);
  }

  @override
  Future<List<ExploreListing>> getPublicListings({
    ExploreFilter filter = const ExploreFilter(),
  }) async {
    final rows = await _client
        .from('listings')
        .select(_listingColumns)
        .eq('sale_status', ExploreSaleStatus.active.code)
        .eq('is_hidden_by_admin', false)
        .order('created_at', ascending: false)
        .timeout(_timeout);

    final listingIds = [
      for (final row in rows)
        if (row['id'] != null) row['id'].toString(),
    ];
    final sellersByListingId = await _loadSellers(listingIds);

    final listings = [for (final row in rows) _mapRow(row, sellersByListingId)];
    return filterAndSortListings(listings, filter);
  }

  @override
  Future<ExploreListing?> getListingById(String listingId) async {
    final row = await _client
        .from('listings')
        .select(_listingColumns)
        .eq('id', listingId)
        .maybeSingle()
        .timeout(_timeout);
    if (row == null) return null;

    final sellersByListingId = await _loadSellers([listingId]);
    return _mapRow(row, sellersByListingId);
  }

  Future<Map<String, ({String name, String? school})>> _loadSellers(
    List<String> listingIds,
  ) async {
    if (listingIds.isEmpty) return const {};
    try {
      final result = await _client
          .rpc<dynamic>(
            'public_listing_sellers',
            params: {'target_listing_ids': listingIds},
          )
          .timeout(_timeout);
      if (result is! List) return const {};

      final sellers = <String, ({String name, String? school})>{};
      for (final raw in result) {
        if (raw is! Map) continue;
        final id = raw['listing_id']?.toString();
        if (id == null || id.isEmpty) continue;
        final name = (raw['seller_name']?.toString() ?? '').trim();
        sellers[id] = (
          name: name.isEmpty ? 'Sinh viên' : name,
          school: raw['seller_school']?.toString(),
        );
      }
      return sellers;
    } catch (_) {
      return const {};
    }
  }

  ExploreListing _mapRow(
    Map<String, dynamic> row,
    Map<String, ({String name, String? school})> sellersByListingId,
  ) {
    final id = (row['id'] ?? '').toString();
    final seller = sellersByListingId[id];
    final rawPaths = row['image_paths'];
    final imageUrls = rawPaths is List
        ? List<String>.unmodifiable(rawPaths.map((item) => item.toString()))
        : const <String>[];

    final rawPrice = row['price'];
    final price = switch (rawPrice) {
      num value => value.toInt(),
      String text => int.tryParse(text) ?? 0,
      _ => 0,
    };

    return ExploreListing(
      id: id,
      title: (row['title'] ?? '').toString(),
      categoryId: (row['category_id'] ?? 'other').toString(),
      price: price,
      condition: ExploreListingCondition.fromCode(row['condition']?.toString()),
      description: (row['description'] ?? '').toString(),
      imageUrls: imageUrls,
      sellerId: (row['owner_id'] ?? '').toString(),
      sellerName: seller?.name ?? 'Sinh viên',
      sellerSchool: seller?.school,
      saleStatus: ExploreSaleStatus.fromCode(row['sale_status']?.toString()),
      isHiddenByAdmin: row['is_hidden_by_admin'] == true,
      createdAt:
          DateTime.tryParse((row['created_at'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
    );
  }
}
