/// Tên miền trang chia sẻ trên Cloudflare Pages.
///
/// Khi đổi tên miền, sửa hằng này và `android:host` trong `AndroidManifest.xml`.
/// Test `listing_link_test.dart` báo lỗi nếu hai nơi lệch nhau.
const kListingShareHost = 'unipass-share.pages.dev';

// Mã bài đăng trên Supabase là UUID.
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// Tạo đường dẫn công khai, ví dụ `https://unipass-share.pages.dev/listing/<id>`.
Uri buildListingLink(String listingId) =>
    Uri.https(kListingShareHost, '/listing/$listingId');

/// Lấy mã bài đăng từ [link], hoặc `null` nếu đường dẫn không hợp lệ.
///
/// Bỏ qua phần sau dấu `?` vì ứng dụng nhắn tin hay gắn thêm mã theo dõi.
String? parseListingLink(Uri link) {
  if (link.scheme != 'https' || link.host != kListingShareHost) return null;
  final segments = [
    for (final segment in link.pathSegments)
      if (segment.isNotEmpty) segment,
  ];
  if (segments.length != 2 || segments.first != 'listing') return null;
  final id = segments.last.toLowerCase();
  return _uuid.hasMatch(id) ? id : null;
}
