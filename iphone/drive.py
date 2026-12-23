# The same live pages in the same virtual iPhone, asked through Safari's own driver: numbers instead of pictures.
#   python3 drive.py <folder> <phone> <iOS version>
import base64
import json
import subprocess
import sys
import time
import urllib.error
import urllib.request

OUT, PHONE, IOS = sys.argv[1:4]
AT = 'http://127.0.0.1:4723'
SITE = 'https://jump-bot.pages.dev/'


def call(method, path, body=None, wait=180):
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(AT + path, data=data, method=method, headers={'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(request, timeout=wait) as answer:
            return json.load(answer)['value']
    except urllib.error.HTTPError as error:
        raise RuntimeError(path.rsplit('/', 1)[-1] + ': ' + error.read().decode()[:400])


def say(name, value):
    print(name + ': ' + (value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)), flush=True)


driver = subprocess.Popen(['safaridriver', '-p', '4723'])
time.sleep(3)
session = None


def js(script, *args):
    return call('POST', '/session/%s/execute/sync' % session, {'script': script, 'args': list(args)})


def go(address):
    call('POST', '/session/%s/url' % session, {'url': address})


def click(selector):
    js('document.querySelector(arguments[0]).scrollIntoView({ block: "center" })', selector)      # not under the app's own bar
    time.sleep(0.4)
    element = call('POST', '/session/%s/element' % session, {'using': 'css selector', 'value': selector})
    call('POST', '/session/%s/element/%s/click' % (session, list(element.values())[0]), {})


def until(script, seconds):
    end = time.time() + seconds
    while time.time() < end:
        try:
            value = js('return (' + script + ')')
            if value:
                return value
        except RuntimeError:
            pass
        time.sleep(0.5)
    return None


def shot(name):
    with open('%s/%s.png' % (OUT, name), 'wb') as file:
        file.write(base64.b64decode(call('GET', '/session/%s/screenshot' % session)))


WIDE = '''
const w = document.documentElement.clientWidth, out = [];
for (const n of document.body.querySelectorAll('*')) {
  const r = n.getBoundingClientRect();
  if (r.width && r.height && (r.right > w + 1 || r.left < -1) && getComputedStyle(n).position !== 'fixed' && !n.closest('svg, canvas, .promo, [hidden]')) out.push(n.tagName.toLowerCase() + (n.id ? '#' + n.id : '') + '.' + String(n.className).split(' ')[0] + ' ' + Math.round(r.left) + '..' + Math.round(r.right));
}
return { sideways: document.documentElement.scrollWidth - w, out: out.slice(0, 8) };
'''
CSS = '''
const text = [...document.querySelectorAll('style')].map((s) => s.textContent).join('\\n').replace(/\\/\\*[\\s\\S]*?\\*\\//g, '');
const bad = {};
let all = 0;
for (const m of text.matchAll(/[;{]\\s*([a-zA-Z-]+)\\s*:\\s*([^;{}]+)(?=[;}])/g)) {
  if (m[1].startsWith('--')) continue;
  all += 1;
  const value = m[2].replace(/!important/, '').trim();
  if (!CSS.supports(m[1], value)) bad[m[1] + ': ' + value.slice(0, 90)] = 1;
}
return { all, bad: Object.keys(bad).slice(0, 60) };
'''
LOOK = '''
const q = (s) => document.querySelector(s), t = (s) => { const n = q(s); return n ? n.textContent.trim().replace(/\\s+/g, ' ').slice(0, 160) : null; };
return { feed: t('#feedText'), bot: t('#botState'), run: t('#runBtn'), banner: t('#banner'), dip: t('#scopeCore'), scan: t('#scopeCard'), toast: t('#toast'), errors: window.__errors || null };
'''
try:
    plain = {'browserName': 'Safari', 'platformName': 'iOS', 'safari:useSimulator': True}
    for more in [{'safari:deviceUDID': PHONE}, {'safari:deviceType': 'iPhone', 'safari:platformVersion': IOS}, {'safari:deviceType': 'iPhone'}, {}]:
        try:
            session = call('POST', '/session', {'capabilities': {'alwaysMatch': {**plain, **more}}}, 400)['sessionId']
            say('driver', json.dumps(more))
            break
        except RuntimeError as error:
            say('driver refused', json.dumps(more) + ' ' + str(error)[:220])
    if not session:
        raise RuntimeError('no session')

    go(SITE)
    time.sleep(3)
    say('site', js('''
      const seen = (n) => n.getClientRects().length > 0;
      return { agent: navigator.userAgent, buttons: [...document.querySelectorAll('.dl')].filter(seen).map((n) => n.id),
        steps: [...document.querySelectorAll('.pics')].filter(seen).map((n) => n.dataset.when || 'all'), app: !document.getElementById('inApp').hidden };'''))
    say('site, wider than the screen', js(WIDE))
    say('site, css', js(CSS))

    go(SITE + 'try/')
    js('''window.__errors = [];
      addEventListener('error', (e) => __errors.push(String(e.message)));
      addEventListener('unhandledrejection', (e) => __errors.push('promise: ' + String(e.reason)));
      document.addEventListener('securitypolicyviolation', (e) => __errors.push('rule: ' + e.effectiveDirective + ' ' + e.blockedURI)); return 1;''')
    say('prices', until("document.querySelector('#feedText').textContent.trim() === 'Live Kraken prices' && 'live'", 60) or 'NO PRICES in a minute')
    say('app', js('''
      const probe = document.createElement('div');
      probe.style.cssText = 'position:fixed;top:0;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
      document.body.append(probe);
      const p = getComputedStyle(probe).padding; probe.remove();
      return { version: document.querySelector('meta[name="jumpbot-version"]').content, page: [innerWidth, innerHeight], screen: [screen.width, screen.height, devicePixelRatio],
        zoom: visualViewport.scale, safe: p, viewport: document.querySelector('meta[name="viewport"]').content, app: document.documentElement.dataset.app,
        has: { wakeLock: 'wakeLock' in navigator, share: 'share' in navigator, notes: 'Notification' in window, worker: 'serviceWorker' in navigator, vibrate: 'vibrate' in navigator } };'''))
    say('css', js(CSS))
    say('tap colour', js('''
      const all = [...document.querySelectorAll('button, a[href], summary, label, input, select, [role="tab"]')], out = {};
      for (const n of all) { const c = getComputedStyle(n).webkitTapHighlightColor; out[c] = (out[c] || 0) + 1; } return out;'''))
    say('look', js(LOOK))
    click('#runBtn')
    time.sleep(2)
    say('after Start', js(LOOK))
    for tab in ['home', 'scanner', 'coins', 'history', 'rules']:
        click('[data-tab="%s"]' % tab)
        time.sleep(1.5)
        say(tab, js(WIDE))
    say('fields that zoom (smaller than 16 pixels)', js('''
      return [...document.querySelectorAll('input:not([type="checkbox"]):not([type="radio"]), select, textarea')].filter((n) => parseFloat(getComputedStyle(n).fontSize) < 16)
        .map((n) => n.id + ' ' + getComputedStyle(n).fontSize);'''))
    click('[data-tab="home"]')
    for i in range(16):
        time.sleep(15)
        say('%d s' % ((i + 1) * 15), js(LOOK))
    shot('drive-home')
    say('kept', js('''const s = JSON.parse(localStorage.getItem('jumpbot.v1') || '{}'); return { keys: Object.keys(s).length, on: s.wasRunning, budget: s.settings && s.settings.budget };'''))
    go(SITE + 'try/')
    time.sleep(8)
    say('opened again', js(LOOK))
    say('worker', call('POST', '/session/%s/execute/async' % session, {'script': '''
      const done = arguments[arguments.length - 1];
      navigator.serviceWorker.getRegistration().then(async (r) => done({ there: Boolean(r), active: r && r.active && r.active.state, boxes: await caches.keys() }), (e) => done(String(e)));''', 'args': []}))
except Exception as error:
    say('STOPPED', str(error))
finally:
    if session:
        try:
            call('DELETE', '/session/' + session)
        except Exception:
            pass
    driver.terminate()
