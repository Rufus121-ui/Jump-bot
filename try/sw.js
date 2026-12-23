/* Jump Bot's keeper: the part that makes the web version an app (since 1.22.0, at the owner's request: "on web it should be an app").
 * It keeps a copy of the app on the device, so it opens at once and also without internet, and it looks on the site for a new version.
 * It only ever sees this site's own addresses. Prices come straight from Kraken and never pass here, and it knows nothing about you.
 * The page itself (index.html) is the whole app; web/build-web.js writes the build into the line below, so every release brings a new keeper.
 * Tests: tests/sw.test.js (its rules) and tests/e2e-app.js (in a browser). */
'use strict';

const BUILD = '1.30.0 1300 b1053bf4416c';                          // the version and the page's fingerprint; read by nobody, it makes each release's keeper a new file
const STORE = 'jump-bot-app';
const PAGE = new URL('./', self.location).href;   // https://jump-bot.pages.dev/try/
const INFO = new URL('../version.json', self.location).href;
const PARTS = ['manifest.webmanifest', 'icon-180.png', 'icon-192.png'].map((name) => new URL(name, self.location).href);
const WAIT_MS = 4000;                             // opened in a browser: how long the site may take before the kept copy is shown instead
const LOOK_MS = 5 * 60000;                        // the site is asked which version is out at most this often (a tap on "Look now" asks at once)

/* Which Jump Bot a page is, or null for any other page (a hotel's sign-in page also answers "OK"). */
function versionOf(html) {
  const found = /<meta name="jumpbot-version" content="(\d{1,3}\.\d{1,3}\.\d{1,3}) (\d{1,6})">/.exec(html);
  return found ? { version: found[1], code: Number(found[2]) } : null;
}

const store = () => caches.open(STORE);
const keptPage = async () => (await store()).match(PAGE, { ignoreVary: true });

/* Keeps a page, if it really is Jump Bot. Resolves with its version, or null. */
async function keep(reply) {
  if (!reply.ok || reply.redirected) return null;
  const copy = reply.clone();
  const own = versionOf(await reply.text());
  if (own) await (await store()).put(PAGE, copy);
  return own;
}

/* Is there a newer version? The site's small version file says so, and only then the new page is fetched and kept, ready for the next
 * start. Resolves with the version that is kept now, and what is new in it. */
let last = null;
async function look(now = false) {
  if (!now && last && Date.now() - last.at < LOOK_MS) return last.said;
  const reply = await fetch(INFO, { cache: 'no-store', credentials: 'omit' });
  if (!reply.ok) throw new Error('The site answered ' + reply.status);
  const info = await reply.json();
  const kept = await keptPage();
  let have = kept ? versionOf(await kept.text()) : null;
  if (Number.isSafeInteger(info.versionCode) && (!have || info.versionCode > have.code)) {
    have = await keep(await fetch(PAGE, { cache: 'no-store', credentials: 'omit' })) || have;
  }
  if (!have) throw new Error('No Jump Bot there');
  const said = { ...have, note: info.versionCode === have.code && typeof info.new === 'string' ? info.new : '' };
  last = { at: Date.now(), said };
  return said;
}

/* The app is being opened. From the Home Screen ("?app", see the manifest): the kept copy, at once, and a look for a newer one behind it.
 * In a browser: the site's own page, or the kept copy when there is no internet or the site takes too long. */
async function open(event, network) {
  const kept = await keptPage();
  if (!kept) return network();
  if (new URL(event.request.url).searchParams.has('app')) return kept;
  const slow = new Promise((resolve) => setTimeout(() => resolve(kept), WAIT_MS));
  const site = network().then((reply) => (reply.ok || reply.type === 'opaqueredirect' ? reply : kept));
  return Promise.race([site, slow]).catch(() => kept);
}

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const own = await keep(await fetch(PAGE, { cache: 'no-cache', credentials: 'omit' }));
    if (!own) throw new Error('That was not Jump Bot');            // tried again the next time it opens; until then nothing changes
    await (await store()).addAll(PARTS.map((url) => new Request(url, { cache: 'no-cache' })));
    await self.skipWaiting();                                      // the app is one file, so a new keeper never mixes old and new parts
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const name of await caches.keys()) if (name.startsWith('jump-bot') && name !== STORE) await caches.delete(name);
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const { request } = event;
  const url = new URL(request.url);
  if (request.method !== 'GET' || url.origin !== self.location.origin) return;      // Kraken's prices go their own way
  const plain = url.origin + url.pathname;
  if (request.mode === 'navigate' && plain === PAGE) {
    if (url.searchParams.has('app')) event.waitUntil(look().catch(() => null));     // also when the kept page itself is broken: the next start gets the new one
    let asked = null;
    const network = () => {
      if (!asked) {
        asked = fetch(request);
        const kept = asked.then((reply) => keep(reply.clone())).catch(() => null);      // copied before the page reads it
        try { event.waitUntil(kept); } catch (e) { /* the browser no longer waits for it; the page opens all the same */ }
      }
      return asked;
    };
    event.respondWith(open(event, network));
  } else if (PARTS.includes(plain)) {
    event.respondWith(store().then((s) => s.match(plain, { ignoreVary: true })).then((kept) => kept || fetch(request)));
  }
});

/* The app asks: which version is kept, ready to start? ({ ask: 'version', now: true } for a tap on "Look now".) */
self.addEventListener('message', (event) => {
  const port = event.ports && event.ports[0];
  if (!port || !event.data || event.data.ask !== 'version') return;
  event.waitUntil(look(event.data.now === true).then((said) => port.postMessage({ said }), () => port.postMessage({ said: null })));
});
