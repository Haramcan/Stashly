/* Wo ist was - Service Worker: macht die App offline nutzbar. Automatisch erzeugt von tools/build-sw.ps1 */
// Grundgeruest der App: klein, wird beim ersten Oeffnen komplett gespeichert. Danach startet die App ohne Internet.
const CACHE = 'wiw-e8d78eea39b9';
const ASSETS = [
  './',
  './css/app.css',
  './css/fonts.css',
  './css/splash.css',
  './css/vault.css',
  './fonts/BricolageGrotesque-600-800-latin-ext.woff2',
  './fonts/BricolageGrotesque-600-800-latin.woff2',
  './fonts/Figtree-400-700-latin-ext.woff2',
  './fonts/Figtree-400-700-latin.woff2',
  './fonts/IBMPlexMono-500-latin-ext.woff2',
  './fonts/IBMPlexMono-500-latin.woff2',
  './fonts/IBMPlexMono-600-latin-ext.woff2',
  './fonts/IBMPlexMono-600-latin.woff2',
  './icons/apple-touch-icon.png',
  './icons/favicon.png',
  './icons/icon-192.png',
  './icons/icon-512.png',
  './icons/icon-maskable-512.png',
  './index.html',
  './js/app.js',
  './js/db.js',
  './js/exporters.js',
  './js/labels-de.js',
  './js/lock.js',
  './js/recognize.js',
  './js/scanner.js',
  './js/search.js',
  './js/sound.js',
  './js/splash.js',
  './js/themes.js',
  './js/util.js',
  './js/vault-crypto.js',
  './js/vault-store.js',
  './js/vault-ui.js',
  './js/voice.js',
  './lib/jspdf.umd.min.js',
  './lib/jsQR.js',
  './lib/jszip.min.js',
  './lib/qrcode.js',
  './manifest.webmanifest'
];
// Bilderkennung: gross, wird danach einzeln im Hintergrund nachgeladen. Ein Abbruch kostet nicht das Grundgeruest,
// Fehlendes wird beim naechsten Start ergaenzt. Eigener Cache, damit App-Updates sie nicht neu laden muessen.
const XCACHE = 'wiw-x-ffb672f3406b';
const EXTRA = [
  './lib/tf.min.js',
  './model/group1-shard1of4',
  './model/group1-shard2of4',
  './model/group1-shard3of4',
  './model/group1-shard4of4',
  './model/model.json'
];

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE).then((c) => c.addAll(ASSETS)));
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k.startsWith('wiw-') && k !== CACHE && k !== XCACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

function cacheExtra() {
  return caches.open(XCACHE).then((c) => Promise.all(EXTRA.map((u) =>
    c.match(u).then((hit) => hit || fetch(u).then((r) => (r.ok ? c.put(u, r) : null)).catch(() => null)))));
}
function status() {
  return Promise.all([caches.open(CACHE).then((c) => c.keys()), caches.open(XCACHE).then((c) => c.keys())])
    .then(([a, b]) => ({ core: a.length >= ASSETS.length, extra: b.length, extraTotal: EXTRA.length, version: CACHE }));
}

self.addEventListener('message', (event) => {
  if (event.data === 'SKIP_WAITING') self.skipWaiting();
  else if (event.data === 'CACHE_EXTRA') event.waitUntil(cacheExtra());
  else if (event.data === 'STATUS' && event.ports && event.ports[0]) event.waitUntil(status().then((s) => event.ports[0].postMessage(s)));
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  if (req.mode === 'navigate') {
    event.respondWith(caches.match('./index.html').then((r) => r || fetch(req)));
    return;
  }
  event.respondWith(
    caches.match(req, { ignoreSearch: true }).then((hit) => hit || fetch(req).then((r) => {
      // Was online geladen wurde, auch fuer spaeter ohne Internet merken
      if (r.ok && r.type === 'basic') {
        const copy = r.clone(), extra = EXTRA.some((u) => new URL(u, self.location).pathname === url.pathname);
        caches.open(extra ? XCACHE : CACHE).then((c) => c.put(req, copy)).catch(() => {});
      }
      return r;
    }))
  );
});
