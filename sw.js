// Ombor hisobi — ilova (PWA) uchun xizmat skripti.
// Sahifa har doim internetdan yangisi olinadi; internet bo'lmasa oxirgi saqlangan nusxa ochiladi.
// Baza (Supabase) so'rovlari bu yerda saqlanmaydi.
const C = 'ombor-v12';
const SHELL = ['./', 'index.html', 'logo-256.jpg', 'favicon.png', 'icon-192.png', 'manifest.webmanifest'];
self.addEventListener('install', e => { e.waitUntil(caches.open(C).then(c => c.addAll(SHELL)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== C).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin) return;
  e.respondWith(fetch(e.request).then(r => {
    if (r.ok) { const cp = r.clone(); caches.open(C).then(c => c.put(e.request, cp)); }
    return r;
  }).catch(() => caches.match(e.request).then(m => m || caches.match('index.html'))));
});
