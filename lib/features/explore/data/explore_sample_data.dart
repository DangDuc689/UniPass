import '../models/explore_models.dart';

/// Danh mục mẫu dùng tạm cho màn Khám phá.
///
/// Mã danh mục thống nhất 100% với Issue #7 (`lib/features/categories/`) và
/// Issue #3 (`lib/features/listings/`). Danh mục `fashion` đang ẩn để kiểm chứng
/// bộ lọc chỉ hiển thị danh mục đang hoạt động.
const List<ExploreCategory> kSampleExploreCategories = [
  ExploreCategory(id: 'textbooks', label: 'Giáo trình'),
  ExploreCategory(id: 'electronics', label: 'Đồ điện tử'),
  ExploreCategory(id: 'household', label: 'Đồ gia dụng'),
  ExploreCategory(id: 'study_supplies', label: 'Dụng cụ học tập'),
  ExploreCategory(id: 'fashion', label: 'Thời trang', isHidden: true),
  ExploreCategory(id: 'vehicles', label: 'Xe cộ'),
  ExploreCategory(id: 'other', label: 'Khác'),
];

/// Thời điểm chuẩn cố định giúp dữ liệu mẫu nhất quán khi chạy độc lập.
DateTime defaultExploreReferenceTime() => DateTime.now();

/// Dữ liệu tin bán mẫu đa dạng cho Issue #5.
///
/// Bao gồm:
/// - 6 tin công khai (`active`, `isHiddenByAdmin: false`) thuộc nhiều danh mục,
///   giá và thời điểm đăng khác nhau (trong đó có nhiều giáo trình Giải tích
///   khác giá để kiểm thử lọc kết hợp AND và sắp xếp).
/// - 1 tin đã bán (`sold`), 1 tin bị kiểm duyệt ẩn (`isHiddenByAdmin: true`)
///   và 1 tin đã gỡ (`removed`) để kiểm chứng lọc trạng thái công khai.
List<ExploreListing> createSampleExploreListings({DateTime? referenceTime}) {
  final now = referenceTime ?? defaultExploreReferenceTime();

  return [
    ExploreListing(
      id: 'listing_001',
      title: 'Giáo trình Giải tích 1',
      categoryId: 'textbooks',
      price: 85000,
      condition: ExploreListingCondition.likeNew,
      description:
          'Sách còn sạch, chỉ ghi chú bằng bút chì vài trang. '
          'Mình có thể gặp bạn ở thư viện trường.',
      imageUrls: const ['assets/explore/calculus.jpg'],
      sellerId: 'seller_minh_anh',
      sellerName: 'Minh Anh',
      sellerSchool: 'ĐH Bách khoa',
      saleStatus: ExploreSaleStatus.active,
      isHiddenByAdmin: false,
      createdAt: now.subtract(const Duration(minutes: 5)),
    ),
    ExploreListing(
      id: 'listing_002',
      title: 'Tai nghe Sony',
      categoryId: 'electronics',
      price: 450000,
      condition: ExploreListingCondition.likeNew,
      description:
          'Tai nghe chụp tai Bluetooth ít dùng, pin còn tốt và đầy đủ cáp sạc. '
          'Giao dịch trực tiếp tại sảnh khu A.',
      imageUrls: const ['assets/explore/headphones.jpg'],
      sellerId: 'seller_hoang_nam',
      sellerName: 'Hoàng Nam',
      sellerSchool: 'ĐH Kinh tế',
      saleStatus: ExploreSaleStatus.active,
      isHiddenByAdmin: false,
      createdAt: now.subtract(const Duration(minutes: 12)),
    ),
    ExploreListing(
      id: 'listing_003',
      title: 'Đèn bàn học',
      categoryId: 'household',
      price: 120000,
      condition: ExploreListingCondition.good,
      description:
          'Đèn bàn học ánh sáng vàng ấm bảo vệ mắt, cổ đèn xoay linh hoạt. '
          'Tặng kèm bóng LED đang dùng ổn định.',
      imageUrls: const ['assets/explore/desk_lamp.jpg'],
      sellerId: 'seller_thao_vy',
      sellerName: 'Thảo Vy',
      sellerSchool: 'ĐH KHTN',
      saleStatus: ExploreSaleStatus.active,
      isHiddenByAdmin: false,
      createdAt: now.subtract(const Duration(minutes: 28)),
    ),
    ExploreListing(
      id: 'listing_004',
      title: 'Balo vải canvas',
      categoryId: 'other',
      price: 160000,
      condition: ExploreListingCondition.good,
      description:
          'Balo đựng vừa laptop 15.6 inch, vải dày dặn, khóa kéo còn mượt. '
          'Mình đổi balo nhỏ hơn nên nhượng lại.',
      imageUrls: const ['assets/explore/backpack.jpg'],
      sellerId: 'seller_quoc_bao',
      sellerName: 'Quốc Bảo',
      sellerSchool: 'ĐH Sư phạm',
      saleStatus: ExploreSaleStatus.active,
      isHiddenByAdmin: false,
      createdAt: now.subtract(const Duration(hours: 1)),
    ),
    ExploreListing(
      id: 'listing_005',
      title: 'Giáo trình Giải tích 2',
      categoryId: 'textbooks',
      price: 195000,
      condition: ExploreListingCondition.brandNew,
      description:
          'Bản in mới kèm tập đề ôn thi cuối kỳ có lời giải chi tiết. '
          'Chưa viết bút bi, bọc bìa cẩn thận.',
      imageUrls: const ['assets/explore/calculus.jpg'],
      sellerId: 'seller_minh_khoi',
      sellerName: 'Minh Khôi',
      sellerSchool: 'ĐH KHTN',
      saleStatus: ExploreSaleStatus.active,
      isHiddenByAdmin: false,
      createdAt: now.subtract(const Duration(hours: 2)),
    ),
    ExploreListing(
      id: 'listing_006',
      title: 'Bài tập Giải tích nâng cao',
      categoryId: 'textbooks',
      price: 60000,
      condition: ExploreListingCondition.fair,
      description:
          'Sổ tổng hợp bài tập Giải tích 1 & 2 kèm ghi chú công thức nhanh, '
          'phù hợp ôn thi giữa kỳ và cuối kỳ.',
      imageUrls: const ['assets/explore/calculus.jpg'],
      sellerId: 'seller_minh_anh',
      sellerName: 'Minh Anh',
      sellerSchool: 'ĐH Bách khoa',
      saleStatus: ExploreSaleStatus.active,
      isHiddenByAdmin: false,
      createdAt: now.subtract(const Duration(hours: 3)),
    ),
    // Tin đã bán: không được hiển thị trong danh sách công khai.
    ExploreListing(
      id: 'listing_007',
      title: 'Giáo trình Cấu trúc dữ liệu',
      categoryId: 'textbooks',
      price: 70000,
      condition: ExploreListingCondition.good,
      description: 'Đã giao dịch xong với sinh viên cùng khoa.',
      imageUrls: const ['assets/explore/calculus.jpg'],
      sellerId: 'seller_ngoc_lan',
      sellerName: 'Ngọc Lan',
      sellerSchool: 'ĐH KHTN',
      saleStatus: ExploreSaleStatus.sold,
      isHiddenByAdmin: false,
      createdAt: now.subtract(const Duration(days: 1)),
    ),
    // Tin bị ẩn do kiểm duyệt: giữ nguyên trạng thái bán nhưng ẩn công khai.
    ExploreListing(
      id: 'listing_008',
      title: 'Vé sự kiện sinh viên',
      categoryId: 'other',
      price: 50000,
      condition: ExploreListingCondition.brandNew,
      description: 'Tin mẫu dùng kiểm tra trường hợp bị kiểm duyệt ẩn.',
      imageUrls: const ['assets/explore/backpack.jpg'],
      sellerId: 'seller_tuan_kiet',
      sellerName: 'Tuấn Kiệt',
      sellerSchool: 'ĐH Kinh tế',
      saleStatus: ExploreSaleStatus.active,
      isHiddenByAdmin: true,
      createdAt: now.subtract(const Duration(days: 2)),
    ),
    // Tin đã gỡ bởi người bán: không hiển thị công khai.
    ExploreListing(
      id: 'listing_009',
      title: 'Tai nghe cũ hỏng mic',
      categoryId: 'electronics',
      price: 90000,
      condition: ExploreListingCondition.used,
      description: 'Người bán đã gỡ tin.',
      imageUrls: const ['assets/explore/headphones.jpg'],
      sellerId: 'seller_gia_huy',
      sellerName: 'Gia Huy',
      sellerSchool: 'ĐH Bách khoa',
      saleStatus: ExploreSaleStatus.removed,
      isHiddenByAdmin: false,
      createdAt: now.subtract(const Duration(days: 3)),
    ),
  ];
}
