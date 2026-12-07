# FBReactionSkin 1.0.3 — BẢN THỬ CUỐI

Đổi hình 7 reaction có sẵn của Facebook (Like, Love, Care, Haha, Wow, Sad, Angry)
sang phong cách **Cinematic** bóng kính — chỉ đổi phần hiển thị trên máy này,
bấm vào vẫn gửi đúng loại reaction gốc lên server.

- Package: `com.anhdang.fbreactionskin`
- App đích: Facebook iOS — bundle ID `com.facebook.Facebook`
  (đã kiểm chứng qua iTunes Lookup, App Store id 284882215)

## Vì sao 1.0.3 đổi hẳn cơ chế

Ba vòng đầu đều không hiện được hình trên máy thật:

- **1.0.0** — móc `UIImage imageNamed` theo tên reaction: 0 lần khớp cả phiên;
  phủ hình lên view mang nhãn: view nhãn có khung `0×0` nên vô hình.
- **1.0.1** — chốt cấu trúc: 7 view mang nhãn KHÔNG phải icon, mỗi view chỉ
  chứa 1 `UILabel` cỡ chữ của tên reaction; cả 7 chung 1 view cha
  `UIView {{28,y},{334,0}}` trực tiếp dưới `FBNewsFeedView`, layer có
  15 sublayer. Phủ hình theo khung view là vô nghĩa.
- **1.0.2** — đặt `CALayer` hình Cinematic (`RSkin.*`) lên các layer icon
  trong cây layer của container + ẩn layer gốc: anh vẫn báo "vẫn lỗi".

→ **1.0.3 không cố thay thế cách Facebook tự vẽ nữa.** Không sửa layer/view
nào của Facebook, không ẩn layer gốc, không đặt `RSkin.*`.

## Cơ chế 1.0.3 — KHAY TỰ VẼ phủ lên khay thật

Khi khay reaction thật **mở**, tweak vẽ khay của chính mình đè đúng lên vị
trí khay thật: viên kính tối Cinematic (nền đen kính ~88%, viền sáng mảnh,
bo tròn, bóng đổ) + 7 hình Cinematic nằm **đúng tâm của 7 icon gốc**.

- **Khay tự vẽ không nhận chạm:** `userInteractionEnabled = NO` cho cover
  và mọi view con — mọi thao tác chạm/trượt/thả đều xuyên xuống khay thật
  bên dưới, Facebook tự xử lý việc chọn reaction như nguyên bản.
- **Phản chiếu trạng thái chọn:** khi icon gốc đang được chọn (to hơn
  ≥1.25 lần các icon anh em lúc trượt chọn), icon Cinematic tương ứng
  phóng to theo đúng tỉ lệ và hiện tên tiếng Việt phía trên khay.
- Mất dấu hiệu khay mở ở 2 lượt quét nhanh (0.15s) liên tiếp → ẩn cover.

### Phát hiện "khay đang mở" — 4 dấu hiệu độc lập (chỉ cần 1 cái bắn)

- **D1 — hàng layer icon:** quét cây layer của mọi cửa sổ tìm 1 hàng
  ngang ≥6 layer có `contents`, gần vuông 28–64pt, hiển thị thật, tổng
  rộng 260–380, cao ≤80, nằm trong 75% phía trên màn hình → lấy đúng tâm
  icon thật. Thiếu icon thì nội suy tâm chia đều theo bề rộng hàng.
- **D2 — container đã biết:** container 334pt dưới `FBNewsFeedView` —
  cây layer con của nó xuất hiện hàng icon như D1, hoặc cấu trúc layer
  của nó thay đổi đáng kể trong lúc đang ấn giữ → dùng hình học của
  container.
- **D3 — cụm nhãn có hình học thật:** ≥4 view nhãn reaction mà chuỗi
  view cha cho ra khung thật 260–380 × 30–90 → dùng khung đó, tâm icon
  chia đều.
- **D4 — dấu vết ấn giữ:** gesture nhận diện ấn giữ do chính tweak gắn
  quan sát trên cửa sổ Facebook (không chặn chạm, `cancelsTouchesInView
  = NO`, nhận diện đồng thời) đang ở Began/Changed + có container →
  hình học dự phòng: khay rộng 334 canh theo container, nằm ngay phía
  trên container (không có container thì canh theo điểm chạm).

Mọi bước phát hiện/vẽ đều bọc `@try/@catch` — lỗi bất kỳ thì cover tự
tắt cho phiên đó, Facebook chạy nguyên bản.

## Giữ nguyên từ các bản trước

- Nhật ký ở **Cài đặt → FBReactionSkin → Nhật ký** (xem / chia sẻ / xoá +
  số liệu trạng thái, nay có thêm số lần khay tự vẽ đã hiện theo từng
  dấu hiệu D1–D4) — không có nút nổi trong Facebook.
- Cài đặt đọc bằng **file thang** là đường chính (bài học ClownEdit 1.0.5
  đã chứng minh trên Facebook), CFPreferences chỉ là dự phòng; log khởi
  động ghi rõ nguồn đã cấp cài đặt.
- Log `Documents/FBReactionSkin.log` trong sandbox Facebook làm dự phòng,
  ghi bất đồng bộ, trần ~5MB; kênh CFPreferences giữ nguyên.
- Lớp 1: móc `UIImage imageNamed` (rẻ, vô hại, giữ lại nhưng không trông cậy).
- Hình Cinematic: 7 PNG 240×240 trong `layout/Library/FBReactionSkin/`.
- Công tắc riêng **Khay tự vẽ** (`coverTray`, mặc định Bật) trong Cài đặt
  để tắt riêng phần cover mà không tắt cả tweak.

## Cách test bản 1.0.3 trên máy (chỉ phán quyết bằng mắt — không cần gửi log)

1. Cài .deb, respring nếu Sileo yêu cầu.
2. **Thoát hẳn Facebook rồi mở lại** (bắt buộc trước khi phán xét).
3. **Ấn giữ nút Like và trượt qua khay reaction** — có thấy viên kính tối
   Cinematic với 7 hình Cinematic hiện lên không, và thả tay trên 1 icon
   thì reaction đó có được chọn đúng không?
4. Phán quyết 1 câu: được / không được.

Build: GitHub Actions, 3 scheme rootless / rootful / roothide
(workflow ở `.github/workflows/build.yml`; bản rời `build-1.0.3.yml` đính kèm —
khi tự đẩy tay, nhớ đặt file đó vào `.github/workflows/build.yml` và tạo commit mới,
không bấm Re-run).
