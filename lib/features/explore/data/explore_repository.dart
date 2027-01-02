import '../logic/explore_query_engine.dart';
import '../models/explore_models.dart';
import 'explore_sample_data.dart';

/// Hợp đồng đọc dữ liệu cho màn Khám phá và Chi tiết tin (Issue #5).
///
/// Điểm tích hợp sau khi các PR của thành viên khác merge vào `main`:
/// - Nối [getPublicListings] và [getListingById] sang `ListingsServiceLocator.repository`
///   trong `lib/features/listings/` (Issue #3).
/// - Nối [getActiveCategories] sang `CategoryRepository.getActiveCategories()`
///   trong `lib/features/categories/` (Issue #7).
abstract interface class ExploreRepository {
  /// Lấy danh sách danh mục đang hoạt động (`isHidden == false`).
  Future<List<ExploreCategory>> getActiveCategories();

  /// Lấy danh sách tin đang bán công khai sau khi áp dụng tìm kiếm, lọc và sắp xếp.
  /// Tự động loại tin đã bán, đã giữ chỗ, đã gỡ và tin bị ẩn do kiểm duyệt.
  Future<List<ExploreListing>> getPublicListings({
    ExploreFilter filter = const ExploreFilter(),
  });

  /// Lấy chi tiết một tin theo [listingId].
  ///
  /// Trả về bản ghi đầy đủ (kể cả trạng thái `saleStatus` và `isHiddenByAdmin`)
  /// để màn Chi tiết hiển thị đúng thông báo nếu tin không còn công khai, hoặc
  /// `null` nếu tin không tồn tại / backend ẩn hoàn toàn khỏi người xem.
  Future<ExploreListing?> getListingById(String listingId);

  /// Ghi nhận lượt xem khi mở Chi tiết tin (mỗi tài khoản 1 lượt/tin, bỏ qua chủ tin,
  /// tin bị ẩn hoặc đã gỡ) và trả về tổng lượt xem hiện tại.
  Future<int?> recordListingView(
    String listingId, {
    String? viewerUserId,
  });
}

/// Nguồn dữ liệu mẫu trong bộ nhớ dùng khi chạy độc lập và kiểm thử.
class InMemoryExploreRepository implements ExploreRepository {
  InMemoryExploreRepository({
    List<ExploreListing>? initialListings,
    List<ExploreCategory>? initialCategories,
    DateTime? referenceTime,
  }) : _listings = List<ExploreListing>.from(
         initialListings ??
             createSampleExploreListings(referenceTime: referenceTime),
       ),
       _categories = List<ExploreCategory>.from(
         initialCategories ?? kSampleExploreCategories,
       );

  final List<ExploreListing> _listings;
  final List<ExploreCategory> _categories;
  final Map<String, Set<String>> _viewersByListing = <String, Set<String>>{};

  int _effectiveViewCount(ExploreListing listing) {
    return listing.viewCount + (_viewersByListing[listing.id]?.length ?? 0);
  }

  ExploreListing _withViewCount(ExploreListing listing) {
    final count = _effectiveViewCount(listing);
    return count == listing.viewCount
        ? listing
        : listing.copyWith(viewCount: count);
  }

  /// Đọc đồng bộ danh mục đang hoạt động cho lần dựng đầu tiên khi chạy mẫu.
  List<ExploreCategory> getActiveCategoriesSync() {
    return List<ExploreCategory>.unmodifiable(
      _categories.where((category) => !category.isHidden),
    );
  }

  /// Đọc đồng bộ tin công khai cho lần dựng đầu tiên khi chạy mẫu.
  List<ExploreListing> getPublicListingsSync({
    ExploreFilter filter = const ExploreFilter(),
  }) {
    return filterAndSortListings(_listings.map(_withViewCount), filter);
  }

  @override
  Future<List<ExploreCategory>> getActiveCategories() async {
    return getActiveCategoriesSync();
  }

  @override
  Future<List<ExploreListing>> getPublicListings({
    ExploreFilter filter = const ExploreFilter(),
  }) async {
    return getPublicListingsSync(filter: filter);
  }

  @override
  Future<ExploreListing?> getListingById(String listingId) async {
    for (final listing in _listings) {
      if (listing.id == listingId) {
        return _withViewCount(listing);
      }
    }
    return null;
  }

  @override
  Future<int?> recordListingView(
    String listingId, {
    String? viewerUserId,
  }) async {
    for (final listing in _listings) {
      if (listing.id != listingId) continue;
      final viewer = viewerUserId?.trim() ?? '';
      final isOwner = viewer.isNotEmpty && viewer == listing.sellerId;

      if (viewer.isNotEmpty && !isOwner && listing.isPubliclyActive) {
        _viewersByListing
            .putIfAbsent(listingId, () => <String>{})
            .add(viewer);
      }

      if ((isOwner && listing.saleStatus != ExploreSaleStatus.removed) ||
          listing.isPubliclyActive) {
        return _effectiveViewCount(listing);
      }
      return 0;
    }
    return null;
  }

  /// Mô phỏng thao tác đổi trạng thái bán của chủ tin (Issue #4) khi kiểm thử.
  /// Chỉ cập nhật [ExploreListing.saleStatus], giữ nguyên `isHiddenByAdmin`.
  void updateSaleStatus(String listingId, ExploreSaleStatus saleStatus) {
    final index = _listings.indexWhere((item) => item.id == listingId);
    if (index == -1) return;
    _listings[index] = _listings[index].copyWith(saleStatus: saleStatus);
  }

  /// Mô phỏng thao tác ẩn/hiện tin của quản trị viên (Issue #8) khi kiểm thử.
  /// Chỉ cập nhật [ExploreListing.isHiddenByAdmin], giữ nguyên `saleStatus`.
  void setAdminHidden(String listingId, bool isHidden) {
    final index = _listings.indexWhere((item) => item.id == listingId);
    if (index == -1) return;
    _listings[index] = _listings[index].copyWith(isHiddenByAdmin: isHidden);
  }
}
