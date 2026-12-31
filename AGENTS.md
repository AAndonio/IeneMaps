# Le iene maps

App Flutter di navigazione enduro sulla cartografia della Regione Campania.
Android per l'uso in moto, desktop (Linux, poi Windows) per pianificare.
Priorità: funzionamento offline e GPS del telefono.

## Struttura

| Percorso | Contenuto |
|---|---|
| `lib/main.dart` | Avvio: carica i dati inclusi, le zone offline e apre la mappa |
| `lib/core/` | Logica senza interfaccia: geometria e tile, pendenze, GPX, inseguimento di un percorso, lettura TIFF |
| `lib/gps/` | Posizione e direzione di marcia |
| `lib/map/` | Sorgenti dati, archivio delle tile, strade e sentieri, nomi, comuni, punti di interesse, quote |
| `lib/zones/` | Zone offline: definizione, download, gestione |
| `lib/ui/` | Schermata della mappa, pannello del punto, pulsanti |
| `assets/` | Dati e immagini inclusi nell'app, generati da `tool/` |
| `tool/` | Script Python che generano gli asset; `tool/cache/` contiene i dati scaricati |
| `test/` | Test automatici; `test/fixtures/` contiene i campioni |

## Comandi

Flutter è in `~/development/flutter/bin`.

```sh
flutter analyze
flutter test
flutter run -d linux
flutter build linux --release
flutter build apk --release --target-platform android-arm64
```

## Regole

- Si lavora **una milestone alla volta**: al termine ci si ferma e si attende la verifica dell'utente. Vedi la [roadmap](docs/roadmap.md).
- Interfaccia, commenti e documentazione in italiano; identificatori in inglese.
- Ogni funzione deve funzionare senza rete nelle zone scaricate.
- In moto si usano i guanti: comandi grandi (`BigButton`, 68 px).
- Importare `package:material_ui/material_ui.dart`, non `package:flutter/material.dart`.
- `flutter_map` esporta un proprio `Path`: per disegnare usare `ui.Path`.
- Non modificare a mano i JSON in `assets/`: si rigenerano con `tool/`.
- Prima di consegnare, `flutter analyze` e `flutter test` devono passare.

## Documenti

- [Roadmap](docs/roadmap.md): milestone, stato e decisioni prese
- [Architettura](docs/architettura.md): flusso dei dati, archivio offline, pendenze
- [Dati](docs/dati.md): servizi del portale regionale e generazione degli asset
