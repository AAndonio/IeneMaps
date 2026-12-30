"""Scarica dal SIT Campania toponimi CTR e limiti comunali in tool/cache/."""
import json, os, time, urllib.parse, urllib.request
H = 'https://geomaps.regione.campania.it/'
CTR = H + 'federated/rest/services/Amministrativo/CTR2020/MapServer/0/query'
COM = H + 'federated2/rest/services/Territorio/Limiti_Comunali_Regione/MapServer/0/query'
os.chdir(os.path.dirname(os.path.abspath(__file__)))

def get(url, **k):
    data = urllib.parse.urlencode({'f': 'json', 'outSR': 32633, **k}).encode()
    for i in range(4):
        try:
            d = json.load(urllib.request.urlopen(url, data, timeout=40))
            if 'error' not in d: return d
            err = d['error']
        except Exception as e: err = e
        time.sleep(2 * (i + 1))
    raise SystemExit(f'{url}: {err}')

for code in ('0903', '0904', '0905', '0906', '0907', '0911', '0912'):
    out = f'cache/{code}.json'
    if os.path.exists(out): continue
    F, off = [], 0
    while True:
        d = get(CTR, where=f"layer LIKE '{code}%'", outFields='objectid,text,height,angle',
                orderByFields='objectid', resultOffset=off, resultRecordCount=2000, geometryPrecision=1)
        F += d['features']; off += len(d['features'])
        if not d['features'] or not d.get('exceededTransferLimit'): break
        time.sleep(.5)
    json.dump(F, open(out, 'w')); print(code, len(F), flush=True)
if not os.path.exists('cache/comuni.json'):
    F, off = [], 0
    while True:
        d = get(COM, where="COD_REG=15", outFields='COMUNE,PRO_COM', orderByFields='OBJECTID', resultOffset=off,
                resultRecordCount=200, maxAllowableOffset=50, geometryPrecision=0)
        F += d['features']; off += len(d['features'])
        if not d['features'] or not d.get('exceededTransferLimit'): break
    json.dump(F, open('cache/comuni.json', 'w')); print('comuni', len(F))

if not os.path.exists('cache/municipi.json'):
    d = get(CTR.replace('/0/query', '/2/query'), where="tipo='69050000'", outFields='tipo', geometryPrecision=1)
    json.dump(d['features'], open('cache/municipi.json', 'w')); print('municipi', len(d['features']))
