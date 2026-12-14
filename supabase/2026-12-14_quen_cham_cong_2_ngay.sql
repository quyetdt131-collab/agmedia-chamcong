-- ====== Đơn quên chấm công chỉ gửi trong vòng 2 ngày — 14/12/2026 ======
-- Ví dụ hôm nay 14/12 thì chỉ làm đơn cho 12/12, 13/12, 14/12. Chạy lại nhiều lần không sao.
-- (Phần "ngày không chấm lần nào tính là vắng, không dùng hạn mức 5 lần" nằm ở app, không cần SQL.)
create or replace function public.submit_forgot(p_date date, p_what text, p_in time, p_out time, p_reason text)
returns requests language plpgsql security definer set search_path = public as $$
declare v_emp uuid := public.me(); v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; r requests;
begin
  if v_emp is null then raise exception 'Tài khoản không hợp lệ'; end if;
  if p_date > v_today then raise exception 'Không làm đơn cho ngày trong tương lai'; end if;
  if p_date < v_today - 2 then
    raise exception 'Đơn quên chấm công chỉ gửi trong vòng 2 ngày (từ % trở đi). Ngày này đã quá hạn, hãy báo Admin.', to_char(v_today - 2, 'DD/MM');
  end if;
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
revoke execute on function public.submit_forgot(date,text,time,time,text) from public, anon;
grant execute on function public.submit_forgot(date,text,time,time,text) to authenticated;
notify pgrst, 'reload schema';
