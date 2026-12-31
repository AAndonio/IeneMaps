# Dati

La cartografia di base, le quote e i tracciati CTR vengono dal SIT della Regione Campania, `https://geomaps.regione.campania.it`. Gli indirizzi completi sono in `lib/map/map_source.dart` e negli script `tool/fetch_*.py`.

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
| `osm.bin` | `build_osm.py` |
| `names.json` | `fetch_names.py`, poi `build_names.py` |
| `comuni.json` | `fetch_names.py`, poi `build_comuni.py` |
| `poi.json` | `fetch_poi.py`, poi `build_poi.py` |
| `logo.png` e icone | `make_logo.py`, da `logo_castrullo.png` |
| `posizione.png` | `make_marker.py`, da `posizione_originale.png` |

Gli script `make_*` richiedono Pillow. L'ordine delle liste in `poi.json` e dei codici in `names.json` corrisponde a quello degli enum in `poi.dart` e `names.dart`: vanno cambiati insieme.

## Licenze

- CTR: CC BY 4.0, con attribuzione mostrata nell'app.
- Ortofoto: da verificare prima di distribuire l'app.
- [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Il database derivato `assets/osm.bin` è disponibile sotto [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/). È incluso come file separato anche nell’APK, in `assets/flutter_assets/assets/osm.bin`. La licenza riguarda i dati OSM. Prima di una distribuzione pubblica verificare le condizioni di tutte le fonti e la presentazione delle attribuzioni.

## Aggiornamento di OpenStreetMap

Estratto [Geofabrik Sud Italia](https://download.geofabrik.de/europe/italy/sud.html) del 30 dicembre 2026 alle 21:21 UTC. Per rigenerarlo dalla radice del progetto usare i comandi seguenti. Il file `latest` cambia nel tempo.

```sh
python3 -m venv tool/cache/venv-osm
tool/cache/venv-osm/bin/pip install osmium==4.4.0 shapely==2.2.0
curl -fL -o tool/cache/sud.osm.pbf https://download.geofabrik.de/europe/italy/sud-latest.osm.pbf
tool/cache/venv-osm/bin/python tool/build_osm.py
```

Lo script usa i confini semplificati dei comuni con un piccolo margine. Seleziona `track`, `path`, `bridleway` e solo i `footway` con indicazione esplicita di accesso per moto. Esclude aree, marciapiedi e attraversamenti classificati come tali. Gli ostacoli e i guadi sono nodi OSM e possono trovarsi anche fuori dai tracciati selezionati.

I primi 4 byte indicano la lunghezza dell’intestazione JSON in little endian. L’intestazione contiene data, attribuzione e indice per chiave z/x/y. Ogni voce indica posizione relativa all’inizio del corpo e lunghezza del blocco gzip. Il JSON del blocco contiene due elenchi. Il primo comprende ID della via, categoria, avviso di accesso, fondo e coordinate alternate latitudine/longitudine in milionesimi di grado. Il secondo comprende latitudine, longitudine, tipo di ostacolo e accesso. I dati si aggiornano con la build. Nessuna chiamata a server OSM durante la navigazione.
