"""Confini comunali semplificati e comuni confinanti -> assets/comuni.json."""
import collections, json, math, os, re, subprocess
os.chdir(os.path.dirname(os.path.abspath(__file__)))
src = open('build_names.py').read()
ns = {'re': re}
exec(src[src.index('SMALL = '):src.index('def norm')] + src[src.index('def title'):src.index('class Frag')], ns)
C = []
for f in json.load(open('cache/comuni.json')):
    rings = [r for r in f['geometry']['rings'] if len(r) > 3]
    C.append([ns['title'](f['attributes']['COMUNE']), f['attributes']['PRO_COM'], rings])
C.sort(key=lambda c: c[0])
# Confinanti: bordi a meno di ~150 m per un tratto apprezzabile.
G = 150; grid = collections.defaultdict(set)
def dens(r):
    for a, b in zip(r, r[1:]):
        n = max(1, int(math.dist(a, b) // 75))
        for i in range(n): yield a[0] + (b[0]-a[0])*i/n, a[1] + (b[1]-a[1])*i/n
for i, c in enumerate(C):
    for r in c[2]:
        for x, y in dens(r): grid[(int(x // G), int(y // G))].add(i)
near = [collections.Counter() for _ in C]
for (gx, gy), s in grid.items():
    o = set().union(*(grid.get((gx+dx, gy+dy), ()) for dx in (-1, 0, 1) for dy in (-1, 0, 1)))
    for i in s:
        for j in o:
            if i != j: near[i][j] += 1
pts = [p for c in C for r in c[2] for p in r]
ll = subprocess.run(['gdaltransform', '-s_srs', 'EPSG:32633', '-t_srs', 'EPSG:4326', '-output_xy'], input='\n'.join(f'{x} {y}' for x, y in pts),
                    capture_output=True, text=True, check=True).stdout.split('\n')
it = iter(ll); out = []
for i, (n, code, rings) in enumerate(C):
    R = []
    for r in rings:
        flat = []; px = py = 0                       # differenze in decimillesimi di grado
        for _ in r:
            x, y = next(it).split()[:2]; x, y = round(float(x) * 1e4), round(float(y) * 1e4)
            flat += [y - py, x - px]; px, py = x, y
        R.append(flat)
    out.append([n, code, sorted(j for j, k in near[i].items() if k >= 3), R])
json.dump(out, open('../assets/comuni.json', 'w'), ensure_ascii=False, separators=(',', ':'))
ix = {c[0]: i for i, c in enumerate(out)}
print(len(out), os.path.getsize('../assets/comuni.json') // 1024, 'KB')
for n in ('Campagna', 'Eboli', 'Acerno'): print(n, [out[j][0] for j in out[ix[n]][2]])
