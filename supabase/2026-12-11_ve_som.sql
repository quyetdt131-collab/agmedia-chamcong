-- ====== Đơn xin về sớm (thêm 11/12/2026) ======
alter table public.requests drop constraint if exists requests_kind_check;
alter table public.requests add constraint requests_kind_check check (kind in ('leave','forgot','early'));

create or replace function public.submit_early(p_date date, p_time time, p_reason text)
returns requests language plpgsql security definer set search_path = public as $$
declare v_emp uuid := public.me(); v_end time; r requests;
begin
  if v_emp is null then raise exception 'Tài khoản không hợp lệ'; end if;
  if extract(isodow from p_date) = 7 then raise exception 'Ngày này là Chủ nhật, không có ca làm'; end if;
  v_end := case when extract(isodow from p_date) = 6 then time '16:00' else time '17:30' end;
  if p_time is null or p_time <= time '09:00' or p_time >= v_end then
    raise exception 'Giờ về sớm phải sau 09:00 và trước %', to_char(v_end, 'HH24:MI');
  end if;
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Hãy ghi lý do'; end if;
  if exists (select 1 from requests where emp_id = v_emp and kind = 'early' and date_from = p_date and status <> 'rejected') then
    raise exception 'Ngày này đã có đơn xin về sớm';
  end if;
  insert into requests(emp_id, kind, date_from, date_to, t_out, reason)
    values (v_emp, 'early', p_date, p_date, p_time, trim(p_reason)) returning * into r;
  return r;
end $$;
revoke execute on function public.submit_early(date,time,text) from public, anon;
grant execute on function public.submit_early(date,time,text) to authenticated;
select 'submit_early ready' as result;
