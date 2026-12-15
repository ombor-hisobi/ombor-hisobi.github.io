-- Qaytarish, aralash to'lov, xarajatlar, yetkazib beruvchilar, shtrix-kod, internetsiz sotuv.
-- Faqat qo'shadi: mavjud chek, tovar va qarzlarga tegmaydi. Qayta ishga tushirish xavfsiz.
alter table public.items add column if not exists code text default '';
alter table public.sales add column if not exists pays jsonb;                 -- aralash to'lov: {"naqd":..,"karta":..,"otkazma":..}
alter table public.sales add column if not exists kind text default 'sale';   -- 'sale' yoki 'return'
alter table public.sales add column if not exists ref text;                   -- qaytarishda: asl chek id si
create index if not exists sales_ref_idx on public.sales(ref);

create table if not exists public.expenses (
  id text primary key, date date not null default current_date, ts timestamptz default now(),
  cat text not null default 'Boshqa', amount numeric not null check (amount > 0), pay text default 'naqd',
  note text default '', by_user text default (auth.jwt() ->> 'email'));
create table if not exists public.suppliers (
  id text primary key, name text not null, phone text default '', created timestamptz default now());
-- type: 'goods' = tovar oldik (qarzimiz oshadi), 'pay' = to'ladik (qarzimiz kamayadi)
create table if not exists public.supplier_ops (
  id text primary key, supplier text not null references public.suppliers(id) on delete restrict,
  type text not null check (type in ('goods','pay')), amount numeric not null check (amount > 0), pay text default 'naqd',
  date date not null default current_date, ts timestamptz default now(), note text default '',
  move text references public.moves(id) on delete cascade, by_user text default (auth.jwt() ->> 'email'));

do $$ declare t text; begin
  foreach t in array array['expenses','suppliers','supplier_ops'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "xodimlar" on public.%I', t);
    execute format('create policy "xodimlar" on public.%I for all to authenticated using (true) with check (true)', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    begin execute format('alter publication supabase_realtime add table public.%I', t); exception when others then null; end;
  end loop;
end $$;

-- Chek va uning ombor harakatlari birga yoziladi. Bir chek qayta yuborilsa, ikkinchi marta yozilmaydi.
create or replace function public.ombor_sotuv(s jsonb, m jsonb) returns bigint
language plpgsql security invoker set search_path = public as $$
declare n bigint; v_ref text := s->>'ref'; v_ret boolean := coalesce(s->>'kind','sale') = 'return';
begin
  insert into sales(id, date, ts, customer, phone, lines, total, paid, pay, pays, note, kind, ref, by_user)
  values (s->>'id', (s->>'date')::date, coalesce((s->>'ts')::timestamptz, now()), coalesce(s->>'customer',''), coalesce(s->>'phone',''),
    coalesce(s->'lines','[]'::jsonb), coalesce((s->>'total')::numeric,0), coalesce((s->>'paid')::numeric,0), coalesce(s->>'pay','naqd'),
    nullif(s->'pays','null'::jsonb), coalesce(s->>'note',''), coalesce(s->>'kind','sale'), v_ref, coalesce(s->>'by_user', auth.jwt() ->> 'email'))
  on conflict (id) do nothing returning no into n;
  if n is null then select no into n from sales where id = s->>'id'; return n; end if;
  if v_ret then
    perform 1 from sales where id = v_ref for update;
    if not found then raise exception 'Asl chek topilmadi'; end if;
    if exists (
      select 1 from (select (l->>'li')::int li, -sum((l->>'eq')::numeric) q from sales r, jsonb_array_elements(r.lines) l where r.ref = v_ref and r.kind = 'return' group by 1) a
      join sales o on o.id = v_ref where a.q > coalesce((o.lines->a.li->>'eq')::numeric, 0) + 0.000001)
    then raise exception 'Bu mahsulot allaqachon qaytarilgan'; end if;
  end if;
  insert into moves(id, item, type, qty, price, eq, eu, ep, date, ts, note, sale, by_user)
  select e->>'id', e->>'item', 'out', (e->>'qty')::numeric, coalesce((e->>'price')::numeric,0), (e->>'eq')::numeric, e->>'eu', (e->>'ep')::numeric,
    (s->>'date')::date, coalesce((s->>'ts')::timestamptz, now()),
    case when v_ret then 'Qaytarish №' else 'Chek №' end || n || case when coalesce(s->>'customer','') <> '' then ' · ' || (s->>'customer') else '' end,
    s->>'id', coalesce(s->>'by_user', auth.jwt() ->> 'email')
  from jsonb_array_elements(coalesce(m,'[]'::jsonb)) e;
  return n;
end $$;
revoke all on function public.ombor_sotuv(jsonb, jsonb) from public, anon;
grant execute on function public.ombor_sotuv(jsonb, jsonb) to authenticated;
