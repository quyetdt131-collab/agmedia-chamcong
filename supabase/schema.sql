-- AG MEDIA · Chấm công GPS & giao việc Affiliate
-- Chạy toàn bộ file này một lần trong Supabase → SQL Editor.
create extension if not exists pgcrypto;

-- ============ BẢNG ============
create table if not exists public.settings (
  id int primary key default 1 check (id = 1),
  lat double precision not null default 20.9838271,
  lng double precision not null default 105.7768483,
  radius int not null default 100,
  apply_target int not null default 10,
  video_target int not null default 3
);
insert into public.settings (id) values (1) on conflict do nothing;

create table if not exists public.employees (
  id uuid primary key default gen_random_uuid(),
  auth_id uuid unique references auth.users(id) on delete set null,
  full_name text not null,
  email text not null unique,
  phone text default '',
  role text not null default 'employee' check (role in ('employee','manager','admin')),
  team text default '',
  active boolean not null default true,
  device_id text,
  created_at timestamptz not null default now()
);

-- Mã kích hoạt: chỉ admin đọc được
create table if not exists public.activations (
  emp_id uuid primary key references public.employees(id) on delete cascade,
  code text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.attendance (
  id bigint generated always as identity primary key,
  emp_id uuid not null references public.employees(id) on delete cascade,
  work_date date not null,
  check_in timestamptz, check_out timestamptz,
  in_dist int, out_dist int, in_acc int, out_acc int,
  device_id text,
  unique (emp_id, work_date)
);

create table if not exists public.requests (
  id uuid primary key default gen_random_uuid(),
  emp_id uuid not null references public.employees(id) on delete cascade,
  kind text not null check (kind in ('leave','forgot','early')),
  leave_type text check (leave_type in ('paid','unpaid')),
  date_from date, date_to date,
  part text default 'full' check (part in ('full','am','pm')),
  forgot_date date,
  what text check (what in ('in','out','both')),
  t_in time, t_out time,
  reason text not null default '',
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  decided_by uuid references public.employees(id),
  decided_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.tasks (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  type text not null default 'Khác',
  emp_id uuid not null references public.employees(id) on delete cascade,
  deadline timestamptz not null,
  target int not null default 1,
  done int not null default 0,
  col text not null default 'todo' check (col in ('todo','doing','review','done')),
  prio text not null default 'Trung bình',
  created_by uuid references public.employees(id),
  created_at timestamptz not null default now()
);

create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  emp_id uuid not null references public.employees(id) on delete cascade,
  name text not null, plat text, niche text,
  comm numeric default 0,
  applied date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  approved_at date,
  link text default '',
  created_at timestamptz not null default now()
);

create table if not exists public.videos (
  id uuid primary key default gen_random_uuid(),
  emp_id uuid not null references public.employees(id) on delete cascade,
  vdate date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  ch text, link text default '', proj text default '',
  views int default 0, clicks int default 0, orders int default 0,
  created_at timestamptz not null default now()
);

-- ============ HÀM PHÂN QUYỀN ============
create or replace function public.me() returns uuid
language sql stable security definer set search_path = public as
$$ select id from employees where auth_id = auth.uid() and active $$;

create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as
$$ select role from employees where auth_id = auth.uid() and active $$;

create or replace function public.can_see(target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from employees m where m.auth_id = auth.uid() and m.active and m.role = 'admin')
      or exists (
        select 1 from employees m join employees t on t.id = target
        where m.auth_id = auth.uid() and m.active
          and ( m.id = t.id
             or (m.role = 'manager' and coalesce(m.team,'') <> '' and m.team = t.team) ))
$$;

create or replace function public.can_manage(target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.my_role() in ('admin','manager') and public.can_see(target)
$$;

-- ============ BẬT RLS ============
alter table public.settings    enable row level security;
alter table public.employees   enable row level security;
alter table public.activations enable row level security;
alter table public.attendance  enable row level security;
alter table public.requests    enable row level security;
alter table public.tasks       enable row level security;
alter table public.projects    enable row level security;
alter table public.videos      enable row level security;

drop policy if exists s_read on public.settings;
create policy s_read on public.settings for select to authenticated using (public.me() is not null);
drop policy if exists s_admin on public.settings;
create policy s_admin on public.settings for update to authenticated using (public.my_role() = 'admin') with check (public.my_role() = 'admin');

drop policy if exists e_read on public.employees;
create policy e_read on public.employees for select to authenticated using (public.can_see(id));
drop policy if exists e_admin_ins on public.employees;
create policy e_admin_ins on public.employees for insert to authenticated with check (public.my_role() = 'admin');
drop policy if exists e_admin_upd on public.employees;
create policy e_admin_upd on public.employees for update to authenticated using (public.my_role() = 'admin') with check (public.my_role() = 'admin');

drop policy if exists a_admin on public.activations;
create policy a_admin on public.activations for select to authenticated using (public.my_role() = 'admin');

drop policy if exists att_read on public.attendance;
create policy att_read on public.attendance for select to authenticated using (emp_id = public.me() or public.my_role() = 'admin'); -- chỉ Admin xem chấm công người khác (14/12/2026)

drop policy if exists r_read on public.requests;
create policy r_read on public.requests for select to authenticated using (public.can_see(emp_id));
drop policy if exists r_del on public.requests;
create policy r_del on public.requests for delete to authenticated using (emp_id = public.me() and status = 'pending');

drop policy if exists t_read on public.tasks;
create policy t_read on public.tasks for select to authenticated using (public.can_see(emp_id));
drop policy if exists t_ins on public.tasks;
create policy t_ins on public.tasks for insert to authenticated with check (public.can_manage(emp_id));
drop policy if exists t_upd on public.tasks;
create policy t_upd on public.tasks for update to authenticated using (public.can_see(emp_id)) with check (public.can_see(emp_id));
drop policy if exists t_del on public.tasks;
create policy t_del on public.tasks for delete to authenticated using (public.can_manage(emp_id));

drop policy if exists p_read on public.projects;
create policy p_read on public.projects for select to authenticated using (public.can_see(emp_id));
drop policy if exists p_ins on public.projects;
create policy p_ins on public.projects for insert to authenticated with check (emp_id = public.me() or public.can_manage(emp_id));
drop policy if exists p_upd on public.projects;
create policy p_upd on public.projects for update to authenticated using (public.can_see(emp_id)) with check (public.can_see(emp_id));
drop policy if exists p_del on public.projects;
create policy p_del on public.projects for delete to authenticated using (public.can_see(emp_id));

drop policy if exists v_read on public.videos;
create policy v_read on public.videos for select to authenticated using (public.can_see(emp_id));
drop policy if exists v_ins on public.videos;
create policy v_ins on public.videos for insert to authenticated with check (emp_id = public.me() or public.can_manage(emp_id));
drop policy if exists v_upd on public.videos;
create policy v_upd on public.videos for update to authenticated using (public.can_see(emp_id)) with check (public.can_see(emp_id));
drop policy if exists v_del on public.videos;
create policy v_del on public.videos for delete to authenticated using (public.can_see(emp_id));

-- Nhân viên chỉ được sửa tiến độ / cột của việc; không tự chuyển "Chờ duyệt" → "Hoàn thành"
create or replace function public.guard_task() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() in ('admin','manager') then return new; end if;
  if new.title is distinct from old.title or new.emp_id is distinct from old.emp_id
     or new.deadline is distinct from old.deadline or new.target is distinct from old.target
     or new.prio is distinct from old.prio or new.type is distinct from old.type then
    raise exception 'Nhân viên chỉ được cập nhật tiến độ công việc';
  end if;
  if new.col = 'done' and old.col <> 'done' then
    raise exception 'Chỉ quản lý mới duyệt hoàn thành';
  end if;
  return new;
end $$;
drop trigger if exists trg_guard_task on public.tasks;
create trigger trg_guard_task before update on public.tasks for each row execute function public.guard_task();

-- ============ KÍCH HOẠT TÀI KHOẢN ============
-- Đăng ký chỉ thành công khi email + mã kích hoạt khớp với nhân viên Admin đã tạo.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_emp uuid;
begin
  select e.id into v_emp from employees e join activations a on a.emp_id = e.id
   where lower(e.email) = lower(new.email) and e.active and e.auth_id is null
     and a.code = upper(coalesce(new.raw_user_meta_data->>'code',''));
  if v_emp is null then
    raise exception 'ACTIVATION_INVALID';
  end if;
  update employees set auth_id = new.id where id = v_emp;
  delete from activations where emp_id = v_emp;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

-- Admin tạo / làm lại mã kích hoạt (nếu đã có tài khoản thì xoá đăng nhập cũ, giữ nguyên dữ liệu)
create or replace function public.admin_new_code(p_emp uuid) returns text
language plpgsql security definer set search_path = public, auth as $$
declare v_code text; v_auth uuid;
begin
  if public.my_role() <> 'admin' then raise exception 'Chỉ Admin được tạo mã kích hoạt'; end if;
  select auth_id into v_auth from employees where id = p_emp;
  if v_auth is not null then
    if v_auth = auth.uid() then raise exception 'Không thể đặt lại tài khoản của chính bạn'; end if;
    update employees set auth_id = null, device_id = null where id = p_emp;
    delete from auth.users where id = v_auth;
  end if;
  v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
  insert into activations(emp_id, code) values (p_emp, v_code)
    on conflict (emp_id) do update set code = excluded.code, created_at = now();
  return v_code;
end $$;

create or replace function public.admin_reset_device(p_emp uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() <> 'admin' then raise exception 'Chỉ Admin được đặt lại thiết bị'; end if;
  update employees set device_id = null where id = p_emp;
end $$;

-- ============ CHẤM CÔNG (giờ và khoảng cách tính trên máy chủ) ============
create or replace function public.punch(p_kind text, p_lat double precision, p_lng double precision, p_acc double precision, p_device text)
returns attendance
language plpgsql security definer set search_path = public as $$
declare
  v_emp employees; s settings; v_local timestamp; v_date date; v_dist int; r attendance;
begin
  select * into v_emp from employees where auth_id = auth.uid() and active;
  if v_emp.id is null then raise exception 'Tài khoản không hợp lệ hoặc đã bị khoá'; end if;
  if coalesce(p_device,'') = '' then raise exception 'Thiếu mã thiết bị'; end if;
  if v_emp.device_id is null then
    update employees set device_id = p_device where id = v_emp.id;
  elsif v_emp.device_id <> p_device then
    raise exception 'Thiết bị này chưa được đăng ký cho tài khoản của bạn. Hãy chấm công trên điện thoại đã đăng ký hoặc nhờ Admin đặt lại thiết bị.';
  end if;
  v_local := now() at time zone 'Asia/Ho_Chi_Minh';
  v_date := v_local::date;
  if extract(isodow from v_local) = 7 then raise exception 'Chủ nhật không có ca làm'; end if;
  select * into s from settings where id = 1;
  v_dist := round(2 * 6371000 * asin(sqrt(
      power(sin(radians(p_lat - s.lat) / 2), 2) +
      cos(radians(s.lat)) * cos(radians(p_lat)) * power(sin(radians(p_lng - s.lng) / 2), 2))));
  if v_dist > s.radius then
    raise exception 'Bạn đang cách văn phòng % m, ngoài bán kính % m', v_dist, s.radius;
  end if;
  select * into r from attendance where emp_id = v_emp.id and work_date = v_date;
  if p_kind = 'in' then
    if r.check_in is not null then raise exception 'Hôm nay bạn đã check-in rồi'; end if;
    insert into attendance(emp_id, work_date, check_in, in_dist, in_acc, device_id)
      values (v_emp.id, v_date, now(), v_dist, round(p_acc), p_device)
      on conflict (emp_id, work_date) do update set check_in = now(), in_dist = v_dist, in_acc = round(p_acc)
      returning * into r;
  elsif p_kind = 'out' then
    if r.check_in is null then raise exception 'Chưa check-in. Nếu quên, hãy làm đơn quên chấm công'; end if;
    update attendance set check_out = now(), out_dist = v_dist, out_acc = round(p_acc)
      where id = r.id returning * into r;
  else
    raise exception 'Loại chấm công không hợp lệ';
  end if;
  return r;
end $$;

-- ============ ĐƠN TỪ (kiểm tra hạn mức trên máy chủ) ============
create or replace function public.leave_days(p_from date, p_to date, p_part text, p_month date)
returns numeric language sql immutable as $$
  select coalesce(sum(case when p_from = p_to and p_part <> 'full' then 0.5 else 1 end), 0)
  from generate_series(p_from, p_to, interval '1 day') g(d)
  where extract(isodow from g.d) <> 7
    and date_trunc('month', g.d) = date_trunc('month', p_month)
$$;

create or replace function public.submit_leave(p_type text, p_from date, p_to date, p_part text, p_reason text)
returns requests language plpgsql security definer set search_path = public as $$
declare v_emp uuid := public.me(); m date; v_used numeric; v_need numeric; r requests;
begin
  if v_emp is null then raise exception 'Tài khoản không hợp lệ'; end if;
  if p_to < p_from then raise exception 'Ngày kết thúc phải sau ngày bắt đầu'; end if;
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Hãy ghi lý do'; end if;
  if p_from <> p_to then p_part := 'full'; end if;
  if public.leave_days(p_from, p_to, p_part, p_from) + public.leave_days(p_from, p_to, p_part, p_to) = 0 then
    raise exception 'Khoảng đã chọn không có ngày làm việc';
  end if;
  if p_type = 'paid' then
    for m in select distinct date_trunc('month', d)::date from generate_series(p_from, p_to, interval '1 day') d loop
      v_need := public.leave_days(p_from, p_to, p_part, m);
      select coalesce(sum(public.leave_days(date_from, date_to, part, m)), 0) into v_used
        from requests where emp_id = v_emp and kind = 'leave' and leave_type = 'paid' and status <> 'rejected';
      if v_used + v_need > 2 then
        raise exception 'Tháng % chỉ còn % ngày phép có công, đơn này cần %. Hãy chuyển phần vượt sang nghỉ không lương.',
          extract(month from m), greatest(0, 2 - v_used), v_need;
      end if;
    end loop;
  end if;
  insert into requests(emp_id, kind, leave_type, date_from, date_to, part, reason)
    values (v_emp, 'leave', p_type, p_from, p_to, p_part, trim(p_reason)) returning * into r;
  return r;
end $$;

create or replace function public.submit_forgot(p_date date, p_what text, p_in time, p_out time, p_reason text)
returns requests language plpgsql security definer set search_path = public as $$
declare v_emp uuid := public.me(); v_n int; r requests;
begin
  if v_emp is null then raise exception 'Tài khoản không hợp lệ'; end if;
  if p_date > (now() at time zone 'Asia/Ho_Chi_Minh')::date then raise exception 'Không làm đơn cho ngày trong tương lai'; end if;
  if extract(isodow from p_date) = 7 then raise exception 'Ngày này là Chủ nhật, không có ca làm'; end if;
  if trim(coalesce(p_reason,'')) = '' then raise exception 'Hãy ghi lý do'; end if;
  if (p_what <> 'out' and p_in is null) or (p_what <> 'in' and p_out is null) then raise exception 'Hãy điền giờ thực tế'; end if;
  if exists (select 1 from requests where emp_id = v_emp and kind = 'forgot' and forgot_date = p_date and status <> 'rejected') then
    raise exception 'Ngày này đã có đơn quên chấm công';
  end if;
  select count(*) into v_n from requests where emp_id = v_emp and kind = 'forgot' and status <> 'rejected'
    and date_trunc('month', forgot_date) = date_trunc('month', p_date);
  if v_n >= 5 then raise exception 'Tháng này đã dùng hết 5 lần quên chấm công. Ngày này tính thiếu công, hãy báo quản lý.'; end if;
  insert into requests(emp_id, kind, forgot_date, what, t_in, t_out, reason)
    values (v_emp, 'forgot', p_date, p_what,
            case when p_what <> 'out' then p_in end, case when p_what <> 'in' then p_out end, trim(p_reason))
    returning * into r;
  return r;
end $$;

create or replace function public.decide_request(p_id uuid, p_status text) returns requests
language plpgsql security definer set search_path = public as $$
declare r requests;
begin
  select * into r from requests where id = p_id;
  if r.id is null then raise exception 'Không tìm thấy đơn'; end if;
  if not public.can_manage(r.emp_id) then raise exception 'Bạn không có quyền duyệt đơn này'; end if;
  if r.emp_id = public.me() and public.my_role() <> 'admin' then raise exception 'Không tự duyệt đơn của mình'; end if;
  if p_status not in ('approved','rejected') then raise exception 'Trạng thái không hợp lệ'; end if;
  update requests set status = p_status, decided_by = public.me(), decided_at = now() where id = p_id returning * into r;
  return r;
end $$;

-- Quyền truy cập bảng qua API (RLS ở trên quyết định từng dòng)
grant usage on schema public to anon, authenticated;
grant select, update on public.settings to authenticated;
grant select, insert, update on public.employees to authenticated;
grant select on public.activations to authenticated;
grant select on public.attendance to authenticated;
grant select, delete on public.requests to authenticated;
grant select, insert, update, delete on public.tasks, public.projects, public.videos to authenticated;
grant execute on function public.me(), public.my_role(), public.can_see(uuid), public.can_manage(uuid) to authenticated;

-- Quyền gọi hàm
revoke execute on function public.admin_new_code(uuid) from public, anon;
revoke execute on function public.admin_reset_device(uuid) from public, anon;
revoke execute on function public.punch(text,double precision,double precision,double precision,text) from public, anon;
revoke execute on function public.submit_leave(text,date,date,text,text) from public, anon;
revoke execute on function public.submit_forgot(date,text,time,time,text) from public, anon;
revoke execute on function public.decide_request(uuid,text) from public, anon;
grant execute on function public.admin_new_code(uuid), public.admin_reset_device(uuid),
  public.punch(text,double precision,double precision,double precision,text),
  public.submit_leave(text,date,date,text,text), public.submit_forgot(date,text,time,time,text),
  public.decide_request(uuid,text) to authenticated;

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

-- ====== Ngày nghỉ lễ, Tết (thêm 11/12/2026) ======
create table if not exists public.holidays (
  d date primary key,
  name text not null,
  created_at timestamptz not null default now()
);
alter table public.holidays enable row level security;
drop policy if exists h_read on public.holidays;
create policy h_read on public.holidays for select to authenticated using (public.me() is not null);
drop policy if exists h_ins on public.holidays;
create policy h_ins on public.holidays for insert to authenticated with check (public.my_role() = 'admin');
drop policy if exists h_upd on public.holidays;
create policy h_upd on public.holidays for update to authenticated using (public.my_role() = 'admin') with check (public.my_role() = 'admin');
drop policy if exists h_del on public.holidays;
create policy h_del on public.holidays for delete to authenticated using (public.my_role() = 'admin');
grant select, insert, update, delete on public.holidays to authenticated;

-- Lịch 2027 (Bộ luật Lao động + luật sửa đổi hiệu lực 1/3/2027; Tết theo phương án 1 của TB 11483/TB-BNV).
-- Công ty nghỉ Chủ nhật: lễ trùng Chủ nhật được nghỉ bù vào ngày làm việc kế tiếp.
insert into public.holidays(d, name) values
 ('2027-01-01','Tết Dương lịch'),
 ('2027-02-05','Tết Nguyên đán (29 Tết)'),
 ('2027-02-06','Tết Nguyên đán (Mùng 1)'),
 ('2027-02-07','Tết Nguyên đán (Mùng 2)'),
 ('2027-02-08','Tết Nguyên đán (Mùng 3)'),
 ('2027-02-09','Tết Nguyên đán (Mùng 4)'),
 ('2027-02-10','Nghỉ bù Tết (Mùng 2 trùng Chủ nhật)'),
 ('2027-04-16','Giỗ Tổ Hùng Vương (10/3 Âm lịch)'),
 ('2027-04-30','Ngày Chiến thắng 30/4'),
 ('2027-05-01','Quốc tế Lao động 1/5'),
 ('2027-07-27','Ngày Thương binh, liệt sĩ 27/7'),
 ('2027-09-02','Quốc khánh 2/9'),
 ('2027-09-03','Quốc khánh (ngày liền kề)'),
 ('2027-11-24','Ngày Văn hóa Việt Nam 24/11')
on conflict (d) do nothing;

-- Ngày phép không tính ngày Chủ nhật và ngày lễ
create or replace function public.leave_days(p_from date, p_to date, p_part text, p_month date)
returns numeric language sql stable set search_path = public as $$
  select coalesce(sum(case when p_from = p_to and p_part <> 'full' then 0.5 else 1 end), 0)
  from generate_series(p_from, p_to, interval '1 day') g(d)
  where extract(isodow from g.d) <> 7
    and not exists (select 1 from public.holidays h where h.d = g.d::date)
    and date_trunc('month', g.d) = date_trunc('month', p_month)
$$;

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
