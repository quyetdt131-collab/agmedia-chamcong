-- ====== Chỉ Admin xem được chấm công của người khác (14/12/2026) ======
-- Trước: Quản lý đọc được giờ chấm công của nhân viên cùng team.
-- Sau:   mỗi người chỉ đọc được giờ chấm công của chính mình; Admin đọc được của tất cả.
-- Không đổi: Admin vẫn toàn quyền; Quản lý vẫn xem và duyệt đơn, giao việc cho nhân viên cùng team.
-- Chạy lại nhiều lần không sao.
drop policy if exists att_read on public.attendance;
create policy att_read on public.attendance for select to authenticated
  using (emp_id = public.me() or public.my_role() = 'admin');

-- Kiểm tra: phải thấy đúng 1 dòng att_read với điều kiện mới
select policyname, qual from pg_policies where schemaname = 'public' and tablename = 'attendance';
