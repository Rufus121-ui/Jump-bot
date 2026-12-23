# Which virtual iPhone: the newest iOS that is installed, and its plain newest iPhone.
import json, re, subprocess
devices = json.loads(subprocess.check_output(['xcrun', 'simctl', 'list', 'devices', 'available', '-j']))['devices']
best = None
for runtime, found in devices.items():
    m = re.search(r'iOS-(\d+)-(\d+)', runtime)
    if not m:
        continue
    for d in found:
        n = re.fullmatch(r'iPhone (\d+)', d['name'])
        if n:
            key = (int(m[1]), int(m[2]), int(n[1]))
            if best is None or key > best[0]:
                best = (key, d['udid'], d['name'])
print(best[1], '%d.%d' % best[0][:2], best[2])
