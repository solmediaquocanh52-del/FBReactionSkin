# FBReactionSkin 1.0.1

Đổi hình 7 reaction có sẵn của Facebook (Like, Love, Care, Haha, Wow, Sad, Angry)
sang phong cách **Cinematic** bóng kính — chỉ đổi phần hiển thị trên máy này,
bấm vào vẫn gửi đúng loại reaction gốc lên server.

- Package: `com.anhdang.fbreactionskin`
- App đích: Facebook iOS — bundle ID `com.facebook.Facebook`
  (đã kiểm chứng qua iTunes Lookup, App Store id 284882215)

## Thay đổi 1.0.1 (theo log máy thật của 1.0.0, phiên 2026-12-08 02:21)

- **Bỏ hẳn nút nổi RS + bảng trong Facebook.** Nhật ký chuyển về trang
  Cài đặt của tweak (Cài đặt → FBReactionSkin → mục Nhật ký): xem log dạng
  cuộn, **Chia sẻ log**, **Xoá log**, kèm số liệu trạng thái (số lần khởi
  động, số lần phủ hình từng loại, số lần móc ảnh chạy, số lần dump,
  nguồn đọc cài đặt).
- **Kênh log mới:** kênh chính là CFPreferences (miền
  `com.anhdang.fbreactionskin`, khoá `logLines`, giữ 300 dòng cuối; kênh này
  đã chứng minh với Messenger ở ClownEdit 1.0.3, chưa chứng minh với
  Facebook) + file `Documents/FBReactionSkin.log` trong sandbox Facebook
  làm dự phòng. Trang nhật ký đọc CFPreferences trước, không có thì tự tìm
  trong container Facebook (file prefs bị sandbox giữ lại, rồi tới
  Documents) và luôn ghi rõ đang hiển thị nguồn nào.
- **Sửa lỗi phủ hình vô hình của 1.0.0:** log cho thấy cả 7 view mang nhãn
  reaction đều có kích thước `{0,0}` nên lớp phủ đặt lên chúng không thể
  thấy được. Nay view nhãn 0x0 thì leo chuỗi superview tìm view cha gần
  nhất có kích thước thật 14–64pt làm **neo** và phủ hình vào neo (ô vuông
  căn giữa, tối đa 48pt); không tìm thấy neo thì ghi `no-anchor` kèm toàn
  bộ chuỗi. Kiểm tra lớp phủ đã có bằng cách quét trực tiếp subviews của
  neo nên không phủ trùng khi ComponentKit tái tạo view.
- **Probe mạnh hơn:** khi nghi ngờ khay reaction (≥4 loại trong 1 lần
  quét), dump **mọi cửa sổ** (không chỉ cửa sổ khoá `FBShakeWindow` như
  1.0.0 — dump cũ bị cắt ở 20 dòng và một lần dump trúng cây UITextView
  của bảng RS), kèm chuỗi superview đầy đủ + cây con của từng view mang
  nhãn, và class của `layer.contents` (nơi drawable Keyframes sẽ lộ diện).
  Vẫn có trần ngân sách + tối đa 3 lần dump/phiên.

## Cơ chế thử thay hình (giữ từ 1.0.0)

- Lớp 1: móc `UIImage imageNamed` — log 1.0.0 cho thấy **0 lần khớp** cả
  phiên (Facebook không nạp icon reaction qua đường này với tên khớp).
  Vẫn giữ móc vì rẻ, nhưng không trông cậy vào nó.
- Lớp 2: quét cây view mỗi ~1.2s; view có `accessibilityLabel` khớp đúng
  tên một reaction (Anh/Việt) thì phủ ảnh Cinematic (lên chính view nếu
  view có kích thước thật, lên neo nếu view 0x0 như trên).

- Cài đặt đọc bằng **file thang** là đường chính (bài học ClownEdit 1.0.5
  đã chứng minh trên Facebook), CFPreferences chỉ là dự phòng; log khởi
  động ghi rõ nguồn đã cấp cài đặt.
- Hình Cinematic: cắt từ ảnh minh hoạ đã duyệt, xử lý thành 7 PNG 240×240
  (mặt tròn = mặt nạ tròn, Like/Love = bo góc) trong `layout/Library/FBReactionSkin/`.

Build: GitHub Actions, 3 scheme rootless / rootful / roothide
(workflow ở `.github/workflows/build.yml`; bản rời `build-1.0.1.yml` đính kèm —
khi tự đẩy tay, nhớ đặt file đó vào `.github/workflows/build.yml` và tạo commit mới,
không bấm Re-run).
