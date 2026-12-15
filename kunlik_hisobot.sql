-- Telegram hisobotlari (Toshkent vaqti), bazaning o'zi yuboradi (pg_cron + pg_net):
--   07:00 tugagan va kam qolgan tovarlar; 21:00 bugungi kassa.
-- Oldin telegram_trigger.sql bajarilgan bo'lishi kerak (ombor_tg_send va Vault'dagi token).
create extension if not exists pg_cron;

create or replace function public.ombor_f(n numeric) returns text language sql immutable as
$$ select rtrim(replace(to_char(round(coalesce(n,0),2),'FM999,999,999,999,990.99'),',',' '),'.') $$;
create or replace function public.ombor_s(n numeric) returns text language sql immutable as
$$ select replace(to_char(round(coalesce(n,0)),'FM999,999,999,999,990'),',',' ') || ' so''m' $$;
create or replace function public.ombor_p(pack text, size numeric, q numeric) returns text language sql immutable as
$$ select case when coalesce(pack,'')<>'' and coalesce(size,0)>0 then ' ('||ombor_f(q/size)||' '||pack||')' else '' end $$;

create or replace view public.ombor_stat with (security_invoker = true) as
select i.id, i.name, i.unit, i.pack, i.size::numeric as size, coalesce(i.min,0)::numeric as mn,
       coalesce(nullif(trim(i.cat),''),'Boshqa') as cat, t.lft, t.av, greatest(t.lft,0)*t.av as val, t.lft <= coalesce(i.min,0) as low
from items i cross join lateral (
  select coalesce(sum(case when m.type='in' then m.qty else -m.qty end),0)::numeric as lft,
         coalesce(sum(m.qty*coalesce(m.price,0)) filter (where m.type='in') / nullif(sum(m.qty) filter (where m.type='in'),0),0)::numeric as av
  from moves m where m.item=i.id) t;
revoke all on public.ombor_stat from public, anon, authenticated;

-- 07:00: nima tugagan, nima kam qolgan
create or replace function public.ombor_tg_morning() returns text
language plpgsql security definer set search_path = public as $$
declare o text; t text; n int; c int;
begin
  o := '📦 OMBOR HOLATI'||chr(10)||'Sana: '||to_char(now() at time zone 'Asia/Tashkent','DD.MM.YYYY')||chr(10);
  select count(*), string_agg('• '||name, chr(10) order by lower(name)) into n, t from ombor_stat where lft<=0;
  if n>0 then o := o||chr(10)||'❌ TUGAGAN ('||n||'):'||chr(10)||t||chr(10); end if;
  select count(*), string_agg('• '||name||' — '||ombor_f(lft)||' '||unit||ombor_p(pack,size,lft)||' (chegara '||ombor_f(mn)||')', chr(10) order by lower(name))
    into c, t from ombor_stat where low and lft>0;
  if c>0 then o := o||chr(10)||'⚠️ KAM QOLGAN ('||c||'):'||chr(10)||t||chr(10); end if;
  if n+c=0 then o := o||chr(10)||'✅ Tugagan yoki kam qolgan tovar yo''q'||chr(10); end if;
  return o;
end $$;

-- 21:00: bugungi kassa
create or replace function public.ombor_tg_evening() returns text
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Tashkent')::date; y text; o text; t text; k record; v_cost numeric; v_exp numeric; v_sup numeric; v_in numeric; late record;
begin
  y := d::text;
  select count(*) filter (where b and not ret) cnt, -sum(total) filter (where ret) ret, sum(total) filter (where b) sold, sum(greatest(total-paid,0)) filter (where b) debt,
         sum(paid) filter (where not b) coll, sum(case when pays is not null then coalesce((pays->>'naqd')::numeric,0) when pt='naqd' then paid else 0 end) naqd,
         sum(case when pays is not null then coalesce((pays->>'karta')::numeric,0) when pt='karta' then paid else 0 end) karta,
         sum(case when pays is not null then coalesce((pays->>'otkazma')::numeric,0) when pt='otkazma' then paid else 0 end) otk, sum(paid) jami into k
    from (select coalesce(total,0)::numeric total, coalesce(paid,0)::numeric paid, coalesce(jsonb_array_length(nullif(lines,'null'::jsonb)),0)>0 b,
            case when pay in ('karta','otkazma') then pay else 'naqd' end pt, pays, coalesce(kind,'sale')='return' ret from sales where date::text=y) q;
  select sum(amount) into v_exp from expenses where date::text=y;
  select sum(amount) into v_sup from supplier_ops where date::text=y and type='pay';
  select coalesce(sum(coalesce((l->>'cost')::numeric, (l->>'eq')::numeric*(case when coalesce(s.pack,'')<>'' and l->>'eu'=s.pack then coalesce(nullif(s.size,0),1) else 1 end)*s.av)),0)
    into v_cost from sales x cross join lateral jsonb_array_elements(coalesce(nullif(x.lines,'null'::jsonb),'[]'::jsonb)) l
    left join ombor_stat s on s.id=l->>'item' where x.date::text=y;
  o := '💰 BUGUNGI KASSA'||chr(10)||'Sana: '||to_char(d,'DD.MM.YYYY')||chr(10)||chr(10)
    ||'Sotuv: '||ombor_s(k.sold)||' · '||k.cnt||' ta chek'||chr(10)
    ||case when k.ret>0.5 then 'Shundan qaytarildi: '||ombor_s(k.ret)||chr(10) else '' end
    ||'Savdo foydasi: '||ombor_s(coalesce(k.sold,0)-v_cost)||chr(10)
    ||case when v_exp>0 then 'Xarajatlar: '||ombor_s(v_exp)||chr(10)||'Haqiqiy foyda: '||ombor_s(coalesce(k.sold,0)-v_cost-v_exp)||chr(10) else '' end||chr(10)
    ||'💵 Naqd: '||ombor_s(k.naqd)||chr(10)||'💳 Karta: '||ombor_s(k.karta)||chr(10)||'🏦 O''tkazma: '||ombor_s(k.otk)||chr(10)
    ||'Jami pul tushdi: '||ombor_s(k.jami)||chr(10);
  if v_sup>0 then o := o||'Yetkazib beruvchilarga to''landi: '||ombor_s(v_sup)||chr(10); end if;
  if k.debt>0.5 then o := o||'Qarzga berildi: '||ombor_s(k.debt)||chr(10); end if;
  if k.coll>0.5 then o := o||'Qarzdan undirildi: '||ombor_s(k.coll)||chr(10); end if;
  select string_agg('• '||s.name||': '||ombor_f(a.q)||' '||s.unit||ombor_p(s.pack,s.size,a.q), chr(10) order by a.v desc nulls last) into t
    from (select item, sum(qty) q, sum(qty*coalesce(price,0)) v from moves where date::text=y and type<>'in' group by item having sum(qty)>0) a join ombor_stat s on s.id=a.item;
  if t is not null then o := o||chr(10)||'📤 OMBORDAN CHIQDI:'||chr(10)||t||chr(10); end if;
  select sum(qty*coalesce(price,0)) into v_in from moves where date::text=y and type='in';
  if v_in>0 then o := o||chr(10)||'📥 Kirim qilindi: '||ombor_s(v_in)||chr(10); end if;
  -- kecha 21:00 dagi hisobotdan keyin qilingan sotuvlar yo'qolib ketmasin
  select count(*) c, sum(total) s into late from sales where date::text=(d-1)::text
    and ts::timestamptz > ((d-1)+time '21:00') at time zone 'Asia/Tashkent' and coalesce(total,0)>0;
  if late.c>0 then o := o||chr(10)||'ℹ️ Kecha 21:00 dan keyin yana '||late.c||' ta chek: '||ombor_s(late.s)||chr(10); end if;
  return o;
end $$;

-- Har turdagi hisobot kuniga bir marta ketadi; uzuni qatorlar bo'yicha bo'linadi (Telegram chegarasi 4096 belgi)
create or replace function public.ombor_tg_once(kind text) returns text
language plpgsql security definer set search_path = public as $$
declare d text := (now() at time zone 'Asia/Tashkent')::date::text; kk text := 'sent_'||kind; ln text; buf text := '';
begin
  perform pg_advisory_xact_lock(770700);
  if exists (select 1 from bot_state where key=kk and value=to_jsonb(d)) then return 'bugun yuborilgan'; end if;
  foreach ln in array string_to_array(case kind when 'morning' then ombor_tg_morning() when 'evening' then ombor_tg_evening() end, chr(10)) loop
    if length(buf)+length(ln)>3700 then perform ombor_tg_send(buf); buf := ''; end if;
    buf := buf||ln||chr(10);
  end loop;
  if trim(buf)='' then return 'bo''sh'; end if;
  perform ombor_tg_send(buf);
  insert into bot_state(key,value) values (kk,to_jsonb(d)) on conflict (key) do update set value=excluded.value;
  return 'yuborildi';
end $$;
revoke all on function public.ombor_tg_morning() from public, anon, authenticated;
revoke all on function public.ombor_tg_evening() from public, anon, authenticated;
revoke all on function public.ombor_tg_once(text) from public, anon, authenticated;

-- eski yagona hisobot o'rniga ikkitasi
select cron.unschedule(jobid) from cron.job where jobname='ombor-kunlik-hisobot';
drop function if exists public.ombor_tg_daily();
drop function if exists public.ombor_tg_report();

-- pg_cron UTC bo'yicha: 02:00 = 07:00, 16:00 = 21:00 Toshkent. 10 daqiqadan keyingisi zaxira.
select cron.schedule('ombor-ertalab', '0,10 2 * * *', $c$select public.ombor_tg_once('morning')$c$);
select cron.schedule('ombor-kechqurun', '0,10 16 * * *', $c$select public.ombor_tg_once('evening')$c$);
