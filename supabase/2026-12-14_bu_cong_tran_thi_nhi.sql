-- ====== Bù công 01/12 – 11/12/2026 cho Trần Thị Nhi (Admin chỉnh, 14/12/2026) ======
-- Lý do: app chấm công mới dùng từ 11/12/2026, các ngày trước đó nhân viên đi làm đủ nhưng chưa có dữ liệu.
-- Việc lệnh này làm:
--   1) Đặt ngày bắt đầu tính công của Trần Thị Nhi là 01/12/2026 (cột employees.created_at).
--   2) Ghi giờ vào 09:00, giờ ra 17:30 (Thứ Bảy 16:00) cho các ngày làm việc 1–11/12 còn trống.
--      Chủ nhật 6/12 bỏ qua. Ngày nào đã có dữ liệu chấm công thật thì GIỮ NGUYÊN, không ghi đè.
--      Riêng ngày 11/12: nếu đã có giờ chấm thật nhưng thiếu giờ vào hoặc ra thì chỉ điền phần thiếu.
--      Các dòng bù có device_id = 'ADMIN-BU-CONG', không có khoảng cách GPS, để phân biệt với chấm công thật.
-- Chạy lại nhiều lần không sao (không tạo trùng).
do $$
declare v_emp uuid; v_n int;
begin
  select count(*) into v_n from public.employees where full_name = 'Trần Thị Nhi';
  if v_n <> 1 then raise exception 'Tìm thấy % nhân viên tên "Trần Thị Nhi", cần đúng 1 người', v_n; end if;
  select id into v_emp from public.employees where full_name = 'Trần Thị Nhi';

  update public.employees
     set created_at = timestamptz '2026-12-01 00:00:00+07'
   where id = v_emp and created_at > timestamptz '2026-12-01 00:00:00+07';

  insert into public.attendance (emp_id, work_date, check_in, check_out, device_id)
  select v_emp, g.d::date,
         (g.d::date + time '09:00') at time zone 'Asia/Ho_Chi_Minh',
         (g.d::date + case when extract(isodow from g.d) = 6 then time '16:00' else time '17:30' end) at time zone 'Asia/Ho_Chi_Minh',
         'ADMIN-BU-CONG'
  from generate_series(date '2026-12-01', date '2026-12-11', interval '1 day') g(d)
  where extract(isodow from g.d) <> 7
  on conflict (emp_id, work_date) do nothing;

  -- Ngày 11/12 (ngày đầu dùng app): giữ giờ chấm thật, chỉ điền phần còn thiếu (vào 09:00, ra 17:30)
  update public.attendance
     set check_in  = coalesce(check_in,  timestamptz '2026-12-11 09:00:00+07'),
         check_out = coalesce(check_out, timestamptz '2026-12-11 17:30:00+07'),
         device_id = 'ADMIN-BU-CONG:' || coalesce(device_id, '')
   where emp_id = v_emp and work_date = date '2026-12-11'
     and (check_in is null or check_out is null)
     and coalesce(device_id, '') not like 'ADMIN-BU-CONG%';
end $$;

-- Xem kết quả: mỗi ngày 1–11/12 của Trần Thị Nhi
select a.work_date,
       to_char(a.check_in  at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI') as gio_vao,
       to_char(a.check_out at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI') as gio_ra,
       case when a.device_id like 'ADMIN-BU-CONG%' then 'Admin bù công' else 'Chấm công thật' end as nguon
from public.attendance a join public.employees e on e.id = a.emp_id
where e.full_name = 'Trần Thị Nhi' and a.work_date between date '2026-12-01' and date '2026-12-11'
order by a.work_date;
