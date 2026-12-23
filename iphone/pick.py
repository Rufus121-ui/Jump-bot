# Which virtual iPhone: the newest iOS that is installed (or the newest one of IOS_WANTED, such as 26), and its plain newest iPhone.
import json, os, re, subprocess
wanted = os.environ.get('IOS_WANTED', '')
devices = json.loads(subprocess.check_output(['xcrun', 'simctl', 'list', 'devices', 'available', '-j']))['devices']
best = None
for runtime, found in devices.items():
    m = re.search(r'iOS-(\d+)-(\d+)', runtime)
    if not m or (wanted and m[1] != wanted):
        continue
    for d in found:
        n = re.fullmatch(r'iPhone (\d+)', d['name'])
        if n:
            key = (int(m[1]), int(m[2]), int(n[1]))
            if best is None or key > best[0]:
                best = (key, d['udid'], d['name'])
print(best[1], '%d.%d' % best[0][:2], best[2])
