/// Thông tin danh mục chuẩn dùng chung giữa B (listings), C (explore) và D (categories).
class ListingCategoryOption {
  const ListingCategoryOption({required this.id, required this.label});

  final String id;
  final String label;
}

/// Bộ mã danh mục mặc định (thống nhất với thành viên D trước khi nối backend).
const List<ListingCategoryOption> kDefaultListingCategories = [
  ListingCategoryOption(id: 'textbooks', label: 'Giáo trình'),
  ListingCategoryOption(id: 'electronics', label: 'Đồ điện tử'),
  ListingCategoryOption(id: 'household', label: 'Đồ gia dụng'),
  ListingCategoryOption(id: 'study_supplies', label: 'Dụng cụ học tập'),
  ListingCategoryOption(id: 'fashion', label: 'Thời trang'),
  ListingCategoryOption(id: 'vehicles', label: 'Xe cộ'),
  ListingCategoryOption(id: 'other', label: 'Khác'),
];

String listingCategoryLabel(
  String categoryId, {
  List<ListingCategoryOption> categories = kDefaultListingCategories,
}) {
  for (final category in categories) {
    if (category.id == categoryId) {
      return category.label;
    }
  }
  return categoryId;
}

/// Loại tin: đăng bán hoặc tìm mua.
enum ListingPostType {
  sell('sell', 'Đăng bán'),
  buy('buy', 'Tìm mua');

  const ListingPostType(this.code, this.label);

  final String code;
  final String label;

  static ListingPostType fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ListingPostType.sell;
  }
}

/// Tình trạng món đồ.
enum ListingCondition {
  brandNew('brand_new', 'Mới 100%'),
  likeNew('like_new', 'Như mới'),
  good('good', 'Tốt'),
  fair('fair', 'Khá'),
  used('used', 'Cũ');

  const ListingCondition(this.code, this.label);

  final String code;
  final String label;

  static ListingCondition fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ListingCondition.likeNew;
  }
}

/// Trạng thái bán (do chủ tin / phần B quản lý).
/// Tách hoàn toàn khỏi trường ẩn do kiểm duyệt (`isHiddenByAdmin`) của phần D.
enum ListingSaleStatus {
  active('active', 'Đang bán'),
  reserved('reserved', 'Đã giữ chỗ'),
  sold('sold', 'Đã bán'),
  removed('removed', 'Đã gỡ');

  const ListingSaleStatus(this.code, this.label);

  final String code;
  final String label;

  static ListingSaleStatus fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return ListingSaleStatus.active;
  }
}

/// Thông tin tài khoản hiện tại tối thiểu cần cho bài đăng (thống nhất với thành viên A).
class ListingOwner {
  const ListingOwner({
    required this.id,
    required this.displayName,
    this.school,
    this.avatarUrl,
  });

  final String id;
  final String displayName;
  final String? school;
  final String? avatarUrl;
}

/// Callback lấy chủ tin hiện tại từ module xác thực của thành viên A.
typedef CurrentListingOwnerProvider = ListingOwner Function();

/// Tài khoản sinh viên mặc định phục vụ chạy thử khi chưa nối module Auth của A.
const ListingOwner kDefaultDemoOwner = ListingOwner(
  id: 'student_current',
  displayName: 'Nguyễn Minh Quân',
  school: 'ĐH Công nghệ Thông tin',
);

/// Thực thể bài đăng dùng chung giữa B (listings), C (explore/chat) và D (admin).
class Listing {
  const Listing({
    required this.id,
    required this.postType,
    required this.title,
    required this.categoryId,
    required this.price,
    required this.condition,
    required this.description,
    required this.imageUrls,
    required this.ownerId,
    required this.ownerName,
    this.ownerSchool,
    required this.saleStatus,
    this.isHiddenByAdmin = false,
    this.viewCount = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final ListingPostType postType;
  final String title;
  final String categoryId;
  final int price;
  final ListingCondition condition;
  final String description;
  final List<String> imageUrls;

  /// Mã và thông tin hiển thị người đăng (từ tài khoản hiện tại của A).
  final String ownerId;
  final String ownerName;
  final String? ownerSchool;

  /// Trạng thái bán do chủ tin quản lý (ban đầu là [ListingSaleStatus.active]).
  final ListingSaleStatus saleStatus;

  /// Trạng thái ẩn do kiểm duyệt (do Admin / phần D quản lý độc lập).
  final bool isHiddenByAdmin;

  /// Tổng lượt xem tin (mỗi tài khoản tính tối đa 1 lượt/tin, không tính chủ tin).
  final int viewCount;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Ảnh bìa là ảnh đầu tiên trong danh sách.
  String? get coverImageUrl => imageUrls.isEmpty ? null : imageUrls.first;

  /// Tin cho tặng miễn phí: tin đăng bán có giá 0 đ (không thêm cột mới).
  bool get isFree => postType == ListingPostType.sell && price == 0;

  /// Tin chỉ xuất hiện công khai trong danh sách đang bán khi đang bán và không bị ẩn.
  bool get isPubliclyActive =>
      saleStatus == ListingSaleStatus.active && !isHiddenByAdmin;

  Listing copyWith({
    String? id,
    ListingPostType? postType,
    String? title,
    String? categoryId,
    int? price,
    ListingCondition? condition,
    String? description,
    List<String>? imageUrls,
    String? ownerId,
    String? ownerName,
    String? ownerSchool,
    ListingSaleStatus? saleStatus,
    bool? isHiddenByAdmin,
    int? viewCount,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Listing(
      id: id ?? this.id,
      postType: postType ?? this.postType,
      title: title ?? this.title,
      categoryId: categoryId ?? this.categoryId,
      price: price ?? this.price,
      condition: condition ?? this.condition,
      description: description ?? this.description,
      imageUrls: imageUrls ?? List<String>.unmodifiable(this.imageUrls),
      ownerId: ownerId ?? this.ownerId,
      ownerName: ownerName ?? this.ownerName,
      ownerSchool: ownerSchool ?? this.ownerSchool,
      saleStatus: saleStatus ?? this.saleStatus,
      isHiddenByAdmin: isHiddenByAdmin ?? this.isHiddenByAdmin,
      viewCount: viewCount ?? this.viewCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'postType': postType.code,
      'title': title,
      'categoryId': categoryId,
      'price': price,
      'condition': condition.code,
      'description': description,
      'imageUrls': imageUrls,
      'ownerId': ownerId,
      'ownerName': ownerName,
      'ownerSchool': ownerSchool,
      'saleStatus': saleStatus.code,
      'isHiddenByAdmin': isHiddenByAdmin,
      'viewCount': viewCount,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory Listing.fromMap(Map<String, Object?> map) {
    final rawImages = map['imageUrls'];
    final images = rawImages is List
        ? rawImages.map((e) => e.toString()).toList()
        : const <String>[];

    return Listing(
      id: (map['id'] ?? '').toString(),
      postType: ListingPostType.fromCode(map['postType']?.toString()),
      title: (map['title'] ?? '').toString(),
      categoryId: (map['categoryId'] ?? 'other').toString(),
      price: (map['price'] as num?)?.toInt() ?? 0,
      condition: ListingCondition.fromCode(map['condition']?.toString()),
      description: (map['description'] ?? '').toString(),
      imageUrls: List<String>.unmodifiable(images),
      ownerId: (map['ownerId'] ?? '').toString(),
      ownerName: (map['ownerName'] ?? '').toString(),
      ownerSchool: map['ownerSchool']?.toString(),
      saleStatus: ListingSaleStatus.fromCode(map['saleStatus']?.toString()),
      isHiddenByAdmin: map['isHiddenByAdmin'] == true,
      viewCount: (map['viewCount'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse((map['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((map['updatedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Kiểu sắp xếp cho hàm đọc danh sách công khai (phục vụ phần C).
enum ListingSortOrder { newest, priceAsc, priceDesc }

/// Tham số đầu vào chuẩn cho hàm đọc danh sách tin công khai.
class ListingListQuery {
  const ListingListQuery({
    this.searchQuery,
    this.categoryId,
    this.postType,
    this.onlyFree = false,
    this.minPrice,
    this.maxPrice,
    this.sortOrder = ListingSortOrder.newest,
  });

  final String? searchQuery;
  final String? categoryId;
  final ListingPostType? postType;
  final bool onlyFree;
  final int? minPrice;
  final int? maxPrice;
  final ListingSortOrder sortOrder;
}

/// Dữ liệu đầu vào khi tạo tin mới.
class CreateListingInput {
  const CreateListingInput({
    required this.postType,
    required this.title,
    required this.categoryId,
    required this.price,
    required this.condition,
    required this.description,
    required this.imageUrls,
  });

  final ListingPostType postType;
  final String title;
  final String categoryId;
  final int price;
  final ListingCondition condition;
  final String description;
  final List<String> imageUrls;
}

/// Dữ liệu đầu vào khi chủ tin cập nhật nội dung tin.
class UpdateListingInput {
  const UpdateListingInput({
    required this.title,
    required this.categoryId,
    required this.price,
    required this.condition,
    required this.description,
    required this.imageUrls,
  });

  final String title;
  final String categoryId;
  final int price;
  final ListingCondition condition;
  final String description;
  final List<String> imageUrls;
}
