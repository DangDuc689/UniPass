import 'package:flutter/foundation.dart';

import '../models/listing_models.dart';
import '../services/listing_image_uploader.dart';
import 'sample_listings.dart';

/// Ngoại lệ chung cho các thao tác dữ liệu bài đăng.
class ListingException implements Exception {
  const ListingException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Ngoại lệ khi người dùng cố sửa/gỡ tin không thuộc quyền sở hữu.
class ListingPermissionException extends ListingException {
  const ListingPermissionException([
    super.message = 'Bạn không có quyền thao tác trên bài đăng này.',
  ]);
}

/// Hợp đồng đọc/ghi dữ liệu bài đăng dùng chung cho dữ liệu mẫu và backend thật.
/// Thành viên C gọi [getPublicListings] và [getListingById] qua cùng giao diện này.
abstract class ListingRepository extends ChangeNotifier {
  /// Đọc danh sách tin công khai đang bán.
  /// Tự động loại tin đã gỡ ([ListingSaleStatus.removed]), đã bán ([ListingSaleStatus.sold]),
  /// đã giữ chỗ ([ListingSaleStatus.reserved]) và tin bị ẩn do kiểm duyệt (`isHiddenByAdmin == true`).
  Future<List<Listing>> getPublicListings({
    ListingListQuery query = const ListingListQuery(),
  });

  /// Đọc chi tiết một bài đăng theo [listingId].
  /// Trả về `null` nếu không tồn tại, hoặc tin đã gỡ / bị ẩn với người xem không phải chủ tin.
  Future<Listing?> getListingById(String listingId, {String? viewerUserId});

  /// Đọc danh sách tin của một chủ tin cụ thể (dùng cho tab "Tin của tôi").
  Future<List<Listing>> getListingsByOwner(
    String ownerId, {
    bool includeRemoved = false,
  });

  /// Tạo tin mới gắn với tài khoản hiện tại, lưu thời điểm đăng và trạng thái ban đầu Đang bán.
  Future<Listing> createListing(CreateListingInput input);

  /// Chủ tin sửa nội dung bài đăng (giữ nguyên trạng thái bán và trạng thái ẩn do kiểm duyệt).
  Future<Listing> updateListing({
    required String listingId,
    required UpdateListingInput input,
  });

  /// Chủ tin gỡ bài đăng khỏi danh sách công khai (chỉ đổi `saleStatus` thành `removed`).
  Future<Listing> removeListing(String listingId);

  /// Chủ tin đổi trạng thái bán (`Đang bán` / `Đã giữ chỗ` / `Đã bán`), không đụng trường kiểm duyệt.
  Future<Listing> updateSaleStatus({
    required String listingId,
    required ListingSaleStatus saleStatus,
  });

  /// Admin (phần D) bật/tắt trạng thái ẩn do kiểm duyệt, không đụng trạng thái bán của chủ tin.
  Future<Listing> setAdminHidden({
    required String listingId,
    required bool isHidden,
  });

  /// Tải dữ liệu byte của ảnh bài đăng (hỗ trợ bucket private Supabase hoặc cache cục bộ).
  Future<Uint8List?> loadListingImage(String imagePath) async {
    return ListingLocalImageCache.get(imagePath);
  }

  /// Lấy danh sách danh mục đang hiển thị cho biểu mẫu đăng/sửa tin.
  Future<List<ListingCategoryOption>> getActiveCategories() async {
    return kDefaultListingCategories;
  }

  /// Ghi nhận một lượt xem tin (mỗi tài khoản tính tối đa 1 lượt/tin,
  /// không tính chủ tin, không tính tin đã ẩn hoặc đã gỡ) và trả về tổng lượt xem.
  Future<int> recordListingView(
    String listingId, {
    String? viewerUserId,
  }) async {
    return 0;
  }

  /// Đọc tổng lượt xem trên tất cả tin chưa bị gỡ của một chủ tin (bàn giao cho #23).
  Future<int> getOwnerTotalViews(String ownerId) async {
    return 0;
  }
}

/// Cài đặt trong bộ nhớ có sẵn dữ liệu mẫu để chạy thử và bàn giao ngay cho C/A/D.
class InMemoryListingRepository extends ListingRepository {
  InMemoryListingRepository({
    List<Listing>? initialListings,
    CurrentListingOwnerProvider? currentOwnerProvider,
  }) : _listings = List<Listing>.from(
         initialListings ?? createSampleListings(),
       ),
       _currentOwnerProvider =
           currentOwnerProvider ?? (() => kDefaultDemoOwner);

  final List<Listing> _listings;
  final Map<String, Set<String>> _viewersByListing = <String, Set<String>>{};
  CurrentListingOwnerProvider _currentOwnerProvider;
  int _nextIdSequence = 100;

  ListingOwner get currentOwner => _currentOwnerProvider();

  int _effectiveViewCount(Listing listing) {
    return listing.viewCount + (_viewersByListing[listing.id]?.length ?? 0);
  }

  Listing _withViewCount(Listing listing) {
    final count = _effectiveViewCount(listing);
    return count == listing.viewCount
        ? listing
        : listing.copyWith(viewCount: count);
  }

  /// Cho phép thành viên A gắn provider tài khoản thật hoặc chuyển tài khoản khi kiểm thử.
  void setCurrentOwnerProvider(CurrentListingOwnerProvider provider) {
    _currentOwnerProvider = provider;
    notifyListeners();
  }

  @override
  Future<List<Listing>> getPublicListings({
    ListingListQuery query = const ListingListQuery(),
  }) async {
    final normalizedSearch = query.searchQuery?.trim().toLowerCase();

    final filtered = _listings.where((listing) {
      if (!listing.isPubliclyActive) return false;

      if (query.categoryId != null &&
          query.categoryId!.isNotEmpty &&
          listing.categoryId != query.categoryId) {
        return false;
      }

      if (query.onlyFree) {
        if (!listing.isFree) return false;
      } else {
        if (query.postType != null && listing.postType != query.postType) {
          return false;
        }

        if (query.minPrice != null && listing.price < query.minPrice!) {
          return false;
        }

        if (query.maxPrice != null && listing.price > query.maxPrice!) {
          return false;
        }
      }

      if (normalizedSearch != null && normalizedSearch.isNotEmpty) {
        final inTitle = listing.title.toLowerCase().contains(normalizedSearch);
        final inDescription = listing.description.toLowerCase().contains(
          normalizedSearch,
        );
        if (!inTitle && !inDescription) return false;
      }

      return true;
    }).toList();

    final effectiveSort = query.onlyFree
        ? ListingSortOrder.newest
        : query.sortOrder;
    switch (effectiveSort) {
      case ListingSortOrder.newest:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case ListingSortOrder.priceAsc:
        filtered.sort((a, b) => a.price.compareTo(b.price));
      case ListingSortOrder.priceDesc:
        filtered.sort((a, b) => b.price.compareTo(a.price));
    }

    return List<Listing>.unmodifiable(filtered.map(_withViewCount));
  }

  @override
  Future<Listing?> getListingById(
    String listingId, {
    String? viewerUserId,
  }) async {
    final index = _listings.indexWhere((item) => item.id == listingId);
    if (index == -1) return null;

    final listing = _listings[index];
    final isOwner = viewerUserId != null && viewerUserId == listing.ownerId;

    if (listing.saleStatus == ListingSaleStatus.removed) {
      return null;
    }
    if (listing.isHiddenByAdmin && !isOwner) {
      return null;
    }

    return _withViewCount(listing);
  }

  @override
  Future<List<Listing>> getListingsByOwner(
    String ownerId, {
    bool includeRemoved = false,
  }) async {
    final owned = _listings.where((listing) {
      if (listing.ownerId != ownerId) return false;
      if (!includeRemoved && listing.saleStatus == ListingSaleStatus.removed) {
        return false;
      }
      return true;
    }).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return List<Listing>.unmodifiable(owned.map(_withViewCount));
  }

  @override
  Future<int> recordListingView(
    String listingId, {
    String? viewerUserId,
  }) async {
    final index = _listings.indexWhere((item) => item.id == listingId);
    if (index == -1) return 0;

    final listing = _listings[index];
    final effectiveViewer = (viewerUserId ?? _currentOwnerProvider().id).trim();
    final isOwner =
        effectiveViewer.isNotEmpty && effectiveViewer == listing.ownerId;

    if (effectiveViewer.isNotEmpty && !isOwner && listing.isPubliclyActive) {
      final viewers = _viewersByListing.putIfAbsent(
        listingId,
        () => <String>{},
      );
      final inserted = viewers.add(effectiveViewer);
      if (inserted) {
        notifyListeners();
      }
    }

    if ((isOwner && listing.saleStatus != ListingSaleStatus.removed) ||
        listing.isPubliclyActive) {
      return _effectiveViewCount(listing);
    }
    return 0;
  }

  @override
  Future<int> getOwnerTotalViews(String ownerId) async {
    var total = 0;
    for (final listing in _listings) {
      if (listing.ownerId == ownerId &&
          listing.saleStatus != ListingSaleStatus.removed) {
        total += _effectiveViewCount(listing);
      }
    }
    return total;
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

    final owner = _currentOwnerProvider();
    final now = DateTime.now();
    _nextIdSequence++;

    final listing = Listing(
      id: 'listing_$_nextIdSequence',
      postType: input.postType,
      title: input.title.trim(),
      categoryId: input.categoryId.trim(),
      price: input.price,
      condition: input.condition,
      description: input.description.trim(),
      imageUrls: List<String>.unmodifiable(input.imageUrls),
      ownerId: owner.id,
      ownerName: owner.displayName,
      ownerSchool: owner.school,
      saleStatus: ListingSaleStatus.active,
      isHiddenByAdmin: false,
      createdAt: now,
      updatedAt: now,
    );

    _listings.insert(0, listing);
    notifyListeners();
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

    final index = _requireOwnedListingIndex(listingId);
    final existing = _listings[index];
    if (existing.saleStatus == ListingSaleStatus.removed) {
      throw const ListingException('Không thể sửa tin đã gỡ.');
    }

    final updated = existing.copyWith(
      title: input.title.trim(),
      categoryId: input.categoryId.trim(),
      price: input.price,
      condition: input.condition,
      description: input.description.trim(),
      imageUrls: List<String>.unmodifiable(input.imageUrls),
      updatedAt: DateTime.now(),
    );

    _listings[index] = updated;
    notifyListeners();
    return _withViewCount(updated);
  }

  @override
  Future<Listing> removeListing(String listingId) async {
    final index = _requireOwnedListingIndex(listingId);
    final updated = _listings[index].copyWith(
      saleStatus: ListingSaleStatus.removed,
      updatedAt: DateTime.now(),
    );

    _listings[index] = updated;
    notifyListeners();
    return _withViewCount(updated);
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

    final index = _requireOwnedListingIndex(listingId);
    final existing = _listings[index];
    if (existing.saleStatus == ListingSaleStatus.removed) {
      throw const ListingException('Không thể đổi trạng thái tin đã gỡ.');
    }

    final updated = existing.copyWith(
      saleStatus: saleStatus,
      updatedAt: DateTime.now(),
    );

    _listings[index] = updated;
    notifyListeners();
    return _withViewCount(updated);
  }

  @override
  Future<Listing> setAdminHidden({
    required String listingId,
    required bool isHidden,
  }) async {
    final index = _listings.indexWhere((item) => item.id == listingId);
    if (index == -1) {
      throw const ListingException('Không tìm thấy bài đăng.');
    }

    final updated = _listings[index].copyWith(
      isHiddenByAdmin: isHidden,
      updatedAt: DateTime.now(),
    );

    _listings[index] = updated;
    notifyListeners();
    return _withViewCount(updated);
  }

  int _requireOwnedListingIndex(String listingId) {
    final index = _listings.indexWhere((item) => item.id == listingId);
    if (index == -1) {
      throw const ListingException('Không tìm thấy bài đăng.');
    }
    final currentUserId = _currentOwnerProvider().id;
    if (_listings[index].ownerId != currentUserId) {
      throw const ListingPermissionException();
    }
    return index;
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
}

/// Điểm truy cập mặc định dùng chung cho màn "Tin của tôi" (B) và "Khám phá" (C).
/// Khi có backend thật hoặc module Auth của A, chỉ cần cấu hình lại instance tại đây.
abstract final class ListingsServiceLocator {
  static final InMemoryListingRepository _defaultRepository =
      InMemoryListingRepository();

  static ListingRepository _repository = _defaultRepository;

  static ListingRepository get repository => _repository;

  static ListingOwner get currentOwner => _defaultRepository.currentOwner;

  static void configure({
    ListingRepository? repository,
    CurrentListingOwnerProvider? currentOwnerProvider,
  }) {
    if (repository != null) {
      _repository = repository;
    }
    if (currentOwnerProvider != null &&
        _repository is InMemoryListingRepository) {
      (_repository as InMemoryListingRepository).setCurrentOwnerProvider(
        currentOwnerProvider,
      );
    }
  }
}
