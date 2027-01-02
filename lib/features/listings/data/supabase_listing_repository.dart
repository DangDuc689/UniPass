import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../categories/data/supabase_category_repository.dart';
import '../models/listing_models.dart';
import '../services/listing_image_uploader.dart';
import 'listing_repository.dart';

/// Bucket Storage riêng lưu ảnh bài đăng theo migration #8.
const String kListingsStorageBucket = 'unipass-listings';

/// Dung lượng ảnh tối đa khớp cấu hình bucket `unipass-listings` (5 MiB).
const int kMaxListingImageBytes = 5 * 1024 * 1024;

/// Cài đặt [ListingRepository] làm việc trực tiếp với Supabase Data API & Storage.
///
/// - Chỉ cập nhật các cột được cấp quyền cho sinh viên.
/// - Không bao giờ ghi đè `is_hidden_by_admin` hay xóa cứng dòng `listings`
///   để bảo toàn trạng thái kiểm duyệt của Admin và lịch sử hội thoại.
class SupabaseListingRepository extends ListingRepository {
  SupabaseListingRepository(
    this._client, {
    String? ownerId,
    this.ownerDisplayName,
    String Function()? idGenerator,
  }) : _ownerIdOverride = ownerId,
       _idGenerator = idGenerator ?? generateListingUuidV4;

  static const _timeout = Duration(seconds: 12);
  static const _listingColumns =
      'id,owner_id,title,category_id,post_type,price,condition,description,'
      'image_paths,sale_status,is_hidden_by_admin,created_at,updated_at';

  static SupabaseClient? _sharedClient;
  static String? _sharedOwnerId;
  static SupabaseListingRepository? _sharedInstance;

  /// Trả về instance dùng chung theo `(client, ownerId)` để không bị dispose
  /// khi `ProfileGate` tạm gỡ cây widget lúc mở thư viện ảnh trên thiết bị.
  static SupabaseListingRepository forClient(
    SupabaseClient client, {
    required String ownerId,
  }) {
    if (identical(_sharedClient, client) &&
        _sharedOwnerId == ownerId &&
        _sharedInstance != null &&
        !_sharedInstance!._disposed) {
      return _sharedInstance!;
    }
    _sharedClient = client;
    _sharedOwnerId = ownerId;
    _sharedInstance = SupabaseListingRepository(client, ownerId: ownerId);
    return _sharedInstance!;
  }

  final SupabaseClient _client;
  final String? _ownerIdOverride;
  final String? ownerDisplayName;
  final String Function() _idGenerator;
  final Map<String, int> _viewCountCache = <String, int>{};
  bool _disposed = false;

  Listing _withCachedViewCount(Listing listing) {
    final cached = _viewCountCache[listing.id];
    if (cached == null || cached == listing.viewCount) {
      return listing;
    }
    return listing.copyWith(viewCount: cached);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  String? get currentOwnerId =>
      _ownerIdOverride ?? _client.auth.currentUser?.id;

  String _requireOwnerId() {
    final ownerId = currentOwnerId?.trim();
    if (ownerId == null || ownerId.isEmpty) {
      throw const ListingPermissionException(
        'Vui lòng đăng nhập lại để quản lý tin đăng.',
      );
    }
    return ownerId;
  }

  @override
  Future<List<Listing>> getPublicListings({
    ListingListQuery query = const ListingListQuery(),
  }) async {
    try {
      var request = _client
          .from('listings')
          .select(_listingColumns)
          .eq('sale_status', ListingSaleStatus.active.code)
          .eq('is_hidden_by_admin', false);

      if (query.categoryId != null && query.categoryId!.isNotEmpty) {
        request = request.eq('category_id', query.categoryId!);
      }
      if (query.onlyFree) {
        request = request
            .eq('post_type', ListingPostType.sell.code)
            .eq('price', 0);
      } else {
        if (query.postType != null) {
          request = request.eq('post_type', query.postType!.code);
        }
        if (query.minPrice != null) {
          request = request.gte('price', query.minPrice!);
        }
        if (query.maxPrice != null) {
          request = request.lte('price', query.maxPrice!);
        }
      }

      final effectiveSort = query.onlyFree
          ? ListingSortOrder.newest
          : query.sortOrder;
      final ordered = switch (effectiveSort) {
        ListingSortOrder.newest => request.order(
          'created_at',
          ascending: false,
        ),
        ListingSortOrder.priceAsc => request.order('price', ascending: true),
        ListingSortOrder.priceDesc => request.order('price', ascending: false),
      };

      final rows = await ordered.timeout(_timeout);
      var listings = rows.map(_mapRow).toList();

      final normalizedSearch = query.searchQuery?.trim().toLowerCase();
      if (normalizedSearch != null && normalizedSearch.isNotEmpty) {
        listings = listings.where((listing) {
          final inTitle = listing.title.toLowerCase().contains(
            normalizedSearch,
          );
          final inDescription = listing.description.toLowerCase().contains(
            normalizedSearch,
          );
          return inTitle || inDescription;
        }).toList();
      }

      final counts = await _loadViewCounts([
        for (final item in listings) item.id,
      ]);
      return List<Listing>.unmodifiable([
        for (final item in listings)
          item.copyWith(viewCount: counts[item.id] ?? item.viewCount),
      ]);
    } catch (error) {
      throw _mapError(error, fallback: 'Không thể tải danh sách tin bán.');
    }
  }

  @override
  Future<Listing?> getListingById(
    String listingId, {
    String? viewerUserId,
  }) async {
    try {
      final row = await _client
          .from('listings')
          .select(_listingColumns)
          .eq('id', listingId)
          .maybeSingle()
          .timeout(_timeout);
      if (row == null) return null;

      final listing = _mapRow(row);
      final effectiveViewer = viewerUserId ?? currentOwnerId;
      final isOwner =
          effectiveViewer != null && effectiveViewer == listing.ownerId;

      if (listing.saleStatus == ListingSaleStatus.removed) {
        return null;
      }
      if (listing.isHiddenByAdmin && !isOwner) {
        return null;
      }
      final counts = await _loadViewCounts([listing.id]);
      return listing.copyWith(viewCount: counts[listing.id] ?? 0);
    } catch (error) {
      throw _mapError(error, fallback: 'Không thể tải chi tiết bài đăng.');
    }
  }

  @override
  Future<List<Listing>> getListingsByOwner(
    String ownerId, {
    bool includeRemoved = false,
  }) async {
    try {
      var request = _client
          .from('listings')
          .select(_listingColumns)
          .eq('owner_id', ownerId);
      if (!includeRemoved) {
        request = request.neq('sale_status', ListingSaleStatus.removed.code);
      }
      final rows = await request
          .order('created_at', ascending: false)
          .timeout(_timeout);
      final listings = rows.map(_mapRow).toList();
      final counts = await _loadViewCounts([
        for (final item in listings) item.id,
      ]);
      return List<Listing>.unmodifiable([
        for (final item in listings)
          item.copyWith(viewCount: counts[item.id] ?? item.viewCount),
      ]);
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể tải danh sách tin của bạn. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<int> recordListingView(
    String listingId, {
    String? viewerUserId,
  }) async {
    try {
      final result = await _client
          .rpc<dynamic>(
            'record_listing_view',
            params: {'target_listing_id': listingId},
          )
          .timeout(_timeout);
      final count = _parseBigInt(result);
      _viewCountCache[listingId] = count;
      return count;
    } catch (error) {
      throw _mapError(error, fallback: 'Không thể ghi nhận lượt xem tin.');
    }
  }

  @override
  Future<int> getOwnerTotalViews(String ownerId) async {
    try {
      final result = await _client
          .rpc<dynamic>(
            'owner_total_listing_views',
            params: {'target_owner_id': ownerId},
          )
          .timeout(_timeout);
      return _parseBigInt(result);
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể tải tổng lượt xem bài đăng.',
      );
    }
  }

  Future<Map<String, int>> _loadViewCounts(List<String> listingIds) async {
    if (listingIds.isEmpty) return const {};
    try {
      final result = await _client
          .rpc<dynamic>(
            'listing_view_counts',
            params: {'target_listing_ids': listingIds},
          )
          .timeout(_timeout);
      if (result is! List) return const {};

      final counts = <String, int>{};
      for (final raw in result) {
        if (raw is! Map) continue;
        final id = raw['listing_id']?.toString();
        if (id == null || id.isEmpty) continue;
        final count = _parseBigInt(raw['view_count']);
        counts[id] = count;
        _viewCountCache[id] = count;
      }
      return counts;
    } catch (_) {
      return const {};
    }
  }

  int _parseBigInt(Object? raw) {
    return switch (raw) {
      num n => n.toInt(),
      String s => int.tryParse(s) ?? 0,
      _ => 0,
    };
  }

  @override
  Future<Listing> createListing(CreateListingInput input) async {
    _validateContent(
      title: input.title,
      categoryId: input.categoryId,
      price: input.price,
      description: input.description,
      imageUrls: input.imageUrls,
    );

    final ownerId = _requireOwnerId();
    final listingId = _idGenerator();
    final prepared = _prepareImageUploads(
      ownerId: ownerId,
      listingId: listingId,
      imageInputs: input.imageUrls,
      allowExistingPaths: false,
    );

    Map<String, dynamic> insertedRow;
    try {
      insertedRow = await _client
          .from('listings')
          .insert({
            'id': listingId,
            'owner_id': ownerId,
            'title': input.title.trim(),
            'category_id': input.categoryId.trim(),
            'post_type': input.postType.code,
            'price': input.price,
            'condition': input.condition.code,
            'description': input.description.trim(),
            'image_paths': prepared.paths,
          })
          .select(_listingColumns)
          .single()
          .timeout(_timeout);
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể đăng tin lúc này. Vui lòng thử lại.',
      );
    }

    try {
      await _uploadImages(prepared.uploads);
    } catch (error) {
      // Nếu tải ảnh sau khi tạo bản ghi bị lỗi, cố gắng gỡ mềm bản ghi vừa tạo
      // để tránh tạo tin trống ảnh trên danh sách công khai.
      try {
        await _client
            .from('listings')
            .update({'sale_status': ListingSaleStatus.removed.code})
            .eq('id', listingId)
            .timeout(_timeout);
      } catch (_) {}
      throw _mapError(
        error,
        fallback: 'Đã tạo tin nhưng tải ảnh thất bại. Vui lòng kiểm tra ảnh và thử lại.',
      );
    }

    final listing = _mapRow(insertedRow);
    _safeNotifyListeners();
    return listing;
  }

  @override
  Future<Listing> updateListing({
    required String listingId,
    required UpdateListingInput input,
  }) async {
    _validateContent(
      title: input.title,
      categoryId: input.categoryId,
      price: input.price,
      description: input.description,
      imageUrls: input.imageUrls,
    );

    final ownerId = _requireOwnerId();
    final prepared = _prepareImageUploads(
      ownerId: ownerId,
      listingId: listingId,
      imageInputs: input.imageUrls,
      allowExistingPaths: true,
    );

    try {
      await _uploadImages(prepared.uploads);

      // Chỉ cập nhật nội dung bài đăng; giữ nguyên sale_status và is_hidden_by_admin.
      final row = await _client
          .from('listings')
          .update({
            'title': input.title.trim(),
            'category_id': input.categoryId.trim(),
            'price': input.price,
            'condition': input.condition.code,
            'description': input.description.trim(),
            'image_paths': prepared.paths,
          })
          .eq('id', listingId)
          .select(_listingColumns)
          .maybeSingle()
          .timeout(_timeout);

      if (row == null) {
        throw const ListingException(
          'Không tìm thấy tin hoặc bạn không còn quyền sửa bài đăng này.',
        );
      }

      final listing = _withCachedViewCount(_mapRow(row));
      _safeNotifyListeners();
      return listing;
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể cập nhật bài đăng. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<Listing> removeListing(String listingId) async {
    try {
      // Gỡ mềm bằng sale_status = 'removed' để giữ lịch sử hội thoại và cờ kiểm duyệt.
      final row = await _client
          .from('listings')
          .update({'sale_status': ListingSaleStatus.removed.code})
          .eq('id', listingId)
          .select(_listingColumns)
          .maybeSingle()
          .timeout(_timeout);

      if (row == null) {
        throw const ListingException(
          'Không tìm thấy tin hoặc bạn không còn quyền gỡ bài đăng này.',
        );
      }

      final listing = _withCachedViewCount(_mapRow(row));
      _safeNotifyListeners();
      return listing;
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể gỡ bài đăng lúc này. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<Listing> updateSaleStatus({
    required String listingId,
    required ListingSaleStatus saleStatus,
  }) async {
    if (saleStatus == ListingSaleStatus.removed) {
      throw const ListingException(
        'Vui lòng dùng chức năng gỡ tin để gỡ bài đăng.',
      );
    }

    try {
      // Chỉ gửi duy nhất cột sale_status; giữ nguyên is_hidden_by_admin và lịch sử chat.
      final row = await _client
          .from('listings')
          .update({'sale_status': saleStatus.code})
          .eq('id', listingId)
          .select(_listingColumns)
          .maybeSingle()
          .timeout(_timeout);

      if (row == null) {
        throw const ListingException(
          'Không thể cập nhật trạng thái tin. Tin có thể đã bị gỡ hoặc bạn không có quyền.',
        );
      }

      final listing = _withCachedViewCount(_mapRow(row));
      _safeNotifyListeners();
      return listing;
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể cập nhật trạng thái bán. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<Listing> setAdminHidden({
    required String listingId,
    required bool isHidden,
  }) async {
    try {
      await _client
          .rpc(
            'admin_set_hidden',
            params: {'target_id': listingId, 'hidden': isHidden},
          )
          .timeout(_timeout);
      final updated = await getListingById(listingId);
      if (updated == null) {
        throw const ListingException('Không tìm thấy bài đăng sau khi ẩn.');
      }
      _safeNotifyListeners();
      return updated;
    } catch (error) {
      throw _mapError(
        error,
        fallback: 'Không thể cập nhật trạng thái kiểm duyệt.',
      );
    }
  }

  @override
  Future<Uint8List?> loadListingImage(String imagePath) async {
    final cached = ListingLocalImageCache.get(imagePath);
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    if (imagePath.isEmpty ||
        imagePath.startsWith('http://') ||
        imagePath.startsWith('https://') ||
        imagePath.startsWith('local://') ||
        imagePath.startsWith('pending://') ||
        imagePath.startsWith('mock://')) {
      return null;
    }

    try {
      final bytes = await _client.storage
          .from(kListingsStorageBucket)
          .download(imagePath)
          .timeout(_timeout);
      if (bytes.isNotEmpty) {
        ListingLocalImageCache.put(imagePath, bytes);
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ListingCategoryOption>> getActiveCategories() async {
    try {
      final categories = await SupabaseCategoryRepository(_client)
          .getActiveCategories();
      if (categories.isEmpty) {
        return kDefaultListingCategories;
      }
      return List<ListingCategoryOption>.unmodifiable([
        for (final item in categories)
          ListingCategoryOption(id: item.id, label: item.label),
      ]);
    } catch (_) {
      return kDefaultListingCategories;
    }
  }

  Listing _mapRow(Map<String, dynamic> row) {
    final rawPaths = row['image_paths'];
    final paths = rawPaths is List
        ? rawPaths.map((e) => e.toString()).toList()
        : const <String>[];

    final rawPrice = row['price'];
    final parsedPrice = switch (rawPrice) {
      num n => n.toInt(),
      String s => int.tryParse(s) ?? 0,
      _ => 0,
    };

    return Listing(
      id: (row['id'] ?? '').toString(),
      postType: ListingPostType.fromCode(row['post_type']?.toString()),
      title: (row['title'] ?? '').toString(),
      categoryId: (row['category_id'] ?? 'other').toString(),
      price: parsedPrice,
      condition: ListingCondition.fromCode(row['condition']?.toString()),
      description: (row['description'] ?? '').toString(),
      imageUrls: List<String>.unmodifiable(paths),
      ownerId: (row['owner_id'] ?? '').toString(),
      ownerName: row['owner_name']?.toString() ?? ownerDisplayName ?? '',
      ownerSchool: row['owner_school']?.toString(),
      saleStatus: ListingSaleStatus.fromCode(row['sale_status']?.toString()),
      isHiddenByAdmin: row['is_hidden_by_admin'] == true,
      createdAt:
          DateTime.tryParse((row['created_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((row['updated_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  _PreparedImages _prepareImageUploads({
    required String ownerId,
    required String listingId,
    required List<String> imageInputs,
    required bool allowExistingPaths,
  }) {
    final paths = <String>[];
    final uploads = <_PendingStorageUpload>[];
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final prefix = '$ownerId/$listingId/';

    for (var i = 0; i < imageInputs.length; i++) {
      final raw = imageInputs[i].trim();
      final bytes = ListingLocalImageCache.get(raw);

      if (allowExistingPaths &&
          raw.startsWith(prefix) &&
          isValidListingStoragePath(
            raw,
            ownerId: ownerId,
            listingId: listingId,
          )) {
        paths.add(raw);
        continue;
      }

      if (bytes == null || bytes.isEmpty) {
        if (allowExistingPaths &&
            isValidListingStoragePath(
              raw,
              ownerId: ownerId,
              listingId: listingId,
            )) {
          paths.add(raw);
          continue;
        }
        throw const ListingException(
          'Không đọc được dữ liệu ảnh để tải lên. Vui lòng chọn lại ảnh.',
        );
      }

      if (bytes.length > kMaxListingImageBytes) {
        throw const ListingException(
          'Ảnh vượt quá giới hạn 5 MB. Vui lòng chọn ảnh nhẹ hơn.',
        );
      }

      final fileName = buildSafeListingFileName(
        sourceName: raw,
        index: i + 1,
        timestamp: timestamp,
      );
      final storagePath = '$ownerId/$listingId/$fileName';
      paths.add(storagePath);
      uploads.add(
        _PendingStorageUpload(
          storagePath: storagePath,
          bytes: bytes,
          mimeType: listingImageMimeType(fileName),
        ),
      );
    }

    return _PreparedImages(paths: paths, uploads: uploads);
  }

  Future<void> _uploadImages(List<_PendingStorageUpload> uploads) async {
    for (final upload in uploads) {
      await _client.storage
          .from(kListingsStorageBucket)
          .uploadBinary(
            upload.storagePath,
            upload.bytes,
            fileOptions: FileOptions(
              contentType: upload.mimeType,
              upsert: true,
            ),
          )
          .timeout(_timeout);
      ListingLocalImageCache.put(upload.storagePath, upload.bytes);
    }
  }

  void _validateContent({
    required String title,
    required String categoryId,
    required int price,
    required String description,
    required List<String> imageUrls,
  }) {
    if (imageUrls.isEmpty) {
      throw const ListingException('Cần ít nhất 1 ảnh sản phẩm.');
    }
    if (title.trim().isEmpty) {
      throw const ListingException('Tiêu đề không được để trống.');
    }
    if (categoryId.trim().isEmpty) {
      throw const ListingException('Vui lòng chọn danh mục.');
    }
    if (price < 0) {
      throw const ListingException('Giá không được âm.');
    }
    if (description.trim().isEmpty) {
      throw const ListingException('Mô tả không được để trống.');
    }
  }

  ListingException _mapError(Object error, {required String fallback}) {
    if (error is ListingException) return error;
    if (kDebugMode) {
      debugPrint('SupabaseListingRepository error: $error');
    }
    if (error is SocketException || error is TimeoutException) {
      return const ListingException(
        'Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và thử lại.',
      );
    }
    if (error is PostgrestException) {
      if (error.code == '42501') {
        return const ListingPermissionException(
          'Bạn không có quyền thực hiện thao tác này hoặc tài khoản đang bị khóa.',
        );
      }
      if (error.code == '23514' &&
          error.message.toLowerCase().contains('danh mục')) {
        return const ListingException(
          'Danh mục đã chọn hiện không còn hiển thị. Vui lòng chọn danh mục khác.',
        );
      }
      return ListingException(fallback);
    }
    if (error is StorageException) {
      return const ListingException(
        'Không thể tải ảnh lên máy chủ. Kiểm tra định dạng (jpg, png, webp) tối đa 5 MB.',
      );
    }
    return ListingException(fallback);
  }
}

class _PreparedImages {
  const _PreparedImages({required this.paths, required this.uploads});

  final List<String> paths;
  final List<_PendingStorageUpload> uploads;
}

class _PendingStorageUpload {
  const _PendingStorageUpload({
    required this.storagePath,
    required this.bytes,
    required this.mimeType,
  });

  final String storagePath;
  final Uint8List bytes;
  final String mimeType;
}

/// Tạo UUID v4 chuẩn (chữ thường) bằng nguồn ngẫu nhiên an toàn.
String generateListingUuidV4([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  String hex(int start, int end) {
    final buffer = StringBuffer();
    for (var i = start; i < end; i++) {
      buffer.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

/// Chuẩn hóa tên tệp ảnh khớp regex `^[a-zA-Z0-9_-]+[.](jpg|jpeg|png|webp)$`.
String buildSafeListingFileName({
  required String sourceName,
  required int index,
  required int timestamp,
}) {
  final lastSegment = sourceName.split('/').last.split('\\').last;
  final dotIndex = lastSegment.lastIndexOf('.');
  final rawExt = dotIndex >= 0
      ? lastSegment.substring(dotIndex + 1).toLowerCase()
      : '';
  final ext = switch (rawExt) {
    'jpg' || 'jpeg' || 'png' || 'webp' => rawExt,
    _ => 'jpg',
  };

  final rawStem = dotIndex >= 0
      ? lastSegment.substring(0, dotIndex)
      : lastSegment;
  final cleanedStem = rawStem
      .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final shortStem = cleanedStem.length > 24
      ? cleanedStem.substring(0, 24)
      : cleanedStem;
  final stemPart = shortStem.isEmpty ? 'photo' : shortStem;
  return 'img_${index}_${timestamp}_$stemPart.$ext';
}

/// Kiểm tra đường dẫn ảnh có khớp cấu trúc Storage của migration #8 không.
bool isValidListingStoragePath(
  String path, {
  required String ownerId,
  required String listingId,
}) {
  final pattern = RegExp(
    '^${RegExp.escape(ownerId)}/${RegExp.escape(listingId)}/[a-zA-Z0-9_-]+[.](jpg|jpeg|png|webp)\$',
  );
  return pattern.hasMatch(path);
}

String listingImageMimeType(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}
