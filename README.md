# FBReactionSkin 1.0.2

Đổi hình 7 reaction có sẵn của Facebook (Like, Love, Care, Haha, Wow, Sad, Angry)
sang phong cách **Cinematic** bóng kính — chỉ đổi phần hiển thị trên máy này,
bấm vào vẫn gửi đúng loại reaction gốc lên server.

- Package: `com.anhdang.fbreactionskin`
- App đích: Facebook iOS — bundle ID `com.facebook.Facebook`
  (đã kiểm chứng qua iTunes Lookup, App Store id 284882215)

## Thay đổi 1.0.2 (theo log máy thật của 1.0.1, phiên 2026-12-08 02:43)

Anh báo "vẫn lỗi" — log chốt được cấu trúc thật:

- **Cả 7 view mang nhãn reaction KHÔNG phải icon.** Mỗi view là `UIView`
  kích thước `{0,0}` chỉ chứa đúng 1 `UILabel` có kích thước bằng độ dài
  của TÊN reaction (Thích 30.7×13.3, Yêu thích 50.7×13.3, Thương thương
  83×13.3, Haha 28.3, Wow 26.3, Buồn 28, Phẫn nộ 44 — đều cao 13.3).
  Chúng là thành phần **nhãn chữ**. Phủ hình lên khung view (cả 1.0.0 lẫn
  bản neo-của-1.0.1) là vô nghĩa — bộ đếm 1.0.1 ghi 21 lần phủ vô hình.
  → **1.0.2 bỏ hẳn cơ chế phủ hình lên view.**
- **Cả 7 view nhãn dùng chung 1 view cha:** `UIView {{28, y}, {334, 0}}`
  nằm trực tiếp dưới `FBNewsFeedView` (y trôi 580→547→444 theo cuộn feed —
  nó đi cùng 1 bài viết), **layer của nó có 15 sublayer**. 334pt ≈ chiều
  rộng khay reaction. Hình học icon thật gần như chắc chắn nằm trong cây
  LAYER của container này — chưa vòng nào dump cây layer cả. Cửa sổ còn có
  `_FBFeedbackReactionsTouchHandlerView` phủ feed.
- **Kênh log ở Cài đặt chạy được** (log 1.0.1 được xuất từ Cài đặt):
  nguồn thắng là *file prefs trong container Facebook*, KHÔNG phải
  CFPreferences (kênh CF không cho ra gì đọc được). Giữ nguyên thứ tự
  nguồn của trình xem log, không đụng vào.
- Lớp 1 `imageNamed`: vẫn **0 lần khớp**.

### Cơ chế 1.0.2 — chuyển từ khung view sang cây LAYER

- **Định vị:** nhãn reaction chỉ còn là tín hiệu kích hoạt để tìm
  container (view cha [1] của view nhãn: `UIView` ngang 334pt, cao 0,
  trực tiếp dưới `FBNewsFeedView`).
- **Probe mới (trọng tâm):** khi tìm thấy container, dump đệ quy cây
  LAYER của nó (sâu 4, ngân sách ~200 dòng): mỗi sublayer ghi class,
  frame của layer, class của `contents` (CGImage / drawable KF / khác),
  `name`, `hidden`, `zPosition`. Tối đa 3 lần dump/phiên + dump thêm mỗi
  khi số sublayer hoặc frame của sublayer thay đổi đáng kể. Cũng dump cây
  layer của view khác có layer 10–20 sublayer và chiều rộng 300–360 khi
  nghi ngờ khay đang mở. Log ghi rõ hình học layer của container có đổi
  khi ≥4 nhãn hiện diện so với khi không.
- **Thử thay hình ở tầng layer:** từ cây layer của container, tìm layer
  ứng viên icon = layer (hoặc layer cháu) có `contents`, khung gần vuông
  28–56pt, xếp thành 1 hàng ngang; sắp theo x, 7 layer đầu tiên từ trái
  sang phải ↦ like, love, care, haha, wow, sad, angry. Mỗi loại thêm 1
  `CALayer` tên `RSkin.<loại>` (contents = CGImage Cinematic,
  `contentsGravity` resizeAspect, frame = frame của layer icon gốc trong
  hệ toạ độ của superlayer của nó, `zPosition` trên các layer anh em) vào
  superlayer của layer gốc; layer gốc chỉ bị ẩn (`opacity` 0) khi nó là
  layer lá chứa contents (log ghi rõ đã ẩn gì; ComponentKit tự tái tạo
  layer nên không có ẩn vĩnh viễn nào bị lưu lại). Mỗi lượt quét (1.2s)
  tự kiểm tra/sửa theo tên `RSkin.*` — không đặt trùng. Không gom được
  thành 1 hàng sạch thì ghi `no-row` kèm dump layer đầy đủ và **không đặt
  gì cả** (kết quả probe thuần cho lượt quét đó).

## Giữ nguyên từ các bản trước

- Nhật ký ở **Cài đặt → FBReactionSkin → Nhật ký** (xem / chia sẻ / xoá +
  số liệu trạng thái) — không còn nút nổi trong Facebook từ 1.0.1.
- Cài đặt đọc bằng **file thang** là đường chính (bài học ClownEdit 1.0.5
  đã chứng minh trên Facebook), CFPreferences chỉ là dự phòng; log khởi
  động ghi rõ nguồn đã cấp cài đặt.
- Log `Documents/FBReactionSkin.log` trong sandbox Facebook làm dự phòng,
  ghi bất đồng bộ, trần ~5MB; kênh CFPreferences giữ nguyên như cũ.
- Lớp 1: móc `UIImage imageNamed` (rẻ, giữ lại nhưng không trông cậy).
- Hình Cinematic: 7 PNG 240×240 trong `layout/Library/FBReactionSkin/`.

## Cách test bản 1.0.2 trên máy

1. Cài .deb, respring nếu Sileo yêu cầu.
2. **Thoát hẳn Facebook rồi mở lại** (bắt buộc trước khi phán xét).
3. Cuộn feed qua vài bài viết.
4. **Ấn giữ nút Like và GIỮ khay reaction mở khoảng 5 giây** để máy quét
   kịp bắt cây layer của khay đang mở; nếu icon trông đã đổi thì chụp
   màn hình khay lại.
5. Vào **Cài đặt → FBReactionSkin → Nhật ký → Chia sẻ log** gửi log về,
   kèm 1 câu phán quyết: hình đã đổi / chưa đổi.

Build: GitHub Actions, 3 scheme rootless / rootful / roothide
(workflow ở `.github/workflows/build.yml`; bản rời `build-1.0.2.yml` đính kèm —
khi tự đẩy tay, nhớ đặt file đó vào `.github/workflows/build.yml` và tạo commit mới,
không bấm Re-run).
