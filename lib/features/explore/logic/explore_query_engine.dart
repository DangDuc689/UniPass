import '../models/explore_models.dart';

// Hỗ trợ cả chữ có dấu dựng sẵn và dấu kết hợp do bàn phím nhập riêng.
final _searchReplacements = <RegExp, String>{
  RegExp('[àáảãạăằắẳẵặâầấẩẫậ]'): 'a',
  RegExp('[èéẻẽẹêềếểễệ]'): 'e',
  RegExp('[ìíỉĩị]'): 'i',
  RegExp('[òóỏõọôồốổỗộơờớởỡợ]'): 'o',
  RegExp('[ùúủũụưừứửữự]'): 'u',
  RegExp('[ỳýỷỹỵ]'): 'y',
  RegExp('đ'): 'd',
  RegExp(r'[\u0300\u0301\u0302\u0303\u0306\u0309\u031B\u0323]'): '',
  RegExp(r'\s+'): ' ',
};

/// Chuẩn hóa chuỗi tìm kiếm: viết thường, bỏ dấu tiếng Việt và gộp khoảng trắng.
String normalizeExploreSearchKey(String text) {
  var key = text.toLowerCase();
  for (final entry in _searchReplacements.entries) {
    key = key.replaceAll(entry.key, entry.value);
  }
  return key.trim();
}

/// Kiểm tra và chuyển chuỗi giá người dùng nhập thành số nguyên không âm.
({int? value, String? error}) parseExplorePriceInput(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return (value: null, error: null);
  }

  if (trimmed.startsWith('-')) {
    return (value: null, error: 'Giá không được âm.');
  }

  // Cho phép dấu chấm, dấu phẩy hoặc khoảng trắng ngăn cách hàng nghìn.
  final compact = trimmed.replaceAll(RegExp(r'[\s.,]'), '');
  if (compact.isEmpty || !RegExp(r'^\d+$').hasMatch(compact)) {
    return (value: null, error: 'Vui lòng chỉ nhập số hợp lệ.');
  }

  final parsed = int.tryParse(compact);
  if (parsed == null) {
    return (value: null, error: 'Giá quá lớn, vui lòng nhập lại.');
  }

  return (value: parsed, error: null);
}

/// Kiểm tra tính hợp lệ của cặp giá tối thiểu và tối đa trong bộ lọc.
ExplorePriceRangeValidation validateExplorePriceRange({
  required String minText,
  required String maxText,
}) {
  final minParsed = parseExplorePriceInput(minText);
  final maxParsed = parseExplorePriceInput(maxText);

  String? rangeError;
  if (minParsed.error == null &&
      maxParsed.error == null &&
      minParsed.value != null &&
      maxParsed.value != null &&
      minParsed.value! > maxParsed.value!) {
    rangeError = 'Giá tối thiểu không được lớn hơn giá tối đa.';
  }

  return ExplorePriceRangeValidation(
    minPrice: minParsed.value,
    maxPrice: maxParsed.value,
    minError: minParsed.error,
    maxError: maxParsed.error,
    rangeError: rangeError,
  );
}

/// Lọc tin công khai theo điều kiện AND (từ khóa tiêu đề + danh mục + khoảng giá)
/// và sắp xếp theo tiêu chí đã chọn.
List<ExploreListing> filterAndSortListings(
  Iterable<ExploreListing> source,
  ExploreFilter filter,
) {
  final normalizedQuery = normalizeExploreSearchKey(filter.query);
  final selectedCategory = filter.categoryId?.trim();

  final filtered = source.where((listing) {
    // Luôn loại tin đã bán, đã giữ chỗ, đã gỡ hoặc bị kiểm duyệt ẩn.
    if (!listing.isPubliclyActive) return false;

    if (filter.onlyFree) {
      if (!listing.isFree) return false;
    } else if (filter.postType != null && listing.postType != filter.postType) {
      return false;
    }

    if (normalizedQuery.isNotEmpty &&
        !normalizeExploreSearchKey(listing.title).contains(normalizedQuery)) {
      return false;
    }

    if (selectedCategory != null &&
        selectedCategory.isNotEmpty &&
        listing.categoryId != selectedCategory) {
      return false;
    }

    if (!filter.onlyFree) {
      if (filter.minPrice != null && listing.price < filter.minPrice!) {
        return false;
      }

      if (filter.maxPrice != null && listing.price > filter.maxPrice!) {
        return false;
      }
    }

    return true;
  }).toList();

  final effectiveSort = filter.onlyFree
      ? ExploreSortOrder.newest
      : filter.sortOrder;

  filtered.sort((a, b) {
    switch (effectiveSort) {
      case ExploreSortOrder.newest:
        final timeCompare = b.createdAt.compareTo(a.createdAt);
        return timeCompare != 0 ? timeCompare : a.id.compareTo(b.id);
      case ExploreSortOrder.priceAsc:
        final priceCompare = a.price.compareTo(b.price);
        return priceCompare != 0
            ? priceCompare
            : b.createdAt.compareTo(a.createdAt);
      case ExploreSortOrder.priceDesc:
        final priceCompare = b.price.compareTo(a.price);
        return priceCompare != 0
            ? priceCompare
            : b.createdAt.compareTo(a.createdAt);
    }
  });

  return List<ExploreListing>.unmodifiable(filtered);
}
