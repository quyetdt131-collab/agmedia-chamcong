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
select count(*) as holidays_2027 from public.holidays where d between '2027-01-01' and '2027-12-31';
