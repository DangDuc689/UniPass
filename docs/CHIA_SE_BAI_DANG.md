# Tin tương tự và chia sẻ bài đăng bằng đường dẫn (Issue #19)

Tài liệu giải thích cách hai tính năng hoạt động, cách triển khai trang chia sẻ và cách kiểm tra trên máy của từng thành viên.

## 1. Skeleton Loading

**Skeleton** là các khối màu có hình dáng giống nội dung sắp hiện. Người dùng thấy skeleton thì biết mục Tin tương tự còn đang tải, không nghĩ là đã xem hết trang.

**Shimmer** là dải sáng chạy ngang qua các khối. Trong code, `AnimationController` chạy lặp 1,4 giây một vòng và `ShaderMask` vẽ dải màu đè lên các khối. Không cần thêm thư viện. Nếu người dùng tắt hiệu ứng động trong cài đặt Android, dải sáng đứng yên.

Mục Tin tương tự có bốn trạng thái.

| Trạng thái | Giao diện |
| --- | --- |
| Đang tải | Tiêu đề và ba thẻ skeleton |
| Có kết quả | Tiêu đề và tối đa 10 thẻ tin |
| Không có kết quả | Ẩn cả mục |
| Lỗi | "Không thể tải tin tương tự" và nút **Thử lại**, chỉ tải lại mục này |

Skeleton dùng cùng khoảng cách và kiểu chữ với `ListingCard` nên trang ít bị nhảy khi dữ liệu về.

File liên quan: `similar_listings_skeleton.dart`, `similar_listings_section.dart` trong `lib/features/explore/widgets/`.

## 2. Vì sao Tin tương tự tải chậm

Trước đây bốn lệnh gọi Supabase chạy nối tiếp, lệnh sau chờ lệnh trước xong.

```mermaid
flowchart LR
  A[Đọc tin] --> B[Đọc người đăng] --> C[Đọc tin cùng danh mục] --> D[Đọc người đăng của các tin]
```

Dữ liệu rất nhẹ, mỗi lần chưa tới 10 KB. Thời gian chủ yếu là chờ mạng đi và về, khoảng 0,3 đến 1 giây mỗi lệnh.

Khi chạm vào một thẻ, ứng dụng đã biết danh mục và loại tin, nên hai nhóm lệnh có thể chạy cùng lúc.

```mermaid
flowchart LR
  C[Đọc tin cùng danh mục] --> D[Đọc người đăng của các tin]
  A[Đọc tin] --> B[Đọc người đăng]
```

Nếu mở từ đường dẫn thì ứng dụng chưa biết danh mục, nên phải đọc tin trước rồi mới tìm gợi ý.

**Thứ tự gửi cũng quan trọng.** Lần sửa đầu chỉ chạy song song và gần như không nhanh hơn. Lý do là ứng dụng thường chỉ có sẵn một kết nối đang mở. Lệnh gửi trước dùng kết nối đó, lệnh gửi sau phải mở kết nối HTTPS mới và tốn thêm khoảng 0,5 giây. Phần chi tiết đã có dữ liệu để hiện, nên ứng dụng gửi lệnh tìm gợi ý trước.

Kết quả đo ngày 01/01/2027 trên máy ảo Android 17, bản debug, Supabase của nhóm (19 tin), mở cùng một tin nhiều lần. Thời gian tính từ lệnh gọi đầu tiên đến khi có đủ dữ liệu gợi ý, chưa tính thời gian tải ảnh.

| | Số lần đo | Trung vị | Chậm nhất |
| --- | --- | --- | --- |
| Trước | 18 | 1.208 ms | 2.920 ms |
| Chỉ chạy song song | 12 | 1.088 ms | 1.498 ms |
| Song song và gửi gợi ý trước | 12 | 520 ms | 647 ms |

Số liệu phụ thuộc mạng, nên đo lại trên máy khác sẽ ra con số khác.

Danh mục và loại tin được lọc ngay trên Supabase. Việc so từ trong tiêu đề làm trên điện thoại, vì cần bỏ dấu tiếng Việt và số tin mỗi danh mục còn ít. Khi một danh mục có hàng nghìn tin, nên chuyển phần xếp hạng vào một hàm trên cơ sở dữ liệu.

## 3. Deep Link và Android App Links

**Deep Link** là đường dẫn mở thẳng một màn hình trong ứng dụng.

**Android App Links** là deep link dùng địa chỉ HTTPS mà Android đã xác minh. Android kiểm tra tên miền và ứng dụng có cùng chủ hay không. Nếu đúng, bấm đường dẫn sẽ mở ứng dụng ngay, không hỏi chọn trình duyệt.

Dự án không dùng `unipass://` vì máy chưa cài ứng dụng không mở được, nhiều ứng dụng nhắn tin không cho bấm, và ứng dụng khác có thể đăng ký trùng tên.

## 4. Cloudflare Pages làm gì

Cloudflare Pages chứa trang web tĩnh trong thư mục `listing-share/`. Trang này có hai việc.

- Giới thiệu UniPass cho người chưa cài ứng dụng hoặc mở bằng máy tính.
- Cung cấp file `assetlinks.json` để Android xác minh ứng dụng.

Trang không kết nối Supabase và không hiển thị nội dung bài đăng. Đây là dự án Pages riêng, tách khỏi trang xác nhận email `unipass-confirm`.

## 5. Vì sao không cần mua tên miền

Cloudflare Pages cấp miễn phí một tên miền con dạng `ten-du-an.pages.dev`, có sẵn HTTPS. App Links chỉ cần một tên miền HTTPS mà nhóm đặt được file lên, nên tên miền con này là đủ.

## 6. File assetlinks.json

File nằm ở `https://unipass-share.pages.dev/.well-known/assetlinks.json` và khai báo hai điều.

- `package_name` là mã ứng dụng, ở đây là `vn.teamunipass.unipass`.
- `sha256_cert_fingerprints` là dấu vân tay của chứng chỉ ký APK.

Khi cài ứng dụng, Android tải file này và so với APK. Khớp cả hai thì tên miền được xác minh. Nhờ vậy ứng dụng giả mạo không thể chiếm đường dẫn của UniPass.

Dấu vân tay là thông tin công khai, đưa lên Git được. **Không đưa lên Git** file keystore (`.jks`, `.keystore`), mật khẩu hoặc private key.

## 7. Luồng chia sẻ đến khi mở bài

Chạm **Chia sẻ** để xem tên tin. Chạm biểu tượng **Sao chép** để lấy đường dẫn hoặc **Ứng dụng khác** để chọn ứng dụng gửi. Cả hai thao tác chỉ gửi đường dẫn. Tên tin dùng để người gửi kiểm tra trước khi chọn.

```mermaid
flowchart TD
  A[Người gửi bấm Chia sẻ] --> K{Chọn thao tác}
  K -->|Sao chép| L[Chép đường dẫn để dán vào tin nhắn]
  L --> C
  K -->|Ứng dụng khác| B[Bảng chia sẻ của Android chỉ gửi đường dẫn]
  B --> C[Người nhận bấm đường dẫn]
  C --> D{Máy đã cài UniPass và tên miền đã xác minh?}
  D -- Không --> E[Trang web giới thiệu UniPass]
  D -- Có --> F[Mở UniPass]
  F --> G{Đã đăng nhập?}
  G -- Chưa --> H[Đăng nhập, đường dẫn được giữ lại]
  H --> I[Đọc bài mới nhất từ Supabase]
  G -- Rồi --> I
  I --> J{Bài còn công khai?}
  J -- Có --> K[Màn Chi tiết tin]
  J -- Không --> L[Thông báo và nút quay lại]
```

Trong code:

1. `listing_link.dart` tạo đường dẫn và đọc mã bài từ đường dẫn. Mã không đúng dạng UUID bị từ chối.
2. `ListingLinkInbox` nhận đường dẫn từ thư viện `app_links` và giữ cho tới khi đăng nhập xong. Nhận nhiều đường dẫn khi chưa đăng nhập thì chỉ giữ cái mới nhất.
3. `ListingLinkListener` lấy đường dẫn ra và mở `ListingDetailScreen` có sẵn. Màn này nằm trên các tab nên bấm Quay lại sẽ về Khám phá, hoặc về màn đang xem dở nếu ứng dụng đã mở từ trước.

Đường dẫn chỉ chứa mã bài. Quyền xem vẫn do RLS của Supabase quyết định, nên biết đường dẫn không đồng nghĩa với xem được bài đã ẩn.

`main.dart` tắt `detectSessionInUri` của Supabase. Nếu để mặc định, một đường dẫn chia sẻ bị gắn thêm token lạ có thể làm ứng dụng đổi sang tài khoản khác. Việc xác nhận email không bị ảnh hưởng vì chạy trên trang web riêng.

## 8. Người nhận chưa cài ứng dụng

Đường dẫn mở trang web giới thiệu, hướng dẫn cài ứng dụng rồi mở lại đường dẫn. Ứng dụng chưa có trên CH Play nên trang không có nút tải.

Zalo và Messenger thường mở đường dẫn trong trình duyệt riêng của chúng. Khi đó App Links không chạy và người dùng thấy trang web dù đã cài ứng dụng. Vì vậy trang có nút **Mở trong UniPass** trên Android.

## 9. Triển khai Cloudflare Pages

Trang chính là https://unipass-share.pages.dev/. Để cập nhật, đăng nhập đúng tài khoản Cloudflare quản lý **unipass-share**, mở terminal ở thư mục gốc UniPass và chạy lệnh sau. Chỉ tải thư mục `listing-share` lên, giữ nguyên dự án xác nhận email.

```powershell
npx wrangler pages deploy ./listing-share --project-name unipass-share --branch main
```

Chỉ làm các bước tạo mới dưới đây nếu cần triển khai trên một dự án khác.

1. Đăng nhập Cloudflare bằng tài khoản được nhóm chọn để quản lý trang chia sẻ.
2. Chọn **Workers & Pages**, tạo dự án **Pages** mới theo cách **Direct Upload** (tải file trực tiếp).
3. Đặt tên `unipass-share`. Nếu tên đã có người dùng, Cloudflare sẽ thêm ký tự vào tên miền. Khi đó chọn tên khác và làm theo mục đổi tên miền bên dưới.
4. Tải lên **nội dung bên trong** thư mục `listing-share/`, gồm cả thư mục `.well-known`. Trên macOS thư mục này bị ẩn, nhấn `Cmd + Shift + .` để hiện.
5. Không thêm file `404.html`. Khi không có file đó, Pages trả `index.html` cho mọi địa chỉ, nhờ vậy `/listing/{id}` không bị lỗi 404.
6. Kiểm tra sau khi triển khai:

```powershell
curl.exe -i https://unipass-share.pages.dev/.well-known/assetlinks.json
```

Kết quả phải là `200`, có `content-type: application/json` và nội dung JSON. Nếu thấy HTML nghĩa là thư mục `.well-known` chưa được tải lên.

**Khi đổi tên miền**, sửa hai nơi rồi chạy `flutter test test/listing_link_test.dart`. Test báo lỗi nếu hai nơi lệch nhau.

- `kListingShareHost` trong `lib/features/explore/logic/listing_link.dart`
- `android:host` trong `android/app/src/main/AndroidManifest.xml`

## 10. Cấu hình và kiểm tra trên máy của thành viên khác

Mỗi máy tính có một chứng chỉ debug riêng. APK build từ máy nào thì `assetlinks.json` phải có dấu vân tay của máy đó.

**Bước 1. Lấy dấu vân tay SHA-256.** Chạy trên máy dùng để build:

```powershell
keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android
```

Nếu báo không tìm thấy `keytool`, dùng bản đi kèm Android Studio trong thư mục `jbr\bin`.

**Bước 2. Thêm vào `assetlinks.json`.** Thêm một dòng vào danh sách `sha256_cert_fingerprints`, giữ các dòng cũ, rồi tải lại thư mục lên Cloudflare.

**Bước 3. Cài lại ứng dụng và xem kết quả xác minh.** Android xác minh lúc cài, cần có mạng.

```powershell
adb shell pm verify-app-links --re-verify vn.teamunipass.unipass
```

Chờ khoảng 20 giây rồi chạy:

```powershell
adb shell pm get-app-links vn.teamunipass.unipass
```

`unipass-share.pages.dev: verified` là đạt. Các giá trị khác, ví dụ `1024`, nghĩa là chưa xác minh được.

**Bước 4. Mở thử.** Thay `ID` bằng mã bài có thật.

```powershell
adb shell am start -W -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d "https://unipass-share.pages.dev/listing/ID"
```

Lệnh này không chỉ định ứng dụng nên Android tự chọn. Nếu thêm `vn.teamunipass.unipass` vào cuối lệnh thì đó là **ép mở** ứng dụng, không chứng minh được App Links đã xác minh. Cách thử sát thực tế nhất là gửi đường dẫn qua ứng dụng nhắn tin rồi bấm vào.

**Khi phát hành chính thức**, bản release cần keystore riêng (hiện `build.gradle.kts` vẫn ký release bằng khóa debug). Lấy SHA-256 của keystore đó bằng lệnh `keytool` ở trên và thêm vào `assetlinks.json`. Nếu phát hành qua CH Play với Play App Signing, lấy SHA-256 ở mục App signing trong Play Console vì Google ký lại ứng dụng. Sau đó xóa các dấu vân tay debug.

## 11. Câu hỏi thường gặp khi bảo vệ

**Vì sao dùng skeleton thay cho vòng xoay?**
Skeleton cho biết trước nội dung gì sắp hiện và giữ chỗ cho nó, nên trang ít bị nhảy.

**Làm sao tải nhanh hơn?**
Cho hai nhóm lệnh không phụ thuộc nhau chạy song song và gửi lệnh tìm gợi ý trước, giảm từ bốn lượt chờ mạng xuống hai.

**Chuyển nhanh giữa các bài có bị lẫn gợi ý không?**
Không. Mỗi lần tải ghi nhớ tin nguồn. Kết quả về mà tin nguồn đã đổi thì bị bỏ.

**App Links khác deep link thường ở đâu?**
App Links dùng HTTPS và được Android xác minh qua `assetlinks.json`, nên ứng dụng khác không giả mạo được.

**Nếu Cloudflare ngừng hoạt động thì sao?**
Máy đã xác minh vẫn mở được ứng dụng. Trang giới thiệu và việc xác minh trên máy mới cài thì không chạy được.

**Chưa đăng nhập mà bấm đường dẫn thì sao?**
Đường dẫn được giữ trong bộ nhớ. Đăng nhập xong ứng dụng tự mở bài. Nếu tắt hẳn ứng dụng trước khi đăng nhập thì cần bấm lại đường dẫn.

**Có ai dùng đường dẫn để xem bài đã ẩn không?**
Không. Ứng dụng vẫn đọc bài qua Supabase và RLS chặn bài đã ẩn hoặc đã gỡ.

**Vì sao trang web không hiện nội dung bài?**
Chỉ người đã đăng nhập mới được đọc bài theo RLS. Hiện bài trên web sẽ phải mở quyền đọc công khai.
