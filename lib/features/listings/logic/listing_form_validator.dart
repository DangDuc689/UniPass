import 'dart:typed_data';

import '../models/listing_models.dart';

/// Trạng thái tải lên của từng ảnh trong biểu mẫu.
enum ListingPhotoUploadStatus { uploading, uploaded, failed }

/// Đại diện một ảnh đang nằm trong biểu mẫu đăng/sửa tin.
class ListingFormPhoto {
  const ListingFormPhoto({
    required this.id,
    required this.label,
    required this.sourceName,
    required this.status,
    this.bytes,
    this.uploadedUrl,
    this.errorMessage,
  });

  final String id;
  final String label;
  final String sourceName;
  final ListingPhotoUploadStatus status;
  final Uint8List? bytes;
  final String? uploadedUrl;
  final String? errorMessage;

  bool get isUploading => status == ListingPhotoUploadStatus.uploading;
  bool get isUploaded =>
      status == ListingPhotoUploadStatus.uploaded &&
      uploadedUrl != null &&
      uploadedUrl!.isNotEmpty;
  bool get hasError => status == ListingPhotoUploadStatus.failed;

  ListingFormPhoto copyWith({
    String? id,
    String? label,
    String? sourceName,
    ListingPhotoUploadStatus? status,
    Uint8List? bytes,
    String? uploadedUrl,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ListingFormPhoto(
      id: id ?? this.id,
      label: label ?? this.label,
      sourceName: sourceName ?? this.sourceName,
      status: status ?? this.status,
      bytes: bytes ?? this.bytes,
      uploadedUrl: uploadedUrl ?? this.uploadedUrl,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Kết quả kiểm tra hợp lệ của toàn bộ biểu mẫu đăng/sửa tin.
class ListingFormValidationResult {
  const ListingFormValidationResult({
    this.photoError,
    this.titleError,
    this.categoryError,
    this.priceError,
    this.conditionError,
    this.descriptionError,
    this.parsedPrice,
  });

  final String? photoError;
  final String? titleError;
  final String? categoryError;
  final String? priceError;
  final String? conditionError;
  final String? descriptionError;
  final int? parsedPrice;

  bool get isValid =>
      photoError == null &&
      titleError == null &&
      categoryError == null &&
      priceError == null &&
      conditionError == null &&
      descriptionError == null &&
      parsedPrice != null;
}

/// Bộ hàm kiểm tra trường bắt buộc, giá hợp lệ và định dạng giá tiền VND.
abstract final class ListingFormValidator {
  static const int minTitleLength = 3;
  static const int minDescriptionLength = 10;

  /// Phân tích chuỗi giá người dùng nhập (hỗ trợ dấu chấm/phẩy ngăn cách hàng nghìn).
  /// Trả về `null` nếu không phải số nguyên hợp lệ.
  static int? parsePrice(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final normalized = trimmed
        .replaceAll('.', '')
        .replaceAll(',', '')
        .replaceAll(' ', '')
        .replaceAll('đ', '')
        .replaceAll('Đ', '');

    if (normalized.isEmpty) return null;
    return int.tryParse(normalized);
  }

  /// Định dạng số nguyên thành chuỗi ngăn cách hàng nghìn kiểu Việt Nam (VD: `85000` -> `85.000`).
  static String formatPrice(int price) {
    final isNegative = price < 0;
    final digits = price.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final positionFromRight = digits.length - i;
      if (i > 0 && positionFromRight % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return isNegative ? '-$buffer' : buffer.toString();
  }

  /// Định dạng giá hiển thị cho bài đăng: tin bán giá 0 hiển thị "Miễn phí".
  static String formatListingPrice(
    int price, {
    ListingPostType postType = ListingPostType.sell,
  }) {
    if (postType == ListingPostType.sell && price == 0) {
      return 'Miễn phí';
    }
    return '${formatPrice(price)} đ';
  }

  static String? validatePhotos(List<ListingFormPhoto> photos) {
    if (photos.any((photo) => photo.isUploading)) {
      return 'Đang tải ảnh lên, vui lòng chờ hoàn tất';
    }
    if (photos.any((photo) => photo.hasError)) {
      return 'Có ảnh tải lên bị lỗi. Chạm vào ảnh lỗi để thử lại hoặc xóa bỏ';
    }
    final uploadedCount = photos.where((photo) => photo.isUploaded).length;
    if (uploadedCount < 1) {
      return 'Cần ít nhất 1 ảnh sản phẩm';
    }
    return null;
  }

  static String? validateTitle(String rawTitle) {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập tiêu đề';
    }
    if (trimmed.length < minTitleLength) {
      return 'Tiêu đề cần ít nhất $minTitleLength ký tự';
    }
    return null;
  }

  static String? validateCategory(String? categoryId) {
    if (categoryId == null || categoryId.trim().isEmpty) {
      return 'Vui lòng chọn danh mục';
    }
    return null;
  }

  static String? validatePrice(
    String rawPrice, {
    bool requirePositive = false,
  }) {
    final trimmed = rawPrice.trim();
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập giá bán';
    }
    final parsed = parsePrice(trimmed);
    if (parsed == null) {
      return 'Giá phải là số hợp lệ';
    }
    if (parsed < 0) {
      return 'Giá không được âm';
    }
    if (requirePositive && parsed == 0) {
      return 'Giá bán phải lớn hơn 0 hoặc bật Cho tặng miễn phí';
    }
    return null;
  }

  static String? validateCondition(ListingCondition? condition) {
    if (condition == null) {
      return 'Vui lòng chọn tình trạng món đồ';
    }
    return null;
  }

  static String? validateDescription(String rawDescription) {
    final trimmed = rawDescription.trim();
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập mô tả sản phẩm';
    }
    if (trimmed.length < minDescriptionLength) {
      return 'Mô tả cần ít nhất $minDescriptionLength ký tự';
    }
    return null;
  }

  static ListingFormValidationResult validateAll({
    required List<ListingFormPhoto> photos,
    required String title,
    required String? categoryId,
    required String priceText,
    required ListingCondition? condition,
    required String description,
    bool requirePositivePrice = false,
  }) {
    final priceError = validatePrice(
      priceText,
      requirePositive: requirePositivePrice,
    );
    return ListingFormValidationResult(
      photoError: validatePhotos(photos),
      titleError: validateTitle(title),
      categoryError: validateCategory(categoryId),
      priceError: priceError,
      conditionError: validateCondition(condition),
      descriptionError: validateDescription(description),
      parsedPrice: priceError == null ? parsePrice(priceText) : null,
    );
  }
}
