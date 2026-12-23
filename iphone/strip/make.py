# Three copies of the page that is online, under names of their own, to find out what the strip with the clock takes its colour from:
# R = as it is; S = the fixed layers at the top go away for a moment when the colours change; T = no fixed layer at the top at all.
import os, re, urllib.request
SITE = 'https://jump-bot.pages.dev/try/'
get = lambda name: urllib.request.urlopen(urllib.request.Request(SITE + name, headers={'User-Agent': 'phone-test'}), timeout=60).read()
page, manifest = get('').decode(), get('manifest.webmanifest').decode()
parts = {name: get(name) for name in ('sw.js', 'icon-180.png', 'icon-192.png')}
MARK = "for (const { node } of barColors) node.content = barColors[dark ? 0 : 1].own;"
assert page.count(MARK) == 1 and page.count('</head>') >= 1
AWAY = "body::before, {0} .snowfall, {0} .garland {{ display: none !important }} {0} .top {{ position: relative !important; top: 0 !important }}"
LOOK = {
    'r': ('', ''),
    's': ('<style>html.recolour ' + AWAY.format('html.recolour') + '</style>',
          " document.documentElement.classList.add('recolour'); setTimeout(() => document.documentElement.classList.remove('recolour'), 150);"),
    't': ('<style>html ' + AWAY.format('html') + '</style>', ''),
}
here = os.path.dirname(os.path.abspath(__file__))
for key, (style, script) in LOOK.items():
    name = 'Strip ' + key.upper()
    own = page.replace(MARK, MARK + script)
    own = own[:own.index('</head>')] + style + own[own.index('</head>'):]
    own, n = re.subn(r'(<meta name="apple-mobile-web-app-title" content=")[^"]*', r'\g<1>' + name, own)
    assert n == 1
    os.makedirs(os.path.join(here, key), exist_ok=True)
    out = lambda file, data: open(os.path.join(here, key, file), 'wb').write(data)
    out('index.html', own.encode())
    out('manifest.webmanifest', manifest.replace('"/try/"', '"/%s/"' % key).replace('"Jump Bot"', '"%s"' % name).encode())
    for file, data in parts.items(): out(file, data)
    print(name, len(own))
