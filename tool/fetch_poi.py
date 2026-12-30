"""Scarica i punti di interesse della CTR in tool/cache/poi.json."""
import json, os, time, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
U = 'https://geomaps.regione.campania.it/federated/rest/services/Amministrativo/CTR2020/MapServer/2/query'
os.chdir(os.path.dirname(os.path.abspath(__file__)))
TIPI = ('64340000', '64740000', '61660000', '69020000', '69130000', '61800000', '67520000',
        '61780000', '61530000', '61114000')

def get(**k):
    data = urllib.parse.urlencode({'f': 'json', **k}).encode()
    for i in range(4):
        try:
            d = json.load(urllib.request.urlopen(U, data, timeout=40))
            if 'error' not in d: return d
            err = d['error']
        except Exception as e: err = e
        time.sleep(2 * (i + 1))
    raise SystemExit(f'{k}: {err}')

def fetch(t):
    F, n = [], 0
    while True:
        d = get(where=f"tipo='{t}'", outFields='objectid', orderByFields='objectid', outSR=4326, returnZ='true',
                geometryPrecision=6, resultOffset=n, resultRecordCount=2000)
        n += len(d['features'])
        F += [[f['geometry']['x'], f['geometry']['y'], f['geometry'].get('z')] for f in d['features'] if f.get('geometry')]
        if not d['features'] or not d.get('exceededTransferLimit'): return t, F

with ThreadPoolExecutor(3) as ex:
    out = dict(ex.map(fetch, TIPI))
json.dump(out, open('cache/poi.json', 'w'))
print({k: len(v) for k, v in out.items()})
