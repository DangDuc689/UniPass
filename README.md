# UniPass

Ứng dụng Flutter giúp sinh viên đăng bán đồ cũ, tìm đồ và nhắn tin để hẹn xem hàng trực tiếp.

Bản khởi tạo mở thẳng vào giao diện sinh viên. Có thể chuyển qua bốn tab **Khám phá**, **Tin của tôi**, **Tin nhắn** và **Hồ sơ**. Các màn đang hiển thị trạng thái trống. Chưa cần tài khoản hay cấu hình backend để chạy.

## Chạy lần đầu

Dự án được tạo bằng Flutter 3.50.1 stable và Dart 3.14.0. Cần Android SDK và máy ảo hoặc điện thoại Android. Để chạy iOS, dùng máy Mac có Xcode.

Mở terminal tại thư mục chứa `pubspec.yaml`, khởi động thiết bị rồi chạy

```sh
flutter doctor
flutter pub get
flutter devices
flutter run
```

Nếu có nhiều thiết bị, dùng `flutter run -d <device-id>` với mã lấy từ `flutter devices`.

## Phân chia mã nguồn

Xem [phạm vi, kế hoạch 8 issue và kịch bản demo](docs/PROJECT_NOTES.md). Các số dưới đây theo kế hoạch của nhóm.

| Thành viên | Công việc | Thư mục trong `lib/` |
| --- | --- | --- |
| A | 1–2 · Khởi động, điều hướng, xác thực, hồ sơ | `app/`, `features/auth/`, `features/profile/` |
| B | 3–4 · Dữ liệu bài đăng, đăng tin và Tin của tôi | `features/listings/` |
| C | 5–6 · Khám phá, chi tiết tin, trò chuyện | `features/explore/`, `features/chat/` |
| D | 7–8 · Danh mục và quản trị | `features/categories/`, `features/admin/` |

- `lib/main.dart` khởi động ứng dụng. `lib/app/student_shell.dart` quản lý các tab sinh viên.
- Thay nội dung từng màn trong `features/`. Tạo `auth/`, `categories/` và `admin/` khi bắt đầu phần tương ứng.
- B và C dùng chung hàm đọc tin trong `listings/` và mã danh mục do D cung cấp. Các widget dùng chung nằm trong `shared/widgets/`.
- Nhóm chưa chốt backend. Mã ứng dụng Android và iOS ban đầu là `vn.teamunipass.unipass`.

## Kiểm tra trước khi gửi PR

```sh
dart format lib test
flutter analyze
flutter test
```

Mỗi issue dùng một nhánh và một PR. Ghi cách kiểm tra trong PR và nhờ một thành viên khác review.

