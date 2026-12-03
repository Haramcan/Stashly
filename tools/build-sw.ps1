# Erzeugt sw.js mit der Liste aller Dateien fuer den Offline-Betrieb.
# Nach jeder Aenderung an der App ausfuehren, dann bekommen installierte Apps das Update.
# Aufruf: powershell -ExecutionPolicy Bypass -File tools\build-sw.ps1
$root = Split-Path $PSScriptRoot -Parent
$skip = @('tools', '.claude')
$files = Get-ChildItem $root -Recurse -File | Where-Object {
  $rel = $_.FullName.Substring($root.Length + 1)
  $top = $rel.Split('\')[0]
  ($skip -notcontains $top) -and ($rel -ne 'sw.js') -and ($rel -notlike '*.md') -and ($rel -notlike '*.txt')
} | ForEach-Object { $_.FullName.Substring($root.Length + 1).Replace('\', '/') } | Sort-Object

# Grundgeruest und Bilderkennung (gross) getrennt: das Grundgeruest ist schnell gespeichert, die Bilderkennung laedt einzeln nach
$extra = @($files | Where-Object { $_ -like 'model/*' -or $_ -eq 'lib/tf.min.js' })
$core = @($files | Where-Object { $extra -notcontains $_ })

# Version aus dem Inhalt der Dateien, damit sich der Cache nur bei echten Aenderungen erneuert
function Get-Version($list) {
  $sha = [System.Security.Cryptography.SHA256]::Create()
  $ms = New-Object System.IO.MemoryStream
  foreach ($f in $list) { $b = [System.IO.File]::ReadAllBytes((Join-Path $root $f)); $ms.Write($b, 0, $b.Length) }
  return (($sha.ComputeHash($ms.ToArray()) | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 12)
}
$version = 'wiw-' + (Get-Version $core)
$xversion = 'wiw-x-' + (Get-Version $extra)
$coreList = ($core | ForEach-Object { "  './$_'" }) -join ",`n"
$extraList = ($extra | ForEach-Object { "  './$_'" }) -join ",`n"
$sw = @"
/* Wo ist was - Service Worker: macht die App offline nutzbar. Automatisch erzeugt von tools/build-sw.ps1 */
// Grundgeruest der App: klein, wird beim ersten Oeffnen komplett gespeichert. Danach startet die App ohne Internet.
const CACHE = '$version';
const ASSETS = [
  './',
$coreList
];
// Bilderkennung: gross, wird danach einzeln im Hintergrund nachgeladen. Ein Abbruch kostet nicht das Grundgeruest,
// Fehlendes wird beim naechsten Start ergaenzt. Eigener Cache, damit App-Updates sie nicht neu laden muessen.
const XCACHE = '$xversion';
const EXTRA = [
$extraList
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
"@
[System.IO.File]::WriteAllText((Join-Path $root 'sw.js'), $sw + "`n", (New-Object System.Text.UTF8Encoding $false))
"sw.js geschrieben: $($core.Count) Dateien Grundgeruest, $($extra.Count) Bilderkennung, Version $version"
