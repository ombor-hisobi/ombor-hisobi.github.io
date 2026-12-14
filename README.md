# Doʻkon hisobi

Qishloq xo'jaligi ombori uchun kirim-chiqim, qoldiq va narx hisobi. Xodimlar login-parol bilan kiradi. Kam qolgan mahsulotlar va kunlik hisobot Telegramga yuboriladi.

- **Sayt:** GitHub Pages (`index.html`)
- **Baza, login, rasmlar:** Supabase (`supabase.sql`)
- **Telegram hisobot:** GitHub Actions (`.github/workflows/telegram.yml`, `bot/ombor_bot.py`)
  - har kuni 07:00 (Toshkent) — kunlik hisobot
  - 09:00, 12:00, 15:00, 18:00 — yangi kam qolgan mahsulotlar

## Sozlash

1. **Supabase** → New project → SQL Editor → `supabase.sql` ni ishga tushiring.
2. Supabase → Authentication → Sign In / Providers → Email: **"Allow new users to sign up" ni o'chiring** (begona ro'yxatdan o'tmasin).
3. Supabase → Authentication → Users → **Add user → Create new user** — har bir xodim uchun:
   - Email: `LOGIN@ombor.local` (masalan login `972888845` bo'lsa → `972888845@ombor.local`)
   - Password: xodimning paroli
   - "Auto Confirm User" belgilangan bo'lsin.
   Xodim saytda faqat `LOGIN` va parolni yozadi.
4. Supabase → Project Settings → API: `Project URL` va `anon public` kalitni `index.html` boshidagi `SUPABASE_URL` / `SUPABASE_KEY` ga yozing.
5. GitHub → repo → Settings → Pages → Source: *Deploy from a branch*, `main` / `(root)`.
6. GitHub → repo → Settings → Secrets and variables → Actions:
   - **Secrets**: `TELEGRAM_TOKEN` (bot tokeni), `SUPABASE_SERVICE_KEY` (Supabase → API Keys → `service_role`, maxfiy!)
   - **Variables**: `TELEGRAM_CHAT_ID` (hisobot boradigan chat), `SUPABASE_URL` (Project URL)
7. GitHub → Actions → *Telegram hisobot* → Run workflow → `test`.

Eslatma: GitHub 60 kun davomida repoda hech qanday o'zgarish bo'lmasa, rejalashtirilgan ishlarni to'xtatadi — Actions sahifasida qayta yoqish kifoya.

## Kam qolganda darhol Telegram xabari

`telegram_trigger.sql` bazaga trigger qo'shadi: chiqim saqlanib, mahsulot qoldig'i
«Nechta qolganda xabar bersin» chegarasiga tushishi bilan Telegramga darhol xabar ketadi
(har bir mahsulot uchun bir marta; to'ldirilib, yana kamaysa — qayta).
Token Supabase **Vault**'da `telegram_token` nomi bilan saqlanadi (kodda yo'q).
