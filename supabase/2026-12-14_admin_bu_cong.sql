-- ====== Nút "Bù công" cho Admin (14/12/2026) — chạy 1 lần ======
-- Admin chọn nhân viên + khoảng ngày trong tab Nhân sự, hàm này:
--   - ghi giờ vào 09:00, giờ ra 17:30 (Thứ Bảy 16:00) cho các ngày làm việc còn trống
--     (bỏ Chủ nhật và ngày lễ; ngày lễ vốn đã được 1 công);
--   - ngày đã có chấm công thật thì giữ giờ thật, chỉ điền phần thiếu (không đụng hôm nay);
--   - nếu ngày bắt đầu tính công của người đó muộn hơn "từ ngày" thì lùi về "từ ngày";
--   - đánh dấu device_id 'ADMIN-BU-CONG' để app hiện chữ "Admin bù công".
-- Chỉ Admin gọi được. Chạy lại nhiều lần không sao.
create or replace function public.admin_bu_cong(p_emp uuid, p_from date, p_to date)
returns int language plpgsql security definer set search_path = public as $$
declare v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; n1 int; n2 int;
begin
  if coalesce(public.my_role(), '') <> 'admin' then raise exception 'Chỉ Admin được bù công'; end if;
  if not exists (select 1 from employees where id = p_emp) then raise exception 'Không tìm thấy nhân viên'; end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Khoảng ngày không hợp lệ'; end if;
  if p_to > v_today then raise exception 'Không bù công cho ngày trong tương lai'; end if;
  if p_to - p_from > 62 then raise exception 'Mỗi lần bù tối đa 2 tháng'; end if;

  update employees set created_at = (p_from + time '00:00') at time zone 'Asia/Ho_Chi_Minh'
   where id = p_emp and created_at > (p_from + time '00:00') at time zone 'Asia/Ho_Chi_Minh';

  insert into attendance (emp_id, work_date, check_in, check_out, device_id)
  select p_emp, g.d::date,
         (g.d::date + time '09:00') at time zone 'Asia/Ho_Chi_Minh',
         (g.d::date + case when extract(isodow from g.d) = 6 then time '16:00' else time '17:30' end) at time zone 'Asia/Ho_Chi_Minh',
         'ADMIN-BU-CONG'
  from generate_series(p_from, p_to, interval '1 day') g(d)
  where extract(isodow from g.d) <> 7
    and not exists (select 1 from holidays h where h.d = g.d::date)
  on conflict (emp_id, work_date) do nothing;
  get diagnostics n1 = row_count;

  update attendance a
     set check_in  = coalesce(a.check_in,  (a.work_date + time '09:00') at time zone 'Asia/Ho_Chi_Minh'),
         check_out = coalesce(a.check_out, (a.work_date + case when extract(isodow from a.work_date) = 6 then time '16:00' else time '17:30' end) at time zone 'Asia/Ho_Chi_Minh'),
         device_id = 'ADMIN-BU-CONG:' || coalesce(a.device_id, '')
   where a.emp_id = p_emp and a.work_date between p_from and p_to and a.work_date < v_today
     and (a.check_in is null or a.check_out is null)
     and coalesce(a.device_id, '') not like 'ADMIN-BU-CONG%';
  get diagnostics n2 = row_count;
  return n1 + n2;
end $$;
revoke execute on function public.admin_bu_cong(uuid, date, date) from public, anon;
grant execute on function public.admin_bu_cong(uuid, date, date) to authenticated;
notify pgrst, 'reload schema';

-- Kiểm tra: phải hiện 1 dòng admin_bu_cong
select proname from pg_proc where proname = 'admin_bu_cong';
