# Dati

Tutti i dati vengono dal SIT della Regione Campania, `https://geomaps.regione.campania.it`. Gli indirizzi completi sono in `lib/map/map_source.dart` e negli script `tool/fetch_*.py`.

## Sorgenti scaricate dall'app

| `MapSource` | Contenuto | Servizio | Zoom massimo |
|---|---|---|---|
| `ctr` | CTR 2020 | `CTR2020_cache`, tile | 17 |
| `ortho` | Ortofoto AGEA 2020 | `sinfonia_ambiente_sde_agea_2020`, `exportImage` | 19 |
| `relief` | Rilievo ombreggiato | `CTR_DTM5m`, `exportImage` | 12 |
| `trails` | Strade e sentieri con quota | `CTR2020/MapServer/3`, `query` | 13 |
| `elevation` | Quote in metri | `CTR_DTM5m`, `exportImage` TIFF | 14 |

## Particolarità del portale

- Le tile della CTR sono in ordine z/riga/colonna.
- Una query restituisce al massimo 2000 elementi.
- A volte risponde 503: servono poche richieste contemporanee e nuovi tentativi.
- Nelle quote, il valore 0 indica mare o dato mancante.
- Il TIFF delle quote è compresso in LZW anche chiedendo LZ77.

## Asset generati

| File | Script |
|---|---|
| `names.json` | `fetch_names.py`, poi `build_names.py` |
| `comuni.json` | `fetch_names.py`, poi `build_comuni.py` |
| `poi.json` | `fetch_poi.py`, poi `build_poi.py` |
| `logo.png` e icone | `make_logo.py`, da `logo_castrullo.png` |
| `posizione.png` | `make_marker.py`, da `posizione_originale.png` |

Gli script `make_*` richiedono Pillow. L'ordine delle liste in `poi.json` e dei codici in `names.json` corrisponde a quello degli enum in `poi.dart` e `names.dart`: vanno cambiati insieme.

## Licenze

- CTR: CC BY 4.0, con attribuzione mostrata nell'app.
- Ortofoto: da verificare prima di distribuire l'app.
