import 'package:intl/intl.dart';

import '../models/explore_models.dart';

final _vndFormatter = NumberFormat.decimalPattern('vi_VN');

/// Định dạng giá tiền Việt Nam, ví dụ: `85.000 đ`.
String formatVnd(int amount) => '${_vndFormatter.format(amount)} đ';

/// Định dạng giá hiển thị trên thẻ tin và Chi tiết tin: tin bán giá 0 hiện "Miễn phí".
String formatExploreListingPrice(ExploreListing listing) {
  if (listing.isFree) {
    return 'Miễn phí';
  }
  return formatVnd(listing.price);
}

/// Hiển thị số lượt xem bài đăng, ví dụ: `12 lượt xem`.
String formatViewCount(int count) => '$count lượt xem';

/// Định dạng số tiền trong ô nhập bộ lọc, ví dụ: `150.000`.
String formatPriceFieldValue(int amount) => _vndFormatter.format(amount);

/// Nhãn hiển thị ngắn gọn trên chip bộ lọc khoảng giá.
String? formatPriceRangeChipLabel({int? minPrice, int? maxPrice}) {
  if (minPrice == null && maxPrice == null) return null;
  if (minPrice != null && maxPrice != null) {
    return '${formatPriceFieldValue(minPrice)} – ${formatVnd(maxPrice)}';
  }
  if (minPrice != null) {
    return 'Từ ${formatVnd(minPrice)}';
  }
  return 'Dưới ${formatVnd(maxPrice!)}';
}

/// Hiển thị thời gian đăng tương đối bằng tiếng Việt.
String formatRelativeTime(
  DateTime createdAt, {
  DateTime? now,
  bool withSuffix = false,
}) {
  final current = now ?? DateTime.now();
  final diff = current.difference(createdAt);
  if (diff.inMinutes < 1) {
    return 'Vừa xong';
  }

  final suffix = withSuffix ? ' trước' : '';
  if (diff.inHours < 1) {
    return '${diff.inMinutes} phút$suffix';
  }
  if (diff.inDays < 1) {
    return '${diff.inHours} giờ$suffix';
  }
  return '${diff.inDays} ngày$suffix';
}

/// Dòng phụ dưới giá trên thẻ sản phẩm: `ĐH Bách khoa · 5 phút`.
String formatListingCardSubtitle(ExploreListing listing, {DateTime? now}) {
  final relative = formatRelativeTime(listing.createdAt, now: now);
  final school = listing.sellerSchool?.trim();
  if (school == null || school.isEmpty) {
    return relative;
  }
  return '$school · $relative';
}

/// Tìm tên hiển thị của danh mục theo [categoryId].
String resolveCategoryLabel(
  String categoryId,
  Iterable<ExploreCategory> categories,
) {
  for (final category in categories) {
    if (category.id == categoryId) {
      return category.label;
    }
  }
  return categoryId;
}
