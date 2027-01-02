# Quản trị và phân quyền · #8, #22, #25

## Chạy thử giao diện

Mở thiết bị Android rồi chạy từ thư mục chứa `pubspec.yaml`.

```sh
flutter pub get
flutter run -t tool/admin_demo.dart
```

Demo có 5 tin, 5 sinh viên và [7 danh mục](CATEGORIES.md) trong bộ nhớ. Khởi động lại để đặt lại dữ liệu. Nút thoát đóng demo. Trong app chính, nút này đăng xuất khỏi phiên Supabase.

Giao diện dựa trên màn 19, 20, 23 và tab danh mục 21, 22, 27 của [UniPass trên Stitch](https://stitch.google.com/projects/9415431057458934983). Bản demo dùng lại 4 ảnh sản phẩm của #5. Khi thiếu ảnh, app hiện biểu tượng hoặc chữ cái đầu của tên. Kéo danh sách xuống để cập nhật.

## Tổng quan · #25

Sau migration #22, chạy [migration tổng quan](../supabase/migrations/20270101000200_admin_overview.sql) và [kiểm tra SQL](../supabase/checks/check_admin_overview.sql) trên database thử. Bài kiểm tra cần một Admin và hai sinh viên đang hoạt động, tự hoàn tác khi xong.

Admin vào **Tổng quan** đầu tiên. Kéo xuống để tải lại. Chạm từng ô để lọc, chạm một dòng để mở đúng tin hoặc nhóm báo cáo theo mã tin. Có thể bỏ bộ lọc bằng dấu × hoặc chọn bộ lọc khác. Trên màn hình hẹp, vuốt ngang để xem các tab và bộ lọc còn lại.

| Nhóm | Cách đếm |
| --- | --- |
| Bài đăng | Như tab Tin đăng của #8, bỏ tin đã gỡ. Đang hiện và đã ẩn dựa trên cờ kiểm duyệt, độc lập với trạng thái bán. Cho tặng là tin bán có giá 0 theo #20. |
| Báo cáo | Đếm từng lượt gửi. Đã xử lý trong 7 ngày dựa trên `processed_at` với trạng thái `resolved`, loại trừ lượt bỏ qua. Năm lượt chờ mới nhất có thể cùng thuộc một tin. |
| Người dùng | Chỉ tính hồ sơ sinh viên. Tổng số gồm cả tài khoản bị khóa. |

Hàm `admin_overview` trả 10 số liệu và hai danh sách mới nhất trong một lần gọi. Mốc 7 ngày tính lùi 168 giờ theo máy chủ. Các tab chi tiết dùng `admin_listing_rows` và `admin_student_rows` để nhận thêm cờ mới và cho tặng. Các hàm cũ của #8 vẫn dùng được.

Trong demo, thử chạm **Chờ xử lý**, ẩn **Vé sự kiện**, rồi khóa **Minh Anh** tại tab Tài khoản. Quay về Tổng quan và kéo xuống. Số tin đã ẩn tăng từ 1 lên 2, số báo cáo chờ giảm từ 3 xuống 1 và số tài khoản bị khóa tăng từ 1 lên 2. Để thử gửi báo cáo mới trên ứng dụng chính, dùng tài khoản sinh viên khác chủ tin như hướng dẫn dưới đây.

## Báo cáo tin vi phạm · #22

Trong demo, mở **Báo cáo**. Tin **Vé sự kiện** có hai lượt, gồm Lừa đảo và Spam. Chọn **Ẩn tin** rồi kiểm tra **Đã xử lý** và tab **Tin đăng**. Với **Tai nghe Sony**, chọn **Bỏ qua** và kiểm tra tin vẫn hiển thị.

Trên database thử đã có #8, chạy [migration báo cáo](../supabase/migrations/20270101000100_listing_reports.sql) rồi [kiểm tra phân quyền](../supabase/checks/check_listing_reports.sql) với ba sinh viên và một Admin chưa khóa. Bài kiểm tra tự hoàn tác. Trong app chính, đăng nhập hai sinh viên khác chủ tin, mở cùng tin ở Khám phá và chạm biểu tượng cờ ở góc phải phía trên ảnh. Gửi hai lý do khác nhau rồi kiểm tra nhóm báo cáo bằng tài khoản Admin.

- **#19** dùng `ReportButton` trong hàng thao tác trên ảnh của màn Stitch 04. Chỉ hiện cho người đăng nhập khác chủ tin. Tab và hộp thoại quản trị dùng lại bố cục các màn 19, 20, 23.
- **#26** có thể gắn trigger sau khi `public.listing_reports.status` chuyển từ `pending` sang `resolved` hoặc `dismissed`. Dùng `reporter_id`, `listing_id`, `processed_at` để gửi đúng người. Mỗi lượt báo cáo có một dòng riêng.
- `submit_listing_report` nhận mã tin, lý do và ghi chú tối đa 500 ký tự. RPC lấy người gửi từ phiên. `admin_report_groups` gom báo cáo theo tin và trạng thái. `admin_process_reports` đóng mọi lượt chờ của tin trong cùng giao dịch với `admin_set_hidden` khi chọn ẩn. Nếu chủ tin đã gỡ, Admin vẫn có thể bỏ qua nhóm báo cáo.

## Chạy với Supabase

1. Đối chiếu bảng, bucket và policy trên dự án thử. Nếu đã có bảng cùng tên, cần đối chiếu cấu trúc với B/C trước khi áp dụng. Giữ nguyên dữ liệu hiện có.
2. Chạy các migration còn thiếu theo thứ tự dưới đây. Mỗi file tự mở và kết thúc giao dịch.
3. Dùng một tài khoản thử đã được người quản lý dự án gán `profiles.role = 'admin'` và ba tài khoản sinh viên đang hoạt động. Ứng dụng không có chức năng tự đổi vai trò.
4. Chạy Flutter với `SUPABASE_URL` và `SUPABASE_PUBLISHABLE_KEY` theo [README](../README.md). Giữ khóa quản trị bên ngoài app và Git.
5. Đăng nhập Admin, thử ẩn và hiện lại tin, khóa và mở khóa tài khoản, thêm và sửa danh mục. Dùng thêm sinh viên ngoài hội thoại để kiểm tra quyền riêng tư.

| Thứ tự | File | Phạm vi |
| --- | --- | --- |
| 1 | [20261222000100_create_profiles.sql](../supabase/migrations/20261222000100_create_profiles.sql) | Hồ sơ và vai trò của #1 |
| 2 | `20261223000100_profile_edit.sql` trên nhánh #2 của A | Nếu dùng #2, cần chạy trước phần Storage của #8 vì #2 kiểm tra rằng chưa có policy Storage |
| 3 | [20261224000100_marketplace_access.sql](../supabase/migrations/20261224000100_marketplace_access.sql) | Danh mục, tin, chat, quyền theo dòng và cột, RPC quản trị |
| 4 | [20261224000200_marketplace_storage.sql](../supabase/migrations/20261224000200_marketplace_storage.sql) | Bucket riêng cho ảnh tin và quyền đọc ảnh đại diện hiện tại của sinh viên cho Admin |

Khi mới có #1, có thể chạy SQL phần dữ liệu của #8. Nếu định dùng #2, hãy chờ migration của A trước khi chạy file Storage. File Storage dừng nếu phát hiện chính sách ngoài cấu hình đã kiểm tra với A.

## Bàn giao cho nhóm

- **A** · `AuthGate` truyền hàm mở `AdminScreen` cho `ProfileGate`. Chỉ tạo màn này sau khi kiểm tra vai trò và trạng thái khóa. Khi mất quyền, app đóng cả hộp thoại quản trị. Người bị khóa vẫn đọc được trạng thái hồ sơ của mình để app giải thích lý do.
- **B** · Lấy danh mục bằng `SupabaseCategoryRepository(client).getActiveCategories()`. Bảng `listings` có `owner_id` mặc định lấy từ phiên, `category_id` theo #7, `post_type` là sell/buy. Chủ tin cập nhật `sale_status` bằng active, reserved, sold hoặc removed. Dùng removed khi gỡ để giữ lịch sử chat. Chỉ Admin đổi `is_hidden_by_admin` qua RPC. Cần ánh xạ tên cột SQL sang kiểu dữ liệu Dart của #3.
- **Ảnh tin** · Tạo UUID cho tin, ghi mảng `image_paths` với đường dẫn dự kiến rồi tải ảnh vào bucket riêng `unipass-listings` theo mẫu `<owner_id>/<listing_id>/<filename>.jpg`. Tên tệp dùng chữ Latin không dấu, số, dấu gạch ngang hoặc gạch dưới. Hỗ trợ jpg, jpeg, png, webp tối đa 5 MiB. Chỉ chủ tin được ghi vào thư mục của mình sau khi tạo tin. Trong thời gian tải lên, tin có thể chưa có ảnh. Khi tải thất bại cần cho thử lại hoặc gỡ tin.
- **C** · Danh sách và chi tiết công khai lọc `sale_status = active` và `is_hidden_by_admin = false` kể cả khi người xem là chủ tin. Chủ tin vẫn được xem tin bị ẩn tại phần quản lý tin cá nhân. Người khác không thể đọc trực tiếp tin bị ẩn. Dùng cùng nguồn danh mục với B.
- **Chat** · `conversations` gắn với `listing_id`, `buyer_id` và `seller_id`. Người hỏi tạo hội thoại với đúng chủ tin. Lưu tin nhắn vào `messages.body` kèm `conversation_id`. Người gửi mặc định theo phiên. Chỉ hai thành viên đang hoạt động được đọc và gửi. Việc đăng ký nhận tin thời gian thực thuộc #6.
- **D** · `admin_students` và `admin_listings` chỉ trả về các trường dùng trong quản trị. Hai RPC `admin_set_locked` và `admin_set_hidden` nhận mã bản ghi cùng giá trị mới. Quyền được kiểm tra ở mỗi thao tác, kể cả khi phiên Auth vẫn còn hiệu lực.

## Kiểm thử

```sh
flutter analyze
flutter test
```

Chạy [check_marketplace_access.sql](../supabase/checks/check_marketplace_access.sql) bằng SQL Editor trên database **thử nghiệm**. File chọn ba sinh viên và một Admin đang hoạt động, mô phỏng phiên Data API rồi hoàn tác giao dịch. Nếu gặp lỗi, dừng và hoàn tác giao dịch trước khi thử lại.

Ngày 24/12/2026, các kiểm tra sau đã đạt trên PostgreSQL 17.12 cục bộ với vai trò API, hàm Auth và bảng Storage mô phỏng. Đã áp dụng SQL hồ sơ #1 và #2 của A trước hai file #8.

| Tình huống | Kết quả |
| --- | --- |
| Sửa giá, gỡ tin và đổi trạng thái | Chỉ chủ tin sửa được |
| Sinh viên đổi vai trò, chủ tin, cờ ẩn hoặc quản lý danh mục | Bị từ chối hoặc không có dòng nào được ghi |
| Hai người chat, người ngoài có mã, Admin thử đọc | Chỉ hai bên đọc và gửi được. Lịch sử còn sau khi bán |
| Admin ẩn tin | Người mua không đọc được qua danh sách hay mã tin. Trạng thái bán giữ nguyên |
| Khóa và mở khóa | Chặn đăng tin, gửi tin nhắn khi đang khóa. Sau mở khóa cả hai thao tác thành công |
| Thử bổ sung trên bảng Storage mô phỏng | Người khác không xóa được ảnh, không xem được ảnh của tin ẩn. Admin đọc được ảnh để kiểm duyệt |

Kiểm thử Flutter bao phủ điều hướng, bộ lọc, hộp thoại, xử lý lỗi, danh mục và yêu cầu của SDK với máy chủ HTTP mô phỏng. Cần chạy lại trên Supabase thử nghiệm của nhóm để xác nhận Auth, Data API và Storage thực tế. Các màn sinh viên đang dùng dữ liệu mẫu chỉ phản ánh thay đổi ở Supabase sau khi được nối cùng database.
