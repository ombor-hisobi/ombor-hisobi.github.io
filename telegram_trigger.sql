-- Ombor: mahsulot kam qolishi bilan Telegramga DARHOL xabar yuborish.
-- Telegram tokeni Supabase Vault'da "telegram_token" nomi bilan saqlanadi (kodda yo'q).
create extension if not exists pg_net;

create or replace function public.ombor_tg_send(msg text)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare tok text;
begin
  select decrypted_secret into tok from vault.decrypted_secrets where name = 'telegram_token' limit 1;
  if tok is null or tok = '' then raise notice 'telegram_token Vault''da yo''q'; return; end if;
  perform net.http_post(
    url := 'https://api.telegram.org/bot' || trim(tok) || '/sendMessage',
    body := jsonb_build_object('chat_id', '5199861250', 'text', msg),
    headers := '{"Content-Type":"application/json"}'::jsonb);
end $$;

create or replace function public.ombor_tg_check(p_item text)
returns void language plpgsql security definer set search_path = public as $$
declare it record; v_left numeric; v_low boolean; done jsonb; was boolean; v_txt text;
begin
  select * into it from items where id = p_item;
  if not found then return; end if;
  select coalesce(sum(case when type = 'in' then qty else -qty end), 0) into v_left from moves where item = p_item;
  v_low := v_left <= coalesce(it.min, 0);
  select value into done from bot_state where key = 'alerted';
  done := coalesce(done, '[]'::jsonb);
  was := done ? p_item;
  if v_low and not was then
    v_txt := case when v_left <= 0 then '❌ TUGADI: ' else '⚠️ KAM QOLDI: ' end
      || it.name || chr(10)
      || 'Qoldi: ' || trim_scale(greatest(v_left, 0))::text || ' ' || it.unit
      || case when coalesce(it.pack, '') <> '' and coalesce(it.size, 0) > 0
              then ' (' || trim_scale(round(greatest(v_left, 0) / it.size, 2))::text || ' ' || it.pack || ')' else '' end
      || chr(10) || 'Xabar chegarasi: ' || trim_scale(coalesce(it.min, 0))::text || ' ' || it.unit;
    perform ombor_tg_send(v_txt);
    insert into bot_state(key, value) values ('alerted', done || to_jsonb(p_item))
      on conflict (key) do update set value = excluded.value;
  elsif not v_low and was then
    insert into bot_state(key, value) values ('alerted', done - p_item)
      on conflict (key) do update set value = excluded.value;
  end if;
end $$;

create or replace function public.ombor_tg_trigger()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'moves' then
    if tg_op = 'DELETE' then perform ombor_tg_check(old.item); else perform ombor_tg_check(new.item); end if;
    if tg_op = 'UPDATE' and old.item <> new.item then perform ombor_tg_check(old.item); end if;
  else
    perform ombor_tg_check(new.id);
  end if;
  return null;
end $$;

drop trigger if exists ombor_tg_moves on moves;
create trigger ombor_tg_moves after insert or update or delete on moves
  for each row execute function ombor_tg_trigger();
drop trigger if exists ombor_tg_items on items;
create trigger ombor_tg_items after update of min on items
  for each row execute function ombor_tg_trigger();

-- Bu funksiyalarni saytdan to'g'ridan-to'g'ri chaqirib bo'lmasin
revoke all on function public.ombor_tg_send(text) from public, anon, authenticated;
revoke all on function public.ombor_tg_check(text) from public, anon, authenticated;
revoke all on function public.ombor_tg_trigger() from public, anon, authenticated;

select 'TAYYOR' as natija;
