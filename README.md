# AG MEDIA – Chấm công GPS & giao việc Affiliate (bản chạy thử)

Web một trang (chỉ cần `index.html`), chạy được trên GitHub Pages.

## Tính năng
- Chấm công check-in / check-out theo GPS, chỉ cho phép trong bán kính văn phòng (mặc định 100 m quanh 20.9838271, 105.7768483).
- Quy định: vào 09:00 T2–T7; ra 17:30 T2–T6, 16:00 T7; 2 ngày phép có công/tháng (có đơn); 3 lần đi muộn ≤ 15 phút/tháng; 5 lần quên chấm công/tháng (có đơn).
- Đơn xin nghỉ, đơn quên check-in/check-out, quản lý duyệt/từ chối.
- Bảng công tháng, tổng hợp cả nhóm.
- Giao việc (Kanban, deadline), dự án Affiliate (chờ duyệt / đã duyệt / từ chối, chỉ tiêu apply/ngày), video đăng kênh.

## Đưa lên GitHub Pages
1. Tạo repo mới (Public), tải `index.html` và `README.md` lên nhánh `main`.
2. Vào **Settings → Pages → Build and deployment → Source: Deploy from a branch**, chọn `main` / `/ (root)` → **Save**.
3. Sau 1–2 phút, trang chạy tại `https://<tên-tài-khoản>.github.io/<tên-repo>/`.

## Dùng trên điện thoại
- Mở link Pages bằng Safari (iPhone) hoặc Chrome (Android), bấm **Lấy vị trí GPS** → **Cho phép**.
- Thêm ra màn hình chính: Safari → Chia sẻ → *Thêm vào MH chính*; Chrome → ⋮ → *Thêm vào màn hình chính*.

## Giới hạn của bản thử
- Dữ liệu lưu trong trình duyệt của từng máy (localStorage), chưa đồng bộ giữa nhân viên và quản lý.
- Vai trò Nhân viên / Quản lý chọn tay, chưa có đăng nhập.
- Bản chính thức cần thêm máy chủ + cơ sở dữ liệu (ví dụ Supabase/Firebase) và đăng nhập.
