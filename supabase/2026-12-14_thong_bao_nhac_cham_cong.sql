-- ====== Thông báo nhắc chấm công (Web Push) — 14/12/2026 ======
-- 08:57 T2–T7: "Bạn nhớ chấm công nhé!" cho người chưa check-in.
-- 17:30 T2–T6, 16:00 T7: "Nhớ checkout trước khi về nhé!" cho người đã check-in mà chưa check-out.
-- Bỏ qua Chủ nhật, ngày lễ, ngày nghỉ phép cả ngày đã duyệt.
-- Khoá VAPID và khoá gọi cron do hàm máy chủ nhac-cham-cong tự tạo, lưu trong push_keys; không ai đọc được ngoài máy chủ.
-- Chạy lại nhiều lần không sao.

-- 1) Khoá riêng của máy chủ (chỉ service_role/postgres đọc được)
create table if not exists public.push_keys (k text primary key, v text not null);
alter table public.push_keys enable row level security;
revoke all on public.push_keys from anon, authenticated;
insert into public.push_keys(k, v) values ('cron_key', replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''))
  on conflict (k) do nothing;

-- 2) Đăng ký nhận thông báo của từng điện thoại
create table if not exists public.push_subs (
  id bigint generated always as identity primary key,
  emp_id uuid not null references public.employees(id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  ua text default '',
  created_at timestamptz not null default now()
);
alter table public.push_subs enable row level security;
revoke all on public.push_subs from anon, authenticated;
grant select, delete on public.push_subs to authenticated;
drop policy if exists ps_read on public.push_subs;
create policy ps_read on public.push_subs for select to authenticated using (emp_id = public.me() or public.my_role() = 'admin');
drop policy if exists ps_del on public.push_subs;
create policy ps_del on public.push_subs for delete to authenticated using (emp_id = public.me() or public.my_role() = 'admin');

-- 3) App lấy khoá công khai để đăng ký
create or replace function public.push_public_key() returns text
language sql stable security definer set search_path = public as
$$ select v from push_keys where k = 'vapid_public' $$;

-- 4) App lưu / xoá đăng ký của điện thoại đang dùng
create or replace function public.push_save(p_endpoint text, p_p256dh text, p_auth text, p_ua text)
returns void language plpgsql security definer set search_path = public as $$
declare v_emp uuid := public.me();
begin
  if v_emp is null then raise exception 'Tài khoản không hợp lệ'; end if;
  if coalesce(p_endpoint,'') !~ '^https://' or coalesce(p_p256dh,'') = '' or coalesce(p_auth,'') = '' then
    raise exception 'Đăng ký thông báo không hợp lệ';
  end if;
  insert into push_subs(emp_id, endpoint, p256dh, auth, ua)
    values (v_emp, p_endpoint, p_p256dh, p_auth, left(coalesce(p_ua,''), 300))
    on conflict (endpoint) do update set emp_id = excluded.emp_id, p256dh = excluded.p256dh, auth = excluded.auth, ua = excluded.ua, created_at = now();
end $$;

create or replace function public.push_remove(p_endpoint text)
returns void language sql security definer set search_path = public as
$$ delete from push_subs where endpoint = p_endpoint and emp_id = public.me() $$;

revoke execute on function public.push_public_key(), public.push_save(text,text,text,text), public.push_remove(text) from public, anon;
grant execute on function public.push_public_key(), public.push_save(text,text,text,text), public.push_remove(text) to authenticated;

-- 5) Danh sách điện thoại cần nhắc (chỉ máy chủ gọi)
create or replace function public.push_targets(p_loai text, p_emp uuid default null)
returns table(id bigint, emp_id uuid, endpoint text, p256dh text, auth text)
language sql stable security definer set search_path = public as $$
  with d as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as today)
  select s.id, s.emp_id, s.endpoint, s.p256dh, s.auth
  from push_subs s join employees e on e.id = s.emp_id and e.active, d
  where case
    when p_loai = 'test' then s.emp_id = p_emp
    when extract(isodow from d.today) = 7 or exists (select 1 from holidays h where h.d = d.today) then false
    when exists (select 1 from requests r where r.emp_id = e.id and r.kind = 'leave' and r.status = 'approved'
                   and d.today between r.date_from and r.date_to and coalesce(r.part,'full') = 'full') then false
    when p_loai = 'in' then not exists (select 1 from attendance a where a.emp_id = e.id and a.work_date = d.today and a.check_in is not null)
    when p_loai = 'out' then exists (select 1 from attendance a where a.emp_id = e.id and a.work_date = d.today and a.check_in is not null and a.check_out is null)
    else false end
$$;
revoke execute on function public.push_targets(text, uuid) from public, anon, authenticated;
grant execute on function public.push_targets(text, uuid) to service_role;
grant all on public.push_keys, public.push_subs to service_role;

notify pgrst, 'reload schema';

-- Kiểm tra
select (select count(*) from push_keys where k = 'cron_key') as co_cron_key,
       (select count(*) from pg_proc where proname in ('push_public_key','push_save','push_remove','push_targets')) as so_ham;
