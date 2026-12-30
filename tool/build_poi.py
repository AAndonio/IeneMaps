"""Da tool/cache/poi.json a assets/poi.json: una lista piatta lat,lon (1e-5°) per tipo, nell'ordine di PoiKind."""
import json, math, os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
P = json.load(open('tool/cache/poi.json'))
# (codice CTR, distanza in metri sotto cui due simboli sono lo stesso luogo)
ORDER = [('69020000', 100), ('69130000', 100), ('61660000', 30), ('64340000', 30), ('64740000', 30),
         ('61800000', 100), ('67520000', 30), ('61780000', 30), ('61530000', 30), ('61114000', 100)]
out = []
for t, lim in ORDER:
    kept = []
    for x, y, _ in P[t]:
        if all(math.hypot((x - a) * 84300, (y - b) * 111195) >= lim for a, b in kept): kept.append((x, y))
    out.append([round(v * 1e5) for x, y in sorted(kept) for v in (y, x)])
json.dump(out, open('assets/poi.json', 'w'), separators=(',', ':'))
print([len(o) // 2 for o in out], os.path.getsize('assets/poi.json') // 1024, 'KB')
