/**
 * [web port] The service worker that lets the game run from a static host such
 * as GitHub Pages, where there is no serve.py:
 *
 * - Cross-origin isolation: GitHub Pages can't send COOP/COEP, which
 *   SharedArrayBuffer (the engine's threads) needs. Every response that
 *   passes through here gets them, so the page is isolated after one reload.
 * - The player's own files: the page hands over the disc image and Title
 *   Update 8 the player picked (File objects, read from their disk, never
 *   uploaded anywhere), and /iso/gta4.iso and /iso/tu8 are answered from them,
 *   with byte ranges, as serve.py answers them from disk. If the browser stopped
 *   this worker in between, it asks the page for them again.
 * - The site's folder: the engine asks for /app0, /prompts, /iso and /host from
 *   the origin's root; on a project site (user.github.io/<repo>/) they're under
 *   the repository's folder, so they're sent there.
 * - /host (the install folder on the serving computer): there is none, so an
 *   empty folder, and the browser's free space.
 *
 * Under serve.py none of this is needed; nothing breaks if it runs anyway:
 * without picked files /iso/* goes to the server as before.
 */

const files = new Map();  // '/iso/gta4.iso' | '/iso/tu8' -> File
const ROOTED = ['/app0/', '/prompts/', '/iso/', '/host/', '/upload/'];

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));

self.addEventListener('message', e => {
  const data = e.data || {};
  if (data.type === 'gta4-files') {
    if (data.iso) files.set('/iso/gta4.iso', data.iso);
    if (data.tu8) files.set('/iso/tu8', data.tu8);
    if (e.ports[0]) e.ports[0].postMessage({ ok: true });
  }
});

// The page's folder ("/" under serve.py, "/<repo>/" on a project site).
const base = () => new URL(self.registration.scope).pathname;

// The picked files, asked again from the page when this worker was restarted.
async function picked(path) {
  if (files.has(path)) return files.get(path);
  const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  await Promise.all(windows.map(client => new Promise(resolve => {
    const channel = new MessageChannel();
    const timer = setTimeout(resolve, 3000);
    channel.port1.onmessage = e => {
      clearTimeout(timer);
      const data = e.data || {};
      if (data.iso) files.set('/iso/gta4.iso', data.iso);
      if (data.tu8) files.set('/iso/tu8', data.tu8);
      resolve();
    };
    client.postMessage({ type: 'gta4-need-files' }, [channel.port2]);
  })));
  return files.get(path);
}

function isolated(headers) {
  headers.set('Cross-Origin-Opener-Policy', 'same-origin');
  headers.set('Cross-Origin-Embedder-Policy', 'require-corp');
  headers.set('Cross-Origin-Resource-Policy', 'same-origin');
  return headers;
}

function text(body, status = 200) {
  return new Response(body, {
    status,
    headers: isolated(new Headers({ 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' })),
  });
}

// A file the player picked, whole or one byte range of it (as serve.py does).
function fromFile(file, request) {
  const size = file.size;
  const headers = isolated(new Headers({
    'Content-Type': 'application/octet-stream', 'Accept-Ranges': 'bytes', 'Cache-Control': 'no-store',
  }));
  const range = /^bytes=(\d*)-(\d*)$/.exec(request.headers.get('Range') || '');
  if (!range || (!range[1] && !range[2])) {
    headers.set('Content-Length', String(size));
    return new Response(request.method === 'HEAD' ? null : file, { status: 200, headers });
  }
  let start, end;
  if (range[1]) {
    start = +range[1];
    end = range[2] ? Math.min(+range[2], size - 1) : size - 1;
  } else {
    start = Math.max(0, size - +range[2]);
    end = size - 1;
  }
  if (start > end || start >= size) {
    headers.set('Content-Range', `bytes */${size}`);
    return new Response(null, { status: 416, headers });
  }
  headers.set('Content-Range', `bytes ${start}-${end}/${size}`);
  headers.set('Content-Length', String(end - start + 1));
  return new Response(request.method === 'HEAD' ? null : file.slice(start, end + 1), { status: 206, headers });
}

async function passOn(request) {
  const response = await fetch(request);
  // (opaque and error responses can't be rebuilt; a cross-origin one isn't ours to isolate)
  if (response.status === 0 || response.type === 'opaque') return response;
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers: isolated(new Headers(response.headers)),
  });
}

async function handle(event) {
  const request = event.request;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return fetch(request);

  // /app0/..., /iso/... asked from the origin's root: the site's own folder's.
  const folder = base();
  let path = url.pathname;
  if (folder !== '/' && ROOTED.some(p => path.startsWith(p) || path + '/' === p)) {
    url.pathname = folder + path.slice(1);
  }
  if (folder !== '/' && path.startsWith(folder)) path = '/' + path.slice(folder.length);

  if (path === '/iso/gta4.iso' || path === '/iso/tu8') {
    const file = await picked(path);
    if (file) return fromFile(file, request);
  }

  const routed = url.href === request.url ? request : new Request(url.href, request);
  if (path.startsWith('/host/')) {
    // (serve.py answers these; a static host has a 404 for them)
    const response = await passOn(routed).catch(() => null);
    if (response && response.ok) return response;
    if (path === '/host/info') return text('install\tthe files you picked/\n');
    if (path === '/host/list/install') return text('\n');
    if (path === '/host/free') {
      const { quota = 0, usage = 0 } = navigator.storage && navigator.storage.estimate
        ? await navigator.storage.estimate() : {};
      return text(`${Math.max(0, quota - usage)}\n`);
    }
    return text('not here', 404);
  }
  return passOn(routed);
}

self.addEventListener('fetch', event => {
  // (Chrome: a cache-mode request a service worker can't make itself)
  if (event.request.cache === 'only-if-cached' && event.request.mode !== 'same-origin') return;
  event.respondWith(handle(event).catch(e => text('service worker: ' + (e && e.message || e), 502)));
});
