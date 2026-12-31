# UniPass • Kịch bản demo Issue #2

## Demo cá nhân trên dự án chung

Migration #2 đã được áp dụng. Không chạy lại migration hay phép thử ghi khi demo. Dùng một thiết bị, đăng nhập lần lượt A rồi B. Kiểm tra ảnh, tên và trường riêng của từng tài khoản. A có ảnh giáo trình, B có ảnh logo. Dùng dữ liệu đã lưu, chỉ sửa khi được chủ tài khoản đồng ý.

## Chuẩn bị khi triển khai trên môi trường mới

Chạy supabase/checks/precheck_profile_edit.sql trước khi triển khai #2. Phải đối chiếu lại với nhóm nếu bucket đã tồn tại, có policy Storage mới, RLS tắt hoặc quyền UPDATE của anon hay authenticated thay đổi. Không tự xóa policy của người khác. Không chạy lại migration đã áp dụng.

- Nhánh #2 dựa trên #1 tại c1fb34f vì PR #10 chưa merge lúc tách nhánh. Chỉ nghiệm thu liên chức năng trên bản đã tích hợp của nhóm. Ghi SHA, thiết bị, ngày, người kiểm tra và kết quả từng bước.
- Dùng Supabase chung của Đức. Người phụ trách database kiểm tra migration nào đã áp dụng trước khi chạy. Không chạy lại #1. Sau khi được duyệt, áp dụng 20261223000100_profile_edit.sql một lần, rồi dùng verify_profile_edit.sql với hai UID thử nghiệm chỉ nhập trong SQL Editor. Mong đợi mỗi người thấy một dòng của mình, không thấy dòng khác, chỉ sửa được avatar_url, display_name, school, bucket riêng tư chỉ nhận JPEG/PNG tối đa 2 MiB.
- Chuẩn bị hai phiên sinh viên A, B trên hai thiết bị và một tài khoản Admin riêng do D cấp. Không dùng tài khoản thật của người khác, không đưa mật khẩu vào tài liệu. Ghi riêng giá trị hồ sơ và trạng thái tin trước khi demo. Dùng ảnh thử nghiệm có bản gốc để có thể chọn lại.
- Chạy từ thư mục dự án sau khi khởi động máy ảo. File cấu hình riêng ngoài Git chứa SUPABASE_URL và SUPABASE_PUBLISHABLE_KEY theo README.

```sh
flutter pub get
flutter devices
flutter run -d emulator-5554 --dart-define-from-file=../Local_An/unipass-shared.json --dart-define=EMAIL_CONFIRMATION_URL=https://unipass-confirm.pages.dev/
```

## Hồ sơ

Trước khi thử bỏ trống trường học, đối chiếu policy `profiles_edit_own_student` với migration bổ sung `20261231000100_optional_profile_school.sql`. Chỉ người được nhóm duyệt mới áp dụng migration nếu chưa triển khai. Khi policy đã cho phép `school IS NULL`, thử lưu tên mà không nhập trường. Hồ sơ phải hiện “Chưa cập nhật trường” kể cả sau khi mở lại.

1. A mở Hồ sơ, kiểm tra tên, trường và email. Thử để trống tên, nhập lại để lỗi tự tắt. Kiểm tra email chỉ đọc. Chọn ảnh, thử Back và mũi tên quay lại. Chọn “Tiếp tục chỉnh sửa” để giữ bản nháp, “Bỏ thay đổi” để thoát mà không lưu.
2. Chọn ảnh thử, nhập tên An Demo và trường HUTECH. Ngắt mạng lúc lưu, kiểm tra nội dung còn nguyên. Bật mạng, lưu lại. Khi thành công kiểm tra cả ba trường sau khi tắt mở ứng dụng và sau khi đăng xuất rồi đăng nhập lại.
3. Đăng nhập B và so sánh với hồ sơ B trước khi A sửa. Kiểm tra quyền trực tiếp trên PostgreSQL ngoài việc quan sát UI. Không cấp quyền Admin cho A hoặc B.

### Kiểm tra chống sửa chéo

Chỉ sau khi người phụ trách cho phép thử ghi trên A và B, mở supabase/checks/check_profile_writes.sql trên đúng dự án chung. Thay hai giá trị mẫu trong SQL Editor. Chạy toàn bộ trong một lần, bao gồm ROLLBACK. Không chạy từng phần. Khác với truy vấn chỉ đọc, bài này thực hiện UPDATE tạm trên hai hồ sơ, không thao tác tệp Storage. Chỉ chạy khi đã kiểm tra trigger không gây tác dụng phụ bên ngoài giao dịch.

Đối chiếu cả hai dòng A và B. Mỗi dòng phải có own_updates = 1, cross_updates = 0 và protected_columns_denied = true. Nếu có lỗi, dừng, hoàn tác giao dịch nếu còn mở và báo người phụ trách. Không sửa policy để ép bài kiểm thử đạt.

### Ảnh riêng tư

Sau khi A và B đã lưu hai ảnh thử nghiệm riêng, chạy toàn bộ supabase/checks/check_avatar_reads.sql với hai UID trong SQL Editor. Bài kiểm tra chỉ đọc metadata. A và B phải thấy đúng một tệp của chính mình trong cặp ảnh. Khách anon và phiên ẩn danh phải thấy 0. Nếu An đã duyệt một lượt khóa thử, chạy lại khi A bị khóa để xác nhận A thấy 0 và B vẫn thấy 1, sau đó khôi phục A. Không tự khóa tài khoản trên dự án chung.

Kiểm tra trực tiếp quyền ghi chéo, xóa chéo và truy cập ảnh khi bị khóa nằm ngoài buổi demo cá nhân. Kết quả SQL chỉ xác minh quyền đọc metadata của hai ảnh đã chọn.

## Dữ liệu và luồng tích hợp

| Tin | Dữ liệu nhập | Mục đích |
| --- | --- | --- |
| UP02 Giáo trình Cơ sở dữ liệu | Giáo trình (textbooks), 65000 đồng, đã dùng, còn đủ trang, bìa hơi sờn, hẹn tại thư viện, kèm ảnh sách | A đăng, B tìm, chat, A đánh dấu đã bán |
| UP02 Mẫu kiểm duyệt | Giáo trình, 45000 đồng, đã dùng, mô tả “Dữ liệu demo kiểm duyệt của nhóm”, ảnh sách mẫu | Tin riêng đang bán để D kiểm tra ẩn và hiện lại |

- B tìm “Cơ sở dữ liệu”, lọc Giáo trình, mở chi tiết, nhắn “Sách còn không?”. A trả lời “Còn, hẹn ở thư viện nhé”. Cả hai nhận ngay mà không tải lại.
- A đánh dấu Đã bán. B kiểm tra tin biến mất khỏi kết quả đang bán. Cả hai vẫn xem được lịch sử chat.
- Admin ẩn riêng UP02 Mẫu kiểm duyệt. B không còn thấy tin. Đối chiếu với D về kiểm thử B không sửa được tin A, tài khoản ngoài cuộc không đọc chat và sinh viên không thao tác Admin.
- **Chờ nghiệm thu sau merge** trên thiết bị thuyết trình với bản tích hợp đủ chức năng của nhóm. Ghi lại kết quả từng bước, đối chiếu báo cáo phân quyền của D và liệt kê lỗi còn tồn tại.

## Sau demo tích hợp nhóm

D bỏ ẩn tin kiểm duyệt. A trả trạng thái tin giáo trình về đang bán nếu cần chạy lại hoặc gỡ đúng hai tin demo qua chức năng của B. Không xóa dữ liệu chat chung. Dùng lại cuộc trò chuyện với tin nhắn đánh dấu lượt demo mới. Khôi phục tên, trường và ảnh gốc qua màn sửa. Nếu ban đầu trường trống, xóa nội dung ô Trường rồi lưu. Nếu ban đầu chưa có ảnh, nhờ người quản trị khôi phục đúng giá trị null trên tài khoản thử. Kiểm tra lại A, B và đăng xuất các thiết bị. Không reset database hoặc chạy lại migration.
