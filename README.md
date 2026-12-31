# UniPass

Ứng dụng Flutter giúp sinh viên đăng bán đồ cũ, tìm đồ và nhắn tin để hẹn xem hàng trực tiếp.

UniPass dùng Supabase Auth cho đăng ký và đăng nhập bằng email. Nếu dự án yêu cầu xác nhận email, mở liên kết trong thư rồi quay lại ứng dụng để đăng nhập. Sau khi kiểm tra hồ sơ, ứng dụng mở bốn tab sinh viên hoặc màn quản trị theo vai trò. Tài khoản bị khóa không vào được ứng dụng. Nhấn biểu tượng đăng xuất trên thanh tiêu đề để thoát trên thiết bị này.

Trong tab **Hồ sơ**, sinh viên có thể đổi tên hiển thị, trường, ảnh đại diện và đăng xuất. Xem [hướng dẫn chuẩn bị và nghiệm thu demo](docs/DEMO.md).

## Chạy lần đầu

Dự án được tạo bằng Flutter 3.50.1 stable và Dart 3.14.0. Cần Android SDK và máy ảo hoặc điện thoại Android. Để chạy iOS, dùng máy Mac có Xcode.

Mở terminal tại thư mục chứa `pubspec.yaml`, khởi động thiết bị rồi chạy

```sh
flutter doctor
flutter pub get
flutter devices
flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_REPLACE_ME
```

Thay hai giá trị mẫu bằng Project URL và publishable key của nhóm. Dùng cùng hai tham số khi chạy `flutter build apk`. Nếu có nhiều thiết bị, thêm `-d <device-id>` với mã lấy từ `flutter devices`. Ứng dụng chỉ dùng khóa công khai. Không truyền khóa quản trị hay mật khẩu cơ sở dữ liệu.

### Trang xác nhận email đăng ký

Trang của nhóm ở `https://unipass-confirm.pages.dev/`. Khi triển khai, sao chép `email-confirmation/` ra ngoài Git. Trong bản sao, thay `SUPABASE_PUBLISHABLE_KEY_AT_BUILD` ở `confirmation.js` bằng publishable key công khai của dự án UniPass. Chỉ tải bản sao này lên Cloudflare Pages. Không dùng khóa quản trị.

Sau khi sao lưu và được nhóm duyệt, đặt Site URL và bổ sung Redirect URL chính xác như trên trong Supabase Auth. Giữ các URL khác. Dùng mẫu `supabase/templates/confirm-signup.html` cho Confirm signup. Thêm `--dart-define=EMAIL_CONFIRMATION_URL=https://unipass-confirm.pages.dev/` khi chạy hoặc build Flutter.

Thư mới truyền `{{ .ConfirmationURL }}` sau dấu #. Trang xóa tham số khỏi thanh địa chỉ và gọi API verify của Supabase cho đăng ký. Chỉ hiện thành công khi API trả về người dùng có email đã xác nhận. Trang không lưu phiên. Thư cũ chỉ trả mã PKCE sẽ hiện hướng dẫn đăng nhập. Quyền trong ứng dụng vẫn do Auth và RLS kiểm soát.

**Kiểm tra sau khi triển khai**

1. Đặt tiêu đề Confirm signup là “Xác nhận đăng ký tài khoản UniPass.” và giữ nguyên biến trong mẫu. Kiểm tra Site URL và Redirect URLs riêng trên Dashboard vì ứng dụng có thể truyền địa chỉ đích khi đăng ký.
2. Mở trang trực tiếp và thử thêm `?code=demo`. Cả hai trường hợp đều không được báo thành công.
3. Đăng ký hai tài khoản thử riêng cho điện thoại và máy tính. Kiểm tra cả **Thư rác (Spam)**. Email mới và email trùng nhận cùng hướng dẫn để tránh tiết lộ tài khoản đã đăng ký.
4. Trước xác nhận, đăng nhập phải bị chặn. Mở liên kết mới nhất của từng tài khoản trên đúng thiết bị rồi đăng nhập lại trên ứng dụng. Không chia sẻ liên kết hoặc ghi mã xác nhận vào log. Liên kết đã dùng, hết hạn hoặc sai có thể cùng trả lỗi `otp_expired`.

## Phân chia mã nguồn

Các tab trong `StudentShell` lấy ID người dùng bằng `CurrentUser.idOf(context)` từ `lib/app/auth_gate.dart`. Kết quả là `null` ngoài cây widget đã đăng nhập. Khi mở trang bằng Navigator, truyền ID từ tab nếu cần. Không lưu ID cố định giữa các phiên. ID chỉ dùng để nhận diện người dùng, quyền truy cập dữ liệu vẫn do backend kiểm tra.

Trên Windows, dự án tạm tắt Kotlin incremental do lỗi đóng cache khi biên dịch plugin Android. Đây là workaround có thể làm chậm build. Kiểm tra lại sau khi cập nhật công cụ Android.

Xem [phạm vi, kế hoạch 8 issue và kịch bản demo](docs/PROJECT_NOTES.md). Các số dưới đây theo kế hoạch của nhóm.

| Thành viên | Công việc | Thư mục trong `lib/` |
| --- | --- | --- |
| A | 1–2 · Khởi động, điều hướng, xác thực, hồ sơ | `app/`, `features/auth/`, `features/profile/` |
| B | 3–4 · Dữ liệu bài đăng, đăng tin và Tin của tôi | `features/listings/` |
| C | 5–6 · Khám phá, chi tiết tin, trò chuyện | `features/explore/`, `features/chat/` |
| D | 7–8 · Danh mục và quản trị | `features/categories/`, `features/admin/` |

- `lib/main.dart` khởi động ứng dụng. `lib/app/student_shell.dart` quản lý các tab sinh viên.
- Màn hình tài khoản nằm trong `features/auth/`. Xem [hướng dẫn quản trị và kiểm thử quyền](docs/ADMIN.md) để cài SQL và chạy thử riêng bằng `flutter run -t tool/admin_demo.dart`.
- B và C dùng chung hàm đọc tin trong `listings/` và mã danh mục do D cung cấp. Các widget dùng chung nằm trong `shared/widgets/`.
- Mã ứng dụng Android và iOS ban đầu là `vn.teamunipass.unipass`.

## Gửi ảnh trong trò chuyện

Sau hai migration chat realtime và badge chưa đọc, áp dụng [migration ảnh chat](supabase/migrations/20261230000100_chat_images.sql) một lần cho mỗi dự án Supabase. Migration tạo bucket riêng tư `unipass-chat-images` và cột `messages.image_path`. Ảnh nằm trong thư mục theo ID hội thoại và ID người gửi. Hộp thư dùng nội dung xem trước `[Hình ảnh]` kèm chú thích nếu có.

Mở hội thoại, chọn biểu tượng ảnh cạnh ô nhập, kiểm tra ảnh trước khi gửi. Mỗi tin hỗ trợ một ảnh JPG, PNG hoặc WebP tối đa 5 MB sau khi xử lý. Chạm vào ảnh đã gửi để xem và phóng to.

Chạy `flutter test test/chat` để kiểm thử cục bộ. Khi kiểm tra trên Supabase, dùng hai tài khoản trong cùng hội thoại để xác nhận ảnh hiện ngay, mở lại được sau khi thoát và có badge chưa đọc. Kiểm tra thêm tài khoản thứ ba không tải được ảnh bằng cùng đường dẫn.

## Kiểm tra trước khi gửi PR

```sh
dart format lib test
flutter analyze
flutter test
```

Mỗi issue dùng một nhánh và một PR. Ghi cách kiểm tra trong PR và nhờ một thành viên khác review.

