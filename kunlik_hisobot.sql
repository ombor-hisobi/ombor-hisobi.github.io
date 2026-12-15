-- Har kuni 07:00 (Toshkent) Telegram hisoboti: bazaning o'zi yuboradi (pg_cron + pg_net).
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

create or replace function public.ombor_tg_report() returns text
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Tashkent')::date; y text; o text; t text; n int; k record; v_cost numeric; r record;
begin
  y := (d-1)::text;
  o := '📦 DOʻKON HISOBOTI'||chr(10)||'Sana: '||to_char(d,'DD.MM.YYYY')||chr(10);
  select count(*), string_agg('• '||name||' — '||ombor_f(lft)||' '||unit||ombor_p(pack,size,lft)||' (min '||ombor_f(mn)||')', chr(10) order by lower(name))
    into n, t from ombor_stat where low;
  if n>0 then o := o||chr(10)||'⚠️ KAM QOLGAN ('||n||'):'||chr(10)||t||chr(10); end if;
  select string_agg('• '||s.name||': '||concat_ws(', ',
           case when a.i>0 then 'kirim +'||ombor_f(a.i)||' '||s.unit||' ('||ombor_s(a.s)||')' end,
           case when a.o>0 then 'chiqim −'||ombor_f(a.o)||' '||s.unit end), chr(10) order by lower(s.name))
    into t from ombor_stat s join (select item, sum(qty) filter (where type='in') i, sum(qty) filter (where type<>'in') o,
           sum(qty*coalesce(price,0)) filter (where type='in') s from moves where date::text=y group by item) a on a.item=s.id;
  o := o||chr(10)||'🔄 KECHAGI HARAKATLAR ('||to_char(d-1,'DD.MM.YYYY')||'):'||chr(10)||coalesce(t,'Harakat bo''lmagan')||chr(10)
    ||'Kirim summasi: '||ombor_s((select sum(qty*coalesce(price,0)) from moves where date::text=y and type='in'))||chr(10);
  select count(*) filter (where b) cnt, sum(total) filter (where b) sold, sum(greatest(total-paid,0)) filter (where b) debt,
         sum(paid) filter (where not b) coll, sum(paid) filter (where pt='naqd') naqd, sum(paid) filter (where pt='karta') karta,
         sum(paid) filter (where pt='otkazma') otk into k
    from (select coalesce(total,0)::numeric total, coalesce(paid,0)::numeric paid, coalesce(jsonb_array_length(nullif(lines,'null'::jsonb)),0)>0 b,
            case when pay in ('karta','otkazma') then pay else 'naqd' end pt from sales where date::text=y) q;
  select coalesce(sum(coalesce((l->>'cost')::numeric, (l->>'eq')::numeric*(case when coalesce(s.pack,'')<>'' and l->>'eu'=s.pack then coalesce(nullif(s.size,0),1) else 1 end)*s.av)),0)
    into v_cost from sales x cross join lateral jsonb_array_elements(coalesce(nullif(x.lines,'null'::jsonb),'[]'::jsonb)) l
    left join ombor_stat s on s.id=l->>'item' where x.date::text=y;
  o := o||chr(10)||'💰 KECHAGI KASSA:'||chr(10)||'Sotuv: '||ombor_s(k.sold)||' · '||k.cnt||' ta chek'||chr(10)
    ||'Sof foyda: '||ombor_s(coalesce(k.sold,0)-v_cost)||chr(10)
    ||'Naqd: '||ombor_s(k.naqd)||' · Karta: '||ombor_s(k.karta)||' · O''tkazma: '||ombor_s(k.otk)||chr(10);
  if k.debt>0.5 then o := o||'Qarzga berildi: '||ombor_s(k.debt)||chr(10); end if;
  if k.coll>0.5 then o := o||'Qarzdan undirildi: '||ombor_s(k.coll)||chr(10); end if;
  o := o||chr(10)||'📋 QOLDIQLAR:'||chr(10);
  for r in select cat, sum(val) v, string_agg('• '||name||': '||ombor_f(lft)||' '||unit||ombor_p(pack,size,lft)||' — '||ombor_s(val), chr(10) order by lower(name)) tx
           from ombor_stat group by cat order by cat='Boshqa', cat loop
    o := o||chr(10)||'▫️ '||r.cat||' — '||ombor_s(r.v)||chr(10)||r.tx||chr(10);
  end loop;
  return o||chr(10)||'💰 Ombordagi tovar qiymati: '||ombor_s((select sum(val) from ombor_stat));
end $$;

-- Kuniga bir marta yuboradi; uzun hisobotni qatorlar bo'yicha bo'ladi (Telegram chegarasi 4096 belgi)
create or replace function public.ombor_tg_daily() returns text
language plpgsql security definer set search_path = public as $$
declare d text := (now() at time zone 'Asia/Tashkent')::date::text; ln text; buf text := ''; parts int := 0;
begin
  perform pg_advisory_xact_lock(770700);
  if exists (select 1 from bot_state where key='daily_sent' and value=to_jsonb(d)) then return 'bugun yuborilgan'; end if;
  foreach ln in array string_to_array(ombor_tg_report(), chr(10)) loop
    if length(buf)+length(ln)>3700 then perform ombor_tg_send(buf); parts := parts+1; buf := ''; end if;
    buf := buf||ln||chr(10);
  end loop;
  perform ombor_tg_send(buf);
  insert into bot_state(key,value) values ('daily_sent',to_jsonb(d)) on conflict (key) do update set value=excluded.value;
  return 'yuborildi, qism: '||(parts+1);
end $$;
revoke all on function public.ombor_tg_report() from public, anon, authenticated;
revoke all on function public.ombor_tg_daily() from public, anon, authenticated;

-- 02:00 UTC = 07:00 Toshkent. 07:10 dagisi zaxira: 07:00 da yuborilgan bo'lsa, hech narsa qilmaydi.
select cron.schedule('ombor-kunlik-hisobot', '0,10 2 * * *', 'select public.ombor_tg_daily()');
