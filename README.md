# AG MEDIA – Chấm công GPS & giao việc Affiliate

Link: https://quyetdt131-collab.github.io/agmedia-chamcong/

- Giao diện: `index.html` (GitHub Pages)
- Máy chủ: Supabase project `agmedia-chamcong` (đăng nhập, cơ sở dữ liệu, phân quyền)
- Cấu trúc CSDL + quy tắc phân quyền: `supabase/schema.sql`

## Vai trò
| | Nhân viên | Quản lý | Admin |
|---|---|---|---|
| Chấm công, gửi đơn | Của mình | Của mình | ✓ |
| Xem bảng công, dự án, video | Của mình | Cả team | Tất cả |
| Duyệt đơn, giao việc | – | Team mình | Tất cả |
| Tạo/khoá tài khoản, cài đặt | – | – | ✓ |

Quyền được kiểm tra trong cơ sở dữ liệu (Row Level Security), không chỉ ẩn trên giao diện.

## Tạo tài khoản nhân viên
1. Admin → tab **Nhân sự** → Thêm nhân viên (họ tên, email, vai trò, team).
2. Hệ thống tạo **mã kích hoạt** 8 ký tự → bấm "Sao chép tin nhắn" gửi cho nhân viên.
3. Nhân viên mở link → **Kích hoạt tài khoản** → nhập email + mã + tự đặt mật khẩu.
4. Lần chấm công đầu tiên gắn điện thoại vào tài khoản (chống chấm hộ).
5. Quên mật khẩu → Admin bấm **Cấp lại mã**. Đổi điện thoại → **Đặt lại thiết bị**. Nghỉ việc → **Khoá**. Dữ liệu cũ luôn được giữ.

## Quy định (kiểm tra trên máy chủ)
- Vào 09:00 T2–T7; ra 17:30 T2–T6, 16:00 T7. Giờ lấy theo máy chủ (Asia/Ho_Chi_Minh).
- Chỉ chấm trong bán kính cài đặt (mặc định 100 m) quanh văn phòng.
- 2 ngày phép có công/tháng (có đơn); 3 lần muộn ≤ 15 phút/tháng; 5 đơn quên chấm công/tháng.
