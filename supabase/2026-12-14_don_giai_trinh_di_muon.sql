-- ====== Hạn mức đi muộn / quên chấm công + đơn giải trình đi muộn (14/12/2026) ======
-- Quy tắc mới (app tính):
--   - Đi muộn ≤ 15 phút, 3 lần đầu/tháng: cảnh báo, hợp lệ. Quá hạn mức: bắt buộc làm "Đơn giải trình đi muộn".
--   - Quên chấm công (thiếu giờ vào hoặc giờ ra), 5 lần đầu/tháng: cảnh báo, hợp lệ (đủ công).
--     Quá 5 lần: bắt buộc làm "Đơn quên chấm công", duyệt xong mới tính công.
-- Thay đổi CSDL:
--   1) Thêm loại đơn 'late' (giải trình đi muộn).
--   2) Hàm submit_late cho nhân viên gửi đơn giải trình đi muộn.
--   3) Bỏ giới hạn 5 đơn quên chấm công/tháng ở máy chủ (vì quá hạn mức là lúc BẮT BUỘC làm đơn).
-- Chạy lại nhiều lần không sao.

alter table public.requests drop constraint if exists requests_kind_check;
alter table public.requests add constraint requests_kind_check check (kind in ('leave','forgot','early','late'));

create or replace function public.submit_late(p_date date, p_reason text)
returns requests language plpgsql security definer set search_path = public as $$
declare v_emp uuid := public.me(); v_in timestamptz; r requests;
begin
  if v_emp is null then raise exception 'Tài khoản không hợp lệ'; end if;
  if p_date is null or p_date > (now() at time zone 'Asia/Ho_Chi_Minh')::date then raise exception 'Không làm đơn cho ngày trong tương lai'; end if;
  if extract(isodow from p_date) = 7 then raise exception 'Ngày này là Chủ nhật, không có ca làm'; end if;
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Hãy ghi lý do đi muộn'; end if;
  select check_in into v_in from attendance where emp_id = v_emp and work_date = p_date;
  if v_in is null or (v_in at time zone 'Asia/Ho_Chi_Minh')::time <= time '09:00' then
    raise exception 'Ngày này bạn không đi muộn';
  end if;
  if exists (select 1 from requests where emp_id = v_emp and kind = 'late' and date_from = p_date and status <> 'rejected') then
    raise exception 'Ngày này đã có đơn giải trình đi muộn';
  end if;
  insert into requests(emp_id, kind, date_from, date_to, reason)
    values (v_emp, 'late', p_date, p_date, trim(p_reason)) returning * into r;
  return r;
end $$;
revoke execute on function public.submit_late(date,text) from public, anon;
grant execute on function public.submit_late(date,text) to authenticated;

create or replace function public.submit_forgot(p_date date, p_what text, p_in time, p_out time, p_reason text)
returns requests language plpgsql security definer set search_path = public as $$
declare v_emp uuid := public.me(); r requests;
begin
  if v_emp is null then raise exception 'Tài khoản không hợp lệ'; end if;
  if p_date > (now() at time zone 'Asia/Ho_Chi_Minh')::date then raise exception 'Không làm đơn cho ngày trong tương lai'; end if;
  if extract(isodow from p_date) = 7 then raise exception 'Ngày này là Chủ nhật, không có ca làm'; end if;
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Hãy ghi lý do'; end if;
  if (p_what <> 'out' and p_in is null) or (p_what <> 'in' and p_out is null) then raise exception 'Hãy điền giờ thực tế'; end if;
  if exists (select 1 from requests where emp_id = v_emp and kind = 'forgot' and forgot_date = p_date and status <> 'rejected') then
    raise exception 'Ngày này đã có đơn quên chấm công';
  end if;
  insert into requests(emp_id, kind, forgot_date, what, t_in, t_out, reason)
    values (v_emp, 'forgot', p_date, p_what,
            case when p_what <> 'out' then p_in end, case when p_what <> 'in' then p_out end, trim(p_reason))
    returning * into r;
  return r;
end $$;

notify pgrst, 'reload schema';

-- Kiểm tra: phải thấy submit_late và ràng buộc có 'late'
select proname from pg_proc where proname in ('submit_late','submit_forgot') order by 1;
select pg_get_constraintdef(oid) from pg_constraint where conname = 'requests_kind_check';
