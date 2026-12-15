# Đồ án cuối kỳ: Ứng dụng mua bán đồ cũ cho sinh viên

## 1. Mục tiêu và giới hạn

Sinh viên có thể đăng đồ cũ, tìm món cần mua và nhắn tin để hẹn gặp. Hai bên **xem hàng và giao dịch trực tiếp**. Ứng dụng không xử lý thanh toán, giỏ hàng, đơn hàng hay giao vận. Hẹn gặp qua chat là đủ cho bản đầu;  tính năng điểm nhấn.

## 2. Vai trò

- **User (Sinh viên):** Dùng cùng một tài khoản để mua và bán; quản lý hồ sơ, tin của mình và các cuộc trò chuyện mình tham gia.
- **Admin (Quản trị viên):** Quản lý người dùng, bài đăng, danh mục và xử lý vi phạm. Bản đầu có thể ẩn tin hoặc khóa tài khoản trực tiếp từ màn quản trị; hàng đợi báo cáo làm sau.

## 3. Phạm vi đã chốt

| #  | Nhóm chức năng                       | Ưu tiên    | Phạm vi triển khai đề xuất                                                                                                       |
| -- | --------------------------------------- | ------------ | ------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Đăng ký, đăng nhập và xác thực | Bắt buộc   | Đăng ký/đăng nhập bằng email và mật khẩu, đăng xuất. Không mặc định yêu cầu email trường.                        |
| 2  | Quản lý hồ sơ cá nhân             | Bắt buộc   | Xem và sửa tên hiển thị, ảnh đại diện và thông tin trường.                                                               |
| 3  | Quản lý danh mục sản phẩm          | Bắt buộc   | Sinh viên chọn/lọc theo danh mục; Admin thêm, sửa và ẩn danh mục.                                                            |
| 4  | Đăng tin và quản lý bài đăng    | Bắt buộc   | Tạo, sửa và gỡ tin của mình. Tin có tiêu đề, danh mục, giá, tình trạng, mô tả và ít nhất một ảnh.                |
| 5  | Tìm kiếm, lọc và sắp xếp          | Bắt buộc   | Tìm theo tiêu đề; lọc theo danh mục và giá; sắp xếp theo mới nhất hoặc giá.                                             |
| 6  | Xem chi tiết sản phẩm                | Bắt buộc   | Xem ảnh, giá, tình trạng, mô tả, thông tin người bán và nút nhắn tin.                                                    |
| 7  | Nhắn tin thời gian thực              | Bắt buộc   | Chat văn bản 1–1 từ trang chi tiết tin để hỏi hàng và hẹn gặp; xem lại lịch sử chat.                                   |
| 8  | Quản lý trạng thái sản phẩm       | Bắt buộc   | Người bán chuyển tin giữa Đang bán, Đã giữ chỗ và Đã bán. Tin đã bán không xuất hiện trong kết quả đang bán. |
| 9  | Quản trị hệ thống                   | Bắt buộc   | Admin xem danh sách tài khoản và tin, ẩn tin vi phạm, khóa tài khoản và quản lý danh mục.                                |
| 10 | Yêu thích và lịch sử xem           | Nên có     | Lưu tin để xem lại và hiển thị các tin đã xem gần đây.                                                                   |
| 11 | Thông báo                             | Nên có     | Ưu tiên báo tin nhắn mới trong app; chưa cần thông báo đẩy ở bản đầu.                                                  |
| 12 | Báo cáo và chặn người dùng       | Nên có     | Gửi báo cáo tin/tài khoản cho Admin; chặn tin nhắn mới từ tài khoản đã chặn.                                            |
| 13 | Đánh giá và uy tín người bán    | Nên có     | Đánh giá sao và nhận xét. Cần chốt cách xác nhận người mua vì giao dịch diễn ra ngoài app.                           |
| 14 | Đăng tin tìm mua                     | Điểm nhấn | Thêm hai loại tin, dùng lại màn đăng tin và danh sách hiện có.                                                             |
|    |                                         |              |                                                                                                                                       |

## 4. Công nghệ

- **Flutter + Dart** cho ứng dụng di động.
- **Đề xuất nếu giảng viên cho phép:** Firebase Authentication cho tài khoản, Cloud Firestore cho dữ liệu và chat thời gian thực, Cloud Storage cho ảnh. Chưa xem Firebase hay thông báo đẩy là yêu cầu bắt buộc.
- **Dữ liệu tối thiểu:** Người dùng, danh mục, bài đăng, cuộc trò chuyện và tin nhắn. Bài đăng gắn với người đăng và danh mục; cuộc trò chuyện gắn với bài đăng và hai người tham gia.
- **Quyền truy cập:** Kiểm tra quyền ở phía backend, không chỉ ẩn nút trên giao diện. Chỉ chủ tin được sửa tin hoặc đổi trạng thái bán; chỉ hai bên được đọc và gửi tin nhắn trong cuộc trò chuyện; chỉ Admin được thực hiện thao tác quản trị.

## 5. Kế hoạch triển khai: 2 tuần, 4 người, 8 issue

Bản nộp ưu tiên 9 nhóm bắt buộc ở mục 3. Các nhóm “Nên có” và “Điểm nhấn”, chỉ làm sau khi bản bắt buộc chạy ổn. Hẹn gặp qua chat là đủ cho bản nộp.

| Issue | Phụ trách | Công việc và tiêu chí xong                                                                                                                                                                                                                                                                                                       |
| ----- | ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| #1    | A           | Khởi tạo app, đăng ký/đăng nhập và điều hướng theo vai trò. App chạy được và đưa Sinh viên/Admin vào đúng màn hình.                                                                                                                                                                                        |
| #2    | A           | Hồ sơ cá nhân, kiểm thử toàn luồng và chuẩn bị bản demo. Sinh viên sửa được hồ sơ của mình. Chạy thử code đã merge trên thiết bị thuyết trình, dùng hai tài khoản sinh viên và một tài khoản Admin; ghi cách chạy lại. Chỉ xuất APK nếu cần cài trực tiếp lên điện thoại Android. |
| #3    | B           | Đăng/sửa/gỡ tin, ảnh và giá. B viết hàm lấy danh sách và chi tiết tin, cung cấp dữ liệu mẫu để C làm giao diện mà không chờ backend.                                                                                                                                                                          |
| #4    | B           | Màn “Tin của tôi” và trạng thái bán. Từ màn này, người bán dùng lại phần sửa/gỡ của #3 và đổi trạng thái Đang bán / Đã giữ chỗ / Đã bán. Tin đã bán không còn trong danh sách đang bán.                                                                                                    |
| #5    | C           | Danh sách, tìm kiếm, lọc, sắp xếp và chi tiết tin. Dùng hàm đọc tin của B và mã danh mục của D; không viết lại phần đọc dữ liệu tin.                                                                                                                                                                         |
| #6    | C           | Hội thoại và chat thời gian thực. Từ chi tiết tin, người mua mở chat với người bán. Hai tài khoản nhận được tin nhắn mới không cần tải lại; vẫn xem được lịch sử sau khi tin đã bán.                                                                                                               |
| #7    | D           | Danh mục và dữ liệu mẫu. Chốt mã danh mục sớm để B/C dùng chung; Admin có thể thêm, sửa và ẩn danh mục.                                                                                                                                                                                                            |
| #8    | D           | Quản trị tin/tài khoản và quyền backend. Admin có thể ẩn tin, khóa/mở khóa tài khoản. Kiểm thử rằng sinh viên không sửa được tin người khác, không đọc được chat mình không tham gia và không thực hiện được thao tác Admin.                                                                |

### Hai mốc tiến độ

- [ ] **Tuần 1 (ngày 1–7):** Ngày 1 thống nhất dữ liệu và cách các phần gọi nhau; A merge khung app sớm trong #1. B bàn giao cấu trúc tin và dữ liệu mẫu trong #3; D đưa mã danh mục và quyền backend tối thiểu cho luồng chính vào tuần đầu trong #7–8. Cuối ngày 7: đăng được một tin có ảnh, tài khoản khác tìm thấy tin và hai bên nhắn qua lại.
- [ ] **Tuần 2 (ngày 8–14):** Hoàn tất hồ sơ, trạng thái bán, quản trị và kiểm thử quyền. Cuối ngày 12 khóa tính năng; ngày 13–14 chỉ sửa lỗi, chạy lại demo và chuẩn bị nộp.

### Quy tắc để không đè code

- **Một chủ cho mỗi phần:** A giữ cấu hình/điều hướng và tài khoản; B giữ dữ liệu và thao tác tin; C giữ màn tìm hàng và chat; D giữ danh mục, màn quản trị và quyền backend. Nếu phải đổi phần dùng chung, để người phụ trách phần đó sửa.
- **Tách hai loại trạng thái:** B đổi trạng thái bán; D đổi trạng thái ẩn do kiểm duyệt. Hai thao tác không ghi đè lên cùng một trạng thái.
- **1 issue = 1 người phụ trách = 1 nhánh = 1 PR.** Việc nhỏ ghi vào checklist của issue. Mỗi PR ghi cách kiểm tra và có một thành viên khác review. Các số #1–#8 ở đây là số thứ tự trong plan; khi tạo issue, PR dùng số thật trên công cụ quản lý của nhóm.

## 6. Kịch bản demo và tiêu chí đạt

1. Sinh viên A đăng bán một cuốn giáo trình có ảnh, giá và mô tả.
2. Sinh viên B tìm theo từ khóa, lọc theo danh mục, mở chi tiết và nhắn A để hẹn xem sách.
3. A và B thấy tin nhắn mới mà không phải tải lại màn hình. Hai bên tự hẹn gặp và giao dịch ngoài app.
4. A đánh dấu **Đã bán**. Sau khi cập nhật, tin không còn trong danh sách đang bán của B, nhưng hai bên vẫn xem được lịch sử chat.
5. Admin ẩn một tin mẫu vi phạm. Tin không còn hiển thị công khai. Kiểm tra thêm rằng B không thể sửa tin của A hoặc đọc cuộc trò chuyện mình không tham gia.
