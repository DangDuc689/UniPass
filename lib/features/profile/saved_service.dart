import 'package:supabase_flutter/supabase_flutter.dart';

class SavedListing {
  const SavedListing(
    this.id,
    this.createdAt, {
    this.title,
    this.unavailableTitle,
    this.price,
    this.isGift = false,
  });

  final String id;
  final DateTime createdAt;
  final String? title;
  // Chỉ để nhận diện món đã bán/giữ chỗ, không cấp quyền mở chi tiết.
  final String? unavailableTitle;
  bool get canOpen => title != null;
  final int? price;
  final bool isGift;

  factory SavedListing.fromRow(Map<String, dynamic> row) {
    final listing = row['listings'] as Map<String, dynamic>?;
    final id = row['listing_id'] as String;
    final date = DateTime.parse(row['created_at'] as String).toLocal();
    // RLS có thể ẩn toàn bộ tin. Không dùng lại tiêu đề đã lưu trong bộ nhớ.
    if (listing == null ||
        listing['sale_status'] != 'active' ||
        listing['is_hidden_by_admin'] != false) {
      return SavedListing(id, date);
    }
    return SavedListing(
      id,
      date,
      title: listing['title'] as String,
      price: listing['price'] as int,
      isGift: listing['post_type'] == 'sell' && listing['price'] == 0,
    );
  }
}

class SavedService {
  SavedService(this.userId);
  final String userId;
  static const _timeout = Duration(seconds: 15);
  static const _columns =
      'listing_id,created_at,listings(title,price,post_type,sale_status,is_hidden_by_admin)';

  SupabaseClient get _client {
    final client = Supabase.instance.client;
    if (client.auth.currentUser?.id != userId) throw StateError('Phiên đã đổi');
    return client;
  }

  Future<List<SavedListing>> _decode(List<Map<String, dynamic>> rows) async {
    final items = rows.map(SavedListing.fromRow).toList();
    final ids = [
      for (final item in items)
        if (!item.canOpen) item.id,
    ];
    if (ids.isEmpty) return items;

    // Lấy tên theo lô. Nếu không có quyền hoặc RPC lỗi, vẫn cho bỏ lưu.
    try {
      final titles = await _client
          .rpc<List<Map<String, dynamic>>>(
            'saved_unavailable_titles',
            params: {'target_ids': ids},
          )
          .timeout(_timeout);
      final byId = {
        for (final row in titles)
          row['listing_id'] as String: row['title'] as String,
      };
      return [
        for (final item in items)
          item.canOpen
              ? item
              : SavedListing(
                  item.id,
                  item.createdAt,
                  unavailableTitle: byId[item.id],
                ),
      ];
    } catch (_) {
      return items;
    }
  }

  Future<List<SavedListing>> read() async {
    // Giữ phép nối trái để tin bị ẩn vẫn có dòng cho phép bỏ lưu.
    final result = <SavedListing>[];
    const size = 200;
    while (true) {
      final rows = await _client
          .from('saved_listings')
          .select(_columns)
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .order('listing_id')
          .range(result.length, result.length + size - 1)
          .timeout(_timeout);
      result.addAll(await _decode(rows));
      if (rows.length < size) return result;
    }
  }

  Future<SavedListing?> readOne(String listingId) async {
    final row = await _client
        .from('saved_listings')
        .select(_columns)
        .eq('user_id', userId)
        .eq('listing_id', listingId)
        .maybeSingle()
        .timeout(_timeout);
    return row == null ? null : (await _decode([row])).single;
  }

  Future<void> save(String listingId) async {
    try {
      await _client
          .from('saved_listings')
          .insert({'user_id': userId, 'listing_id': listingId})
          .timeout(_timeout);
    } on PostgrestException catch (error) {
      // Thiết bị khác đã lưu cùng cặp người dùng và tin.
      if (error.code != '23505') rethrow;
    }
  }

  Future<void> remove(String listingId) async {
    await _client
        .from('saved_listings')
        .delete()
        .eq('user_id', userId)
        .eq('listing_id', listingId)
        .timeout(_timeout);
  }

  Future<Map<String, dynamic>> stats() async =>
      _client.rpc('personal_stats').single().timeout(_timeout);
}
