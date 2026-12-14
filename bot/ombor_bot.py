"""Ombor hisobi (Supabase) -> Telegram. GitHub Actions ishga tushiradi.

  python bot/ombor_bot.py daily   # kunlik to'liq hisobot
  python bot/ombor_bot.py alert   # faqat yangi "kam qoldi" xabarlari
  python bot/ombor_bot.py test    # sinov xabari

Kerakli muhit o'zgaruvchilari (GitHub → Settings → Secrets and variables → Actions):
  TELEGRAM_TOKEN, TELEGRAM_CHAT_ID, SUPABASE_URL, SUPABASE_SERVICE_KEY
"""
import json, sys, os, datetime, urllib.request, urllib.parse

TOKEN = os.environ["TELEGRAM_TOKEN"].strip()
CHAT = os.environ["TELEGRAM_CHAT_ID"].strip()
SB_URL = os.environ.get("SUPABASE_URL", "").strip().rstrip("/")
SB_KEY = os.environ.get("SUPABASE_SERVICE_KEY", "").strip()
TZ = datetime.timezone(datetime.timedelta(hours=5))  # Toshkent vaqti
HEADERS = {"apikey": SB_KEY, "Content-Type": "application/json",
           "Prefer": "resolution=merge-duplicates,return=minimal"}
if SB_KEY.startswith("eyJ"):  # eski (legacy) JWT kalit; yangi sb_secret_ kalitga faqat apikey kerak
    HEADERS["Authorization"] = f"Bearer {SB_KEY}"
print("Kalit turi:", "legacy service_role" if SB_KEY.startswith("eyJ") else
      "sb_secret" if SB_KEY.startswith("sb_secret_") else
      "sb_publishable (NOTO'G'RI)" if SB_KEY.startswith("sb_publishable_") else "noma'lum", "| uzunligi:", len(SB_KEY))
if SB_KEY.startswith("eyJ"):
    try:
        import base64
        p = SB_KEY.split(".")[1]
        print("JWT role:", json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4))).get("role"))
    except Exception:
        print("JWT o'qilmadi (kalit noto'liq nusxalangan bo'lishi mumkin)")


def today():
    return datetime.datetime.now(TZ).date()


def sb(path, method="GET", body=None):
    req = urllib.request.Request(
        f"{SB_URL}/rest/v1/{path}", method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as r:
        raw = r.read()
        return json.loads(raw) if raw else None


def fetch_all(table):
    out, a = [], 0
    while True:
        rows = sb(f"{table}?select=*&order=id&offset={a}&limit=1000")
        out += rows
        if len(rows) < 1000:
            return out
        a += 1000


def send(text):
    for i in range(0, len(text), 4000):
        body = urllib.parse.urlencode({"chat_id": CHAT, "text": text[i:i + 4000]}).encode()
        r = urllib.request.urlopen(f"https://api.telegram.org/bot{TOKEN}/sendMessage", body, timeout=30)
        res = json.load(r)
        if not res.get("ok"):
            raise SystemExit("Telegram xato: " + json.dumps(res, ensure_ascii=False))
    print("YUBORILDI")




CATS = ["Sement va quruq aralashmalar", "Qum, shag'al, sheben", "G'isht va bloklar", "Armatura va metall", "Yog'och va fanera", "Tom yopish materiallari", "Gipsokarton va profillar", "Bo'yoq va gruntovka", "Issiqlik va suv izolyatsiyasi", "Kafel, plitka, pol qoplamalari", "Elektr materiallari", "Santexnika: quvurlar", "Santexnika: fitinglar va kranlar", "Santexnika jihozlari", "Mahkamlagichlar (shurup, mix, dyubel)", "Germetik, ko'pik, yelim", "Asbob-uskunalar", "Boshqa"]


def cat(it):
    return str(it.get("cat") or "").strip() or "Boshqa"


def num(x):
    try:
        return float(x or 0)
    except (TypeError, ValueError):
        return 0.0


def fmt(n):
    n = round(num(n), 2)
    s = f"{n:,.2f}".rstrip("0").rstrip(".")
    return s.replace(",", " ")


def som(n):
    return f"{round(num(n)):,}".replace(",", " ") + " so'm"


def packs(it, q):
    size = num(it.get("size"))
    return f" ({fmt(q / size)} {it['pack']})" if it.get("pack") and size > 0 else ""


def stats(items, moves):
    S = {it["id"]: {"it": it, "in": 0.0, "out": 0.0, "sum": 0.0} for it in items}
    for m in moves:
        s = S.get(m.get("item"))
        if not s:
            continue
        q = num(m.get("qty"))
        if m.get("type") == "in":
            s["in"] += q
            s["sum"] += q * num(m.get("price"))
        else:
            s["out"] += q
    for s in S.values():
        s["left"] = s["in"] - s["out"]
        s["avg"] = s["sum"] / s["in"] if s["in"] else 0
        s["val"] = max(s["left"], 0) * s["avg"]
        s["low"] = s["left"] <= num(s["it"].get("min"))
    return sorted(S.values(), key=lambda s: (not s["low"], str(s["it"].get("name", "")).lower()))


def daily(items, moves):
    yday = (today() - datetime.timedelta(days=1)).isoformat()
    today_s = today().isoformat()
    S = stats(items, moves)
    per, sin, sout = {}, 0.0, 0.0
    for m in moves:
        if (m.get("date") or "") != yday:
            continue
        p = per.setdefault(m.get("item"), {"i": 0.0, "o": 0.0, "s": 0.0})
        q, pr = num(m.get("qty")), num(m.get("price"))
        if m.get("type") == "in":
            p["i"] += q; p["s"] += q * pr; sin += q * pr
        else:
            p["o"] += q; sout += q * pr
    L = ["📦 OMBOR HISOBOTI", "Sana: " + ".".join(reversed(today_s.split("-"))), ""]
    lows = [s for s in S if s["low"]]
    if lows:
        L.append(f"⚠️ KAM QOLGAN ({len(lows)}):")
        for s in lows:
            it = s["it"]
            L.append(f"• {it['name']} — {fmt(s['left'])} {it['unit']}{packs(it, s['left'])} (min {fmt(it.get('min'))})")
        L.append("")
    L.append("🔄 KECHAGI HARAKATLAR (" + ".".join(reversed(yday.split("-"))) + "):")
    act = [s for s in S if s["it"]["id"] in per]
    if not act:
        L.append("Harakat bo'lmagan")
    for s in act:
        p, it = per[s["it"]["id"]], s["it"]
        a = []
        if p["i"]:
            a.append(f"kirim +{fmt(p['i'])} {it['unit']} ({som(p['s'])})")
        if p["o"]:
            a.append(f"chiqim −{fmt(p['o'])} {it['unit']}")
        L.append(f"• {it['name']}: " + ", ".join(a))
    L.append("Kirim summasi: " + som(sin) + (" · Sotuv summasi: " + som(sout) if sout else ""))
    L += ["", "📋 QOLDIQLAR:"]
    if not S:
        L.append("Mahsulot hali kiritilmagan")
    cats = list(CATS) + sorted({cat(s["it"]) for s in S} - set(CATS))
    for c in cats:
        g = [s for s in S if cat(s["it"]) == c]
        if not g:
            continue
        L += ["", f"▫️ {c} — {som(sum(s['val'] for s in g))}"]
        for s in g:
            it = s["it"]
            L.append(f"• {it['name']}: {fmt(s['left'])} {it['unit']}{packs(it, s['left'])} — {som(s['val'])}")
    L += ["", "💰 Ombordagi tovar qiymati: " + som(sum(s["val"] for s in S))]
    send("\n".join(L))


def alert(items, moves):
    S = stats(items, moves)
    rows = sb("bot_state?select=value&key=eq.alerted")
    done = set(rows[0]["value"] or []) if rows else set()
    lows = [s for s in S if s["low"]]
    fresh = [s for s in lows if s["it"]["id"] not in done]
    if fresh:
        L = ["⚠️ OMBORDA KAM QOLDI:"]
        for s in fresh:
            it = s["it"]
            L.append(f"• {it['name']} — {fmt(s['left'])} {it['unit']}{packs(it, s['left'])} (min {fmt(it.get('min'))})")
        send("\n".join(L))
    else:
        print("YANGI KAM QOLGAN YO'Q")
    sb("bot_state", "POST", {"key": "alerted", "value": [s["it"]["id"] for s in lows]})


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    if mode == "test":
        send("✅ Ombor hisobot boti GitHub orqali ulandi. Har kuni ertalab 07:00 da hisobot va kam qolgan mahsulotlar haqida xabar keladi.")
    elif mode in ("daily", "alert"):
        items, moves = fetch_all("items"), fetch_all("moves")
        (daily if mode == "daily" else alert)(items, moves)
    else:
        print(__doc__)
