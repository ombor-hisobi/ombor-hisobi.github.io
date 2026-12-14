-- Ombor hisobi: Supabase bazasi.
-- Supabase → SQL Editor → New query → shu faylni to'liq joylab, "Run" bosing.
-- Qayta ishga tushirish xavfsiz (bor narsalarni buzmaydi).

-- Mahsulotlar
create table if not exists public.items (
  id       text primary key,
  name     text not null,
  unit     text not null default 'dona',
  min      numeric not null default 0,
  cat      text default 'Boshqa',
  pack     text default '',
  size     numeric default 0,
  photo    text default '',
  thumb    text default '',
  created  timestamptz default now()
);

-- Kirim / chiqim harakatlari
create table if not exists public.moves (
  id       text primary key,
  item     text not null references public.items(id) on delete cascade,
  type     text not null check (type in ('in','out')),
  qty      numeric not null,
  price    numeric default 0,
  eq       numeric,
  eu       text,
  ep       numeric,
  date     date not null default current_date,
  note     text default '',
  ts       timestamptz default now(),
  by_user  text default (auth.jwt() ->> 'email')
);
create index if not exists moves_item_idx on public.moves(item);
create index if not exists moves_date_idx on public.moves(date);

-- Telegram bot holati (faqat bot o'qiydi/yozadi)
create table if not exists public.bot_state (
  key   text primary key,
  value jsonb
);

-- Xavfsizlik: faqat tizimga kirgan xodimlar ko'radi va yozadi
alter table public.items     enable row level security;
alter table public.moves     enable row level security;
alter table public.bot_state enable row level security;

drop policy if exists "xodimlar items" on public.items;
create policy "xodimlar items" on public.items
  for all to authenticated using (true) with check (true);

drop policy if exists "xodimlar moves" on public.moves;
create policy "xodimlar moves" on public.moves
  for all to authenticated using (true) with check (true);
-- bot_state uchun siyosat yo'q: unga faqat maxfiy (service_role) kalit kira oladi.

grant select, insert, update, delete on public.items, public.moves to authenticated;
revoke all on public.items, public.moves, public.bot_state from anon;
grant all on public.items, public.moves, public.bot_state to service_role;

-- Jonli yangilanish (bir xodim kiritsa, boshqasida darhol ko'rinadi)
do $$ begin
  alter publication supabase_realtime add table public.items;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.moves;
exception when duplicate_object then null; end $$;

-- Mahsulot rasmlari
insert into storage.buckets (id, name, public)
values ('photos', 'photos', true)
on conflict (id) do nothing;

drop policy if exists "xodimlar rasm yuklaydi" on storage.objects;
create policy "xodimlar rasm yuklaydi" on storage.objects
  for insert to authenticated with check (bucket_id = 'photos');

drop policy if exists "xodimlar rasm o'chiradi" on storage.objects;
create policy "xodimlar rasm o'chiradi" on storage.objects
  for delete to authenticated using (bucket_id = 'photos');

-- Rasmlar: yuklashda o'qish va yangilash ham kerak bo'ladi
drop policy if exists "xodimlar rasm koradi" on storage.objects;
create policy "xodimlar rasm koradi" on storage.objects for select to authenticated using (bucket_id='photos');
drop policy if exists "xodimlar rasm yangilaydi" on storage.objects;
create policy "xodimlar rasm yangilaydi" on storage.objects for update to authenticated using (bucket_id='photos') with check (bucket_id='photos');
