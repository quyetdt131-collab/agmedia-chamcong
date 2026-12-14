-- ====== Lịch gửi thông báo nhắc chấm công (pg_cron + pg_net) — chạy SAU khi đã deploy hàm nhac-cham-cong ======
-- Giờ UTC = giờ Việt Nam − 7: 08:57 → 01:57; 17:30 → 10:30; 16:00 → 09:00.
create extension if not exists pg_cron;
create extension if not exists pg_net;

-- Gọi hàm nhac-cham-cong; khoá gọi lấy từ push_keys nên không nằm trong mã nguồn
create or replace function public.goi_nhac_cham_cong(p_loai text, p_emp uuid default null) returns bigint
language sql security definer set search_path = public as $$
  select net.http_post(
    url := 'https://gqdqyhtjrqagdizplppv.supabase.co/functions/v1/nhac-cham-cong',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-key', (select v from push_keys where k = 'cron_key')),
    body := jsonb_build_object('loai', p_loai, 'emp_id', p_emp),
    timeout_milliseconds := 30000)
$$;
revoke execute on function public.goi_nhac_cham_cong(text, uuid) from public, anon, authenticated;

select cron.unschedule(jobname) from cron.job where jobname in ('nhac-check-in', 'nhac-check-out-t2-t6', 'nhac-check-out-t7');
select cron.schedule('nhac-check-in',        '57 1 * * 1-6', $$select public.goi_nhac_cham_cong('in')$$);
select cron.schedule('nhac-check-out-t2-t6', '30 10 * * 1-5', $$select public.goi_nhac_cham_cong('out')$$);
select cron.schedule('nhac-check-out-t7',    '0 9 * * 6',    $$select public.goi_nhac_cham_cong('out')$$);

-- Tạo khoá VAPID lần đầu (hàm tự tạo nếu chưa có). Sau vài giây kiểm tra:
select public.goi_nhac_cham_cong('init');
-- select k from public.push_keys;                       -- phải có cron_key, vapid_public, vapid_private
-- select status_code, content from net._http_response order by id desc limit 3;
select jobname, schedule from cron.job where jobname like 'nhac-%' order by 1;

-- Nút "Gửi thử" trong app: chỉ gửi tới điện thoại của chính người bấm
create or replace function public.push_test() returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.me() is null then raise exception 'Tài khoản không hợp lệ'; end if;
  perform public.goi_nhac_cham_cong('test', public.me());
end $$;
revoke execute on function public.push_test() from public, anon;
grant execute on function public.push_test() to authenticated;
notify pgrst, 'reload schema';
