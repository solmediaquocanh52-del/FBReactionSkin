# FBReactionSkin 1.0.0

Đổi hình 7 reaction có sẵn của Facebook (Like, Love, Care, Haha, Wow, Sad, Angry)
sang phong cách **Cinematic** bóng kính — chỉ đổi phần hiển thị trên máy này,
bấm vào vẫn gửi đúng loại reaction gốc lên server.

- Package: `com.anhdang.fbreactionskin`
- App đích: Facebook iOS — bundle ID `com.facebook.Facebook`
  (đã kiểm chứng qua iTunes Lookup, App Store id 284882215)
- Bản 1.0.0 là **bản dò + thử thay hình** trong cùng một bản:
  - Lớp 1: móc `UIImage imageNamed` — tên ảnh khớp từ khoá reaction thì trả
    ảnh Cinematic tương ứng; ghi log tên ảnh + stack (không lặp).
  - Lớp 2: quét cây view mỗi ~1.2s; view có `accessibilityLabel` khớp đúng tên
    một reaction (Anh/Việt) thì phủ ảnh Cinematic lên trên.
  - Probe: khi nghi ngờ khay reaction xuất hiện (≥4 loại trong 1 lần quét)
    thì dump cây view/layer vào log, có trần ngân sách (tối đa 3 lần/phiên).
- Log: `Documents/FBReactionSkin.log` trong sandbox Facebook, ghi bất đồng bộ,
  trần ~5MB. Nút nổi **RS** trong Facebook mở bảng trạng thái, xem/chia sẻ/xoá log.
- Cài đặt: trang FBReactionSkin trong app Cài đặt (bật/tắt tweak, bật/tắt log).
- Hình Cinematic: cắt từ ảnh minh hoạ đã duyệt, xử lý thành 7 PNG 240×240
  (mặt tròn = mặt nạ tròn, Like/Love = bo góc) trong `layout/Library/FBReactionSkin/`.

Build: GitHub Actions, 3 scheme rootless / rootful / roothide
(workflow ở `.github/workflows/build.yml`; bản rời `build-1.0.0.yml` đính kèm —
khi tự đẩy tay, nhớ đặt file đó vào `.github/workflows/build.yml` và tạo commit mới).
