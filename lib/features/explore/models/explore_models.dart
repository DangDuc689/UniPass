/// Danh mục sản phẩm dùng trong màn Khám phá và Bộ lọc.
///
/// Cấu trúc khớp với `Category` của Issue #7 (`lib/features/categories/`) để
/// dễ nối trực tiếp khi nhánh danh mục được merge vào `main`.
class ExploreCategory {
  const ExploreCategory({
    required this.id,
    required this.label,
    this.isHidden = false,
  });

  final String id;
  final String label;
  final bool isHidden;
}

/// Loại tin công khai trên màn Khám phá: Đang bán hoặc Tìm mua.
enum ExplorePostType {
  sell('sell', 'Đang bán'),
  buy('buy', 'Tìm mua');

  const ExplorePostType(this.code, this.label);

  final String code;
  final String label;

  static ExplorePostType fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ExplorePostType.sell;
  }
}

/// Trạng thái bán do người bán quản lý (phạm vi Issue #3/#4).
/// Tách độc lập hoàn toàn với cờ ẩn do kiểm duyệt (`isHiddenByAdmin` của Issue #8).
enum ExploreSaleStatus {
  active('active', 'Đang bán'),
  reserved('reserved', 'Đã giữ chỗ'),
  sold('sold', 'Đã bán'),
  removed('removed', 'Đã gỡ');

  const ExploreSaleStatus(this.code, this.label);

  final String code;
  final String label;

  static ExploreSaleStatus fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ExploreSaleStatus.active;
  }
}

/// Tình trạng món đồ (khớp mã của Issue #3).
enum ExploreListingCondition {
  brandNew('brand_new', 'Mới 100%'),
  likeNew('like_new', 'Như mới'),
  good('good', 'Tốt'),
  fair('fair', 'Khá'),
  used('used', 'Cũ');

  const ExploreListingCondition(this.code, this.label);

  final String code;
  final String label;

  static ExploreListingCondition fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ExploreListingCondition.likeNew;
  }
}

/// Thứ tự sắp xếp kết quả trên màn Khám phá.
enum ExploreSortOrder {
  newest('Mới nhất'),
  priceAsc('Giá thấp đến cao'),
  priceDesc('Giá cao đến thấp');

  const ExploreSortOrder(this.label);

  final String label;
}

/// Mô hình bài đăng dùng trong tính năng Khám phá và Chi tiết tin.
///
/// Các trường và trạng thái tương thích với `Listing` của Issue #3 để chuyển
/// sang dữ liệu thật qua adapter mà không cần đổi UI hay logic tìm kiếm/lọc.
class ExploreListing {
  const ExploreListing({
    required this.id,
    this.postType = ExplorePostType.sell,
    required this.title,
    required this.categoryId,
    required this.price,
    required this.condition,
    required this.description,
    required this.imageUrls,
    required this.sellerId,
    required this.sellerName,
    this.sellerSchool,
    this.saleStatus = ExploreSaleStatus.active,
    this.isHiddenByAdmin = false,
    this.viewCount = 0,
    required this.createdAt,
  });

  final String id;
  final ExplorePostType postType;
  final String title;
  final String categoryId;
  final int price;
  final ExploreListingCondition condition;
  final String description;
  final List<String> imageUrls;
  final String sellerId;
  final String sellerName;
  final String? sellerSchool;

  /// Trạng thái bán do chủ tin thay đổi.
  final ExploreSaleStatus saleStatus;

  /// Cờ ẩn do kiểm duyệt viên quản lý độc lập với [saleStatus].
  final bool isHiddenByAdmin;

  /// Tổng lượt xem tin (mỗi tài khoản tính tối đa 1 lượt/tin, không tính chủ tin).
  final int viewCount;

  final DateTime createdAt;

  /// Ảnh đại diện (ảnh đầu tiên của tin).
  String? get coverImageUrl => imageUrls.isEmpty ? null : imageUrls.first;

  /// Tin cho tặng miễn phí: tin đăng bán có giá 0 đ (tin Tìm mua giá 0 không tính).
  bool get isFree => postType == ExplorePostType.sell && price == 0;

  /// Chỉ tin đang bán và không bị ẩn do kiểm duyệt mới hiển thị công khai.
  bool get isPubliclyActive =>
      saleStatus == ExploreSaleStatus.active && !isHiddenByAdmin;

  ExploreListing copyWith({
    String? id,
    ExplorePostType? postType,
    String? title,
    String? categoryId,
    int? price,
    ExploreListingCondition? condition,
    String? description,
    List<String>? imageUrls,
    String? sellerId,
    String? sellerName,
    String? sellerSchool,
    ExploreSaleStatus? saleStatus,
    bool? isHiddenByAdmin,
    int? viewCount,
    DateTime? createdAt,
  }) {
    return ExploreListing(
      id: id ?? this.id,
      postType: postType ?? this.postType,
      title: title ?? this.title,
      categoryId: categoryId ?? this.categoryId,
      price: price ?? this.price,
      condition: condition ?? this.condition,
      description: description ?? this.description,
      imageUrls: imageUrls ?? List<String>.unmodifiable(this.imageUrls),
      sellerId: sellerId ?? this.sellerId,
      sellerName: sellerName ?? this.sellerName,
      sellerSchool: sellerSchool ?? this.sellerSchool,
      saleStatus: saleStatus ?? this.saleStatus,
      isHiddenByAdmin: isHiddenByAdmin ?? this.isHiddenByAdmin,
      viewCount: viewCount ?? this.viewCount,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// Bộ tiêu chí tìm kiếm, lọc và sắp xếp trên màn Khám phá.
class ExploreFilter {
  const ExploreFilter({
    this.query = '',
    this.postType,
    this.onlyFree = false,
    this.categoryId,
    this.minPrice,
    this.maxPrice,
    this.sortOrder = ExploreSortOrder.newest,
  });

  final String query;
  final ExplorePostType? postType;
  final bool onlyFree;
  final String? categoryId;
  final int? minPrice;
  final int? maxPrice;
  final ExploreSortOrder sortOrder;

  bool get hasSearchQuery => query.trim().isNotEmpty;

  bool get hasPriceFilter => !onlyFree && (minPrice != null || maxPrice != null);

  bool get hasActiveFilters => categoryId != null || hasPriceFilter;

  bool get hasQueryOrFilters => hasSearchQuery || hasActiveFilters;

  ExploreFilter copyWith({
    String? query,
    ExplorePostType? postType,
    bool? onlyFree,
    String? categoryId,
    bool clearCategory = false,
    int? minPrice,
    bool clearMinPrice = false,
    int? maxPrice,
    bool clearMaxPrice = false,
    ExploreSortOrder? sortOrder,
  }) {
    return ExploreFilter(
      query: query ?? this.query,
      postType: postType ?? this.postType,
      onlyFree: onlyFree ?? this.onlyFree,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      minPrice: clearMinPrice ? null : (minPrice ?? this.minPrice),
      maxPrice: clearMaxPrice ? null : (maxPrice ?? this.maxPrice),
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  /// Xóa bộ lọc danh mục và khoảng giá, giữ nguyên từ khóa, loại tin và cách sắp xếp.
  ExploreFilter clearFilters() {
    return ExploreFilter(
      query: query,
      postType: postType,
      onlyFree: onlyFree,
      sortOrder: onlyFree ? ExploreSortOrder.newest : sortOrder,
    );
  }

  /// Đặt lại toàn bộ bộ lọc và sắp xếp trong sheet Bộ lọc, giữ nguyên tab đang xem.
  ExploreFilter resetFilterSheet() {
    return ExploreFilter(query: query, postType: postType, onlyFree: onlyFree);
  }

  @override
  bool operator ==(Object other) {
    return other is ExploreFilter &&
        other.query == query &&
        other.postType == postType &&
        other.onlyFree == onlyFree &&
        other.categoryId == categoryId &&
        other.minPrice == minPrice &&
        other.maxPrice == maxPrice &&
        other.sortOrder == sortOrder;
  }

  @override
  int get hashCode => Object.hash(
    query,
    postType,
    onlyFree,
    categoryId,
    minPrice,
    maxPrice,
    sortOrder,
  );
}

/// Kết quả kiểm tra tính hợp lệ của khoảng giá tối thiểu/tối đa.
class ExplorePriceRangeValidation {
  const ExplorePriceRangeValidation({
    this.minPrice,
    this.maxPrice,
    this.minError,
    this.maxError,
    this.rangeError,
  });

  final int? minPrice;
  final int? maxPrice;
  final String? minError;
  final String? maxError;
  final String? rangeError;

  bool get isValid =>
      minError == null && maxError == null && rangeError == null;

  String? get primaryError => minError ?? maxError ?? rangeError;
}

/// Dữ liệu bàn giao từ trang Chi tiết tin sang tính năng Nhắn tin (Issue #6).
class ExploreChatTarget {
  const ExploreChatTarget({
    required this.listingId,
    required this.sellerId,
    required this.listingTitle,
    required this.listingPrice,
    required this.sellerName,
    this.sellerSchool,
  });

  final String listingId;
  final String sellerId;
  final String listingTitle;
  final int listingPrice;
  final String sellerName;
  final String? sellerSchool;

  @override
  bool operator ==(Object other) {
    return other is ExploreChatTarget &&
        other.listingId == listingId &&
        other.sellerId == sellerId &&
        other.listingTitle == listingTitle &&
        other.listingPrice == listingPrice &&
        other.sellerName == sellerName &&
        other.sellerSchool == sellerSchool;
  }

  @override
  int get hashCode => Object.hash(
    listingId,
    sellerId,
    listingTitle,
    listingPrice,
    sellerName,
    sellerSchool,
  );
}
