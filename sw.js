// Ombor hisobi — ilova (PWA) uchun xizmat skripti.
// Sahifa internetdan yangisi olinadi; internet bo'lmasa yoki juda sekin bo'lsa oxirgi saqlangan nusxa ochiladi.
// Baza (Supabase) so'rovlari bu yerda saqlanmaydi: sotuv navbati ilovaning o'zida (IndexedDB) turadi.
const C = 'ombor-v15';
const SHELL = ['./', 'index.html', 'logo-256.jpg', 'favicon.png', 'icon-192.png', 'manifest.webmanifest'];
// Kutubxonalar (versiyasi qotirilgan, o'zgarmaydi): avval saqlangan nusxasi ishlatiladi
const LIB = 'https://cdn.jsdelivr.net/npm/';
const LIBS = [LIB + '@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js', LIB + 'html5-qrcode@2.3.8/html5-qrcode.min.js'];
const getLib = async u => {
  const m = await caches.match(u); if (m) return m;
  const r = await fetch(u, { mode: 'cors', credentials: 'omit' });
  if (r.ok) { const cp = r.clone(); (await caches.open(C)).put(u, cp); }
  return r;
};
self.addEventListener('install', e => {
  e.waitUntil(caches.open(C).then(c => c.addAll(SHELL)).then(() => getLib(LIBS[0])).then(() => getLib(LIBS[1]).catch(() => {})).then(() => caches.open(C)).then(async c => {
    // eski versiyadan topilgan kutubxona yangi xotiraga ham ko'chiriladi
    for (const u of LIBS) if (!await c.match(u)) { const m = await caches.match(u); if (m) await c.put(u, m); }
  }).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith('ombor-') && k !== C).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET') return;
  if (LIBS.includes(u.href)) { e.respondWith(getLib(u.href)); return; }
  if (u.origin !== location.origin) return;
  const saved = () => caches.match(e.request, { ignoreSearch: true }).then(m => m || (e.request.mode === 'navigate' ? caches.match('index.html') : undefined));
  const net = fetch(e.request).then(r => {
    if (r.ok) { const cp = r.clone(); e.waitUntil(caches.open(C).then(c => c.put(e.request, cp))); }
    return r;
  });
  const slow = new Promise(ok => setTimeout(ok, 4000)).then(saved).then(m => m || net);
  e.respondWith(Promise.race([net, slow]).catch(() => saved().then(m => m || Response.error())));
});
