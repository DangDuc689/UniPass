import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Ngoại lệ khi chọn hoặc tải ảnh bài đăng thất bại.
class ListingImageUploadException implements Exception {
  const ListingImageUploadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Dữ liệu ảnh vừa chọn từ thư viện thiết bị.
class PickedListingImage {
  const PickedListingImage({
    required this.name,
    required this.bytes,
    this.path,
  });

  final String name;
  final Uint8List bytes;
  final String? path;
}

/// Kho tạm trong bộ nhớ lưu byte ảnh đã chọn từ thư viện khi chưa nối Cloud Storage.
/// Giúp hiển thị đúng ảnh thật ở biểu mẫu, màn Tin của tôi và màn Khám phá.
abstract final class ListingLocalImageCache {
  static final Map<String, Uint8List> _cache = {};

  static void put(String url, Uint8List bytes) {
    _cache[url] = bytes;
  }

  static Uint8List? get(String? url) {
    if (url == null) return null;
    return _cache[url];
  }
}

/// Giao diện mở thư viện ảnh thiết bị (dễ thay thế khi viết kiểm thử).
abstract class ListingGalleryPicker {
  Future<List<PickedListingImage>> pickImagesFromGallery();
}

/// Cài đặt mặc định dùng `image_picker` để chọn một hoặc nhiều ảnh từ thư viện.
class DeviceListingGalleryPicker implements ListingGalleryPicker {
  DeviceListingGalleryPicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<List<PickedListingImage>> pickImagesFromGallery() async {
    final files = await _picker.pickMultiImage(imageQuality: 85);
    if (files.isEmpty) return const [];

    final picked = <PickedListingImage>[];
    for (final file in files) {
      final bytes = await file.readAsBytes();
      picked.add(
        PickedListingImage(name: file.name, path: file.path, bytes: bytes),
      );
    }
    return picked;
  }
}

/// Giao diện tải ảnh dùng chung để dễ thay thế bằng Firebase Storage / API thật sau này.
abstract class ListingImageUploader {
  Future<String> uploadImage({
    required String sourceName,
    required Uint8List bytes,
  });
}

/// Cài đặt cục bộ lưu ảnh vào bộ nhớ tạm và trả về URL chuẩn để gắn vào bài đăng.
class MockListingImageUploader implements ListingImageUploader {
  MockListingImageUploader({this.delay = const Duration(milliseconds: 300)});

  final Duration delay;
  int _uploadCounter = 0;

  @override
  Future<String> uploadImage({
    required String sourceName,
    required Uint8List bytes,
  }) async {
    await Future<void>.delayed(delay);

    if (bytes.isEmpty) {
      throw const ListingImageUploadException(
        'Tệp ảnh không hợp lệ hoặc rỗng. Vui lòng thử lại.',
      );
    }

    _uploadCounter++;
    final sanitized = sourceName.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9_.-]'),
      '_',
    );
    final url =
        'local://unipass/listings/${DateTime.now().millisecondsSinceEpoch}_${_uploadCounter}_$sanitized';
    ListingLocalImageCache.put(url, bytes);
    return url;
  }
}

/// Lưu tạm ảnh vào bộ nhớ để [SupabaseListingRepository] tải lên bucket riêng
/// `unipass-listings` ngay sau khi tạo hoặc cập nhật bản ghi tin.
class DeferredListingImageUploader implements ListingImageUploader {
  DeferredListingImageUploader({this.maxBytes = 5 * 1024 * 1024});

  static const Set<String> _allowedExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  final int maxBytes;
  int _counter = 0;

  @override
  Future<String> uploadImage({
    required String sourceName,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) {
      throw const ListingImageUploadException(
        'Tệp ảnh không hợp lệ hoặc rỗng. Vui lòng thử lại.',
      );
    }
    if (bytes.length > maxBytes) {
      throw const ListingImageUploadException(
        'Ảnh vượt quá giới hạn 5 MB. Vui lòng chọn ảnh nhẹ hơn.',
      );
    }

    final dotIndex = sourceName.lastIndexOf('.');
    if (dotIndex >= 0) {
      final ext = sourceName.substring(dotIndex + 1).toLowerCase();
      if (ext.isNotEmpty && !_allowedExtensions.contains(ext)) {
        throw const ListingImageUploadException(
          'Chỉ hỗ trợ ảnh JPG, JPEG, PNG hoặc WEBP.',
        );
      }
    }

    _counter++;
    final sanitized = sourceName.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9_.-]'),
      '_',
    );
    final stagedKey =
        'pending://${DateTime.now().millisecondsSinceEpoch}_${_counter}_$sanitized';
    ListingLocalImageCache.put(stagedKey, bytes);
    return stagedKey;
  }
}
