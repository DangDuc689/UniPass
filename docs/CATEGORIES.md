# Danh mục sản phẩm · Issue #7

## Chạy riêng trên Android

Mở thiết bị ảo trong Android Studio rồi chạy ở thư mục chứa `pubspec.yaml`.

```sh
flutter pub get
flutter run -t tool/category_demo.dart
```

Bản demo mở thẳng tab Danh mục. Khung có hai tab Tin đăng, Tài khoản và biểu tượng thoát để xem bố cục của màn 21. Các thao tác này thuộc #8 nên chưa hoạt động trong bản demo. Điểm vào mặc định `lib/main.dart` của nhóm vẫn mở giao diện sinh viên.

Trong [thiết kế Stitch của UniPass](https://stitch.google.com/projects/9415431057458934983), màn 21 là danh sách, màn 22 là biểu mẫu sửa và màn 27 là biểu mẫu thêm. Bản demo dùng mã của #3 thay cho mã minh họa trong thiết kế.

## Nạp dữ liệu và bàn giao cho B, C

`InMemoryCategoryRepository()` tự nạp dữ liệu từ `lib/features/categories/data/sample_categories.dart`. Gọi lại `repo.seed()` chỉ bổ sung mã còn thiếu. Các chỉnh sửa được giữ trong bộ nhớ của phiên hiện tại. Khởi động lại ứng dụng hoặc tạo kho mới để trở về bộ mẫu.

| Mã lưu trong categoryId | Tên hiển thị | Trạng thái ban đầu |
| --- | --- | --- |
| textbooks | Giáo trình | Đang hiện |
| electronics | Đồ điện tử | Đang hiện |
| household | Đồ gia dụng | Đang hiện |
| study_supplies | Dụng cụ học tập | Đang hiện |
| fashion | Thời trang | Đã ẩn |
| vehicles | Xe cộ | Đang hiện |
| other | Khác | Đang hiện |

Tạo một kho dùng chung cho các màn trong cùng phiên. B và C gọi lại `getActiveCategories()` khi mở biểu mẫu hoặc bộ lọc và sau khi danh mục thay đổi. Với kiểu dữ liệu từ nhánh #3, chuyển đổi như sau.

```dart
Future<List<ListingCategoryOption>> loadOptions(CategoryRepository repo) async {
  final items = await repo.getActiveCategories();
  return [
    for (final item in items)
      ListingCategoryOption(id: item.id, label: item.label),
  ];
}
```

B lưu `option.id` vào `CreateListingInput.categoryId`. C dùng cùng mã trong `ListingListQuery(categoryId: option.id)`. Dùng `label` để hiển thị và giữ `categoryId` trên tin cũ nếu danh mục bị ẩn. Nếu mã đang lọc bị ẩn, bỏ lựa chọn đó khi làm mới danh sách. Đổi tên và ẩn danh mục không thay đổi trạng thái bán hay kiểm duyệt của tin.

Dùng `CategoryAdminTab(repository: repo)` làm nội dung tab Danh mục của #8, bên trong màn quản trị đã kiểm tra vai trò.

## Kiểm thử quyền trên máy chủ cục bộ

```sh
flutter analyze
flutter test
```

Các bài kiểm thử trong `test/categories/` tự mở máy chủ HTTP trên cổng trống của máy, thử với Admin, sinh viên và khách, sau đó đóng máy chủ. Không cần cấu hình tài khoản thật. Muốn thử thủ công, mở PowerShell ở gốc dự án.

```powershell
$env:UNIPASS_DEMO_ADMIN_TOKEN = [guid]::NewGuid().ToString('N')
dart run tool/category_server.dart
```

Máy chủ chỉ nghe ở `http://127.0.0.1:8077` và có bộ dữ liệu mẫu riêng. Có thể dùng `HttpCategoryRepository` với địa chỉ đầy đủ tới `/categories`. Bản demo giao diện mặc định chạy độc lập trong bộ nhớ.

| Yêu cầu | Quyền | Nội dung |
| --- | --- | --- |
| GET /categories | Mọi người | Danh mục đang hiện |
| GET /categories?all=true | Admin | Toàn bộ danh mục |
| POST /categories | Admin | JSON gồm id, label, isHidden |
| PUT /categories/{id} | Admin | JSON chỉ cần label, isHidden. Gửi id trong thân sẽ bị từ chối |

Máy chủ kiểm tra `Authorization: Bearer <token>` với token cục bộ của Admin. Sinh viên hoặc khách gửi lệnh ghi nhận HTTP 403 kể cả khi gửi thêm trường role. Chỉ dùng token thử nghiệm trên máy của người phát triển. Khi nhóm chốt backend, nối kho dữ liệu với phiên đăng nhập của #1 và áp dụng kiểm tra quyền ở backend thực tế trong #8.

## Kiểm tra thủ công

1. Thêm Thể thao với mã `thethao`. Thử thêm lại cùng mã và kiểm tra thông báo trùng.
2. Sửa tên thành Thể dục. Mã phải bị khóa và vẫn là `thethao`.
3. Bấm biểu tượng mắt để ẩn rồi hiện lại. Kiểm tra trạng thái Đã ẩn và Đang hiện.
4. Hủy khi đang sửa và kiểm tra dữ liệu không thay đổi.
5. Dùng kết quả của `getActiveCategories()` khi kiểm tra đăng tin và lọc cùng B/C.
