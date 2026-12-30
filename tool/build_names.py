"""Ricompone i toponimi spezzati della CTR e scrive assets/names.json.

Nella CTR un nome può essere diviso in più etichette vicine ("SAN" / "SILVESTRO"
/ "MONTE"): si uniscono quelle dello stesso tipo, sulla stessa riga o impilate.
"""
import collections, json, math, os, re, subprocess, unicodedata
os.chdir(os.path.dirname(os.path.abspath(__file__)))
load = lambda n: json.load(open(f'cache/{n}.json'))
CONN = {'di','del','della','dei','delle','degli','dello','d','de','la','le','il','lo','l','i','gli','a','al','alla','in','e','san','santa',
        "sant'",'santo','monte','monti','toppa','toppo','colle','serra','costa','piano','pizzo','cima','casale','torre','valle','poggio',
        'case','casa','villa','ponte','fontana','coste','colli','bosco','masseria','grotta','croce','rione','contrada','borgo','cozzo','timpa','tempa'}
SMALL = {'di','del','della','dei','delle','degli','dello','de','la','le','il','lo','i','gli','a','al','alla','in','e','ai','da','dal','sul','sulla','sui'}

def norm(t):
    t = unicodedata.normalize('NFD', t.lower())
    return re.findall('[a-z0-9]+', ''.join(c for c in t if not unicodedata.combining(c)))

def title(t):
    t = re.sub(r"\s+", ' ', t).strip(" -.,")
    t = re.sub(r"([A-Za-zÀ-ÿ])['’`´]\s+", r"\1'", t)
    ws = []
    for i, w in enumerate(t.split(' ')):
        lw = w.lower()
        if i and lw in SMALL: ws.append(lw)
        elif i and re.match(r"(d|dell|dall|all|nell|sull|l)'", lw): ws.append(re.sub(r"'([a-zà-ÿ])", lambda m: "'" + m[1].upper(), lw))
        elif re.fullmatch(r'i{1,3}|iv|v|vi', lw) and i: ws.append(lw.upper())
        else: ws.append(re.sub(r"(^|['.(-])([a-zà-ÿ])", lambda m: m[1] + m[2].upper(), lw))
    return ' '.join(ws)

class Frag: pass
def frags(codes):
    out = []
    for c in codes:
        for f in load(c):
            a, g = f['attributes'], f.get('geometry')
            t = re.sub(r'[ \t]+', ' ', (a['text'] or '').strip())
            if not g or not t: continue
            ring = g['rings'][0][:4]
            if re.fullmatch(r'(?:\S ){2,}\S', t): t = t.replace(' ', '')      # "C A I V A N O"
            r = Frag(); r.t, r.c, r.h = t, c, a['height'] or 1
            r.x = sum(p[0] for p in ring) / 4; r.y = sum(p[1] for p in ring) / 4
            an = math.radians(a['angle'] or 0); r.an = an
            r.ux, r.uy = math.cos(an), math.sin(an)
            us = [(p[0]-r.x)*r.ux + (p[1]-r.y)*r.uy for p in ring]; vs = [-(p[0]-r.x)*r.uy + (p[1]-r.y)*r.ux for p in ring]
            r.w = max(us) - min(us); r.th = max(vs) - min(vs)
            if t: out.append(r)
    ded = []                                                                 # copie identiche sovrapposte
    grid = collections.defaultdict(list)
    for r in out:
        k = (r.t.lower(), round(r.x / 60), round(r.y / 60))
        if any((r.t.lower(), k[1]+i, k[2]+j) in grid for i in (-1,0,1) for j in (-1,0,1)): continue
        grid[k].append(r); ded.append(r)
    return ded

def merge(fs):
    par = list(range(len(fs)))
    def find(i):
        while par[i] != i: par[i] = par[par[i]]; i = par[i]
        return i
    grid = collections.defaultdict(list)
    for i, r in enumerate(fs): grid[(int(r.x // 400), int(r.y // 400))].append(i)
    cand = []
    for i, a in enumerate(fs):
        gx, gy = int(a.x // 400), int(a.y // 400)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for j in grid[(gx+dx, gy+dy)]:
                    if j <= i: continue
                    b = fs[j]
                    if abs(a.h - b.h) > .15 * a.h or abs(math.sin(a.an - b.an)) > .2: continue
                    ex, ey = b.x - a.x, b.y - a.y
                    u, v = abs(ex*a.ux + ey*a.uy), abs(-ex*a.uy + ey*a.ux)
                    gap = u - (a.w + b.w) / 2; th = (a.th + b.th) / 2
                    loose = bool({*norm(a.t)[-1:], *norm(b.t)[-1:], *norm(a.t)[:1], *norm(b.t)[:1]} & CONN) or min(len(a.t), len(b.t)) <= 2
                    if v < .5 * th and gap < (2.2 if loose else .9) * th: cand.append((max(gap, 0) + v, i, j))
                    elif .5 * th <= v < (1.9 if loose else 1.45) * th and gap < (.2 if loose else -.35 * th): cand.append((v, i, j))
    size = [1] * len(fs)
    for _, i, j in sorted(cand):
        a, b = find(i), find(j)
        if a != b and size[a] + size[b] <= 5: par[a] = b; size[b] += size[a]
    gr = collections.defaultdict(list)
    for i, r in enumerate(fs): gr[find(i)].append(r)
    out = []
    for g in gr.values():
        a = max(g, key=lambda r: r.w); th = a.th
        pos = lambda r: ((r.x-a.x)*a.ux + (r.y-a.y)*a.uy, -(r.x-a.x)*a.uy + (r.y-a.y)*a.ux)
        parts = sorted(g, key=lambda r: -pos(r)[1]); lines = []
        for r in parts:
            if lines and abs(pos(lines[-1][0])[1] - pos(r)[1]) < .5 * th: lines[-1].append(r)
            else: lines.append([r])
        t = ' '.join(re.sub(r'[\r\n]+', ' ', r.t) for l in lines for r in sorted(l, key=lambda r: pos(r)[0]))
        out.append((title(t), sum(r.x for r in g)/len(g), sum(r.y for r in g)/len(g)))
    return out

def inside(x, y, rings):
    c = False
    for r in rings:
        for (x1, y1), (x2, y2) in zip(r, r[1:]):
            if (y1 > y) != (y2 > y) and x < (x2-x1)*(y-y1)/(y2-y1) + x1: c = not c
    return c

seats = [(f['geometry']['x'], f['geometry']['y']) for f in load('municipi') if f.get('geometry')]
places = merge(frags(['0903', '0904', '0905', '0906', '0907']))
peaks = merge(frags(['0911', '0912']))
CAP = {'napoli', 'caserta', 'benevento', 'avellino', 'salerno'}
rows, comuni, how = [], [], collections.Counter()
for f in load('comuni'):
    n, rings = title(f['attributes']['COMUNE']), f['geometry']['rings']
    toks = set(norm(n)); xs = [p[0] for r in rings for p in r]; ys = [p[1] for r in rings for p in r]
    bb = (min(xs), min(ys), max(xs), max(ys))
    ins = lambda x, y: bb[0] <= x <= bb[2] and bb[1] <= y <= bb[3] and inside(x, y, rings)
    lab = [p for p in places if set(norm(p[0])) == toks and ins(p[1], p[2])] or \
          [p for p in places if set(norm(p[0])) & toks - CONN and ins(p[1], p[2])]
    st = [s for s in seats if ins(*s)]
    if st:
        ref = lab[0][1:] if lab else st[0]
        pos = min(st, key=lambda s: math.dist(s, ref)); how['municipio'] += 1
    elif lab: pos = lab[0][1:]; how['etichetta'] += 1
    else:
        big = max(rings, key=len); pos = (sum(p[0] for p in big)/len(big), sum(p[1] for p in big)/len(big)); how['centro'] += 1
    comuni.append((n, toks, pos, bb, rings)); rows.append((n, *pos, 0 if n.lower() in CAP else 1))
drop = collections.Counter()
lost = []
def add(items, kind, radius):
    kept = collections.defaultdict(list)
    for n, x, y in sorted(items, key=lambda p: -len(p[0])):
        k = norm(n)
        core = [t for t in k if t not in CONN]
        if not core or max(map(len, core)) < 3 or len(n) > 32 or not re.search('[a-z]{3}', n.lower()) or 'comune' in k or sum(len(t) == 1 for t in k) > 1: drop['frammento'] += 1; lost.append((n, round(x), round(y), kind)); continue
        if kind == 2 and any(set(k) <= c[1] and (math.dist(c[2], (x, y)) < 4000 or (c[3][0] <= x <= c[3][2] and c[3][1] <= y <= c[3][3])) for c in comuni):
            drop['comune'] += 1; continue
        if any(math.dist(p, (x, y)) < radius for p in kept[tuple(k)]): drop['doppione'] += 1; continue
        kept[tuple(k)].append((x, y)); rows.append((n, x, y, kind))
add(places, 2, 2000); add(peaks, 3, 1500)
inp = '\n'.join(f'{r[1]} {r[2]}' for r in rows)
ll = subprocess.run(['gdaltransform', '-s_srs', 'EPSG:32633', '-t_srs', 'EPSG:4326', '-output_xy'], input=inp, capture_output=True, text=True, check=True).stdout.split('\n')
out = [[r[0], round(float(l.split()[1]), 5), round(float(l.split()[0]), 5), r[3]] for r, l in zip(rows, ll)]
json.dump(out, open('../assets/names.json', 'w'), ensure_ascii=False, separators=(',', ':'))
print(how, drop, collections.Counter(r[3] for r in out))
json.dump(lost, open('cache/scartati.json', 'w'))
