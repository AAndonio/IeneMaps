# Le iene maps

App Flutter di navigazione enduro sulla cartografia della Regione Campania.
Android (poi iOS) per l'uso in moto, desktop (Linux, poi Windows) per pianificare.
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

Serve Flutter 3.50.4 (Dart 3.14.4), installato con `fvm install 3.50.4` in `~/fvm/versions/3.50.4/bin`. Non è nel `PATH`: aggiungerlo o usare il percorso completo. La versione `stable` di `fvm` è troppo vecchia.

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
- **Documentare durante lo sviluppo**, non alla fine: ogni passo importante va riportato in `docs/`, così che un altro agente possa continuare senza la conversazione. Stato e decisioni nella roadmap, struttura nell'architettura, avanzamento e problemi aperti nel [diario](docs/diario.md).
- A inizio lavoro leggere la roadmap e l'ultima voce del diario.

## Documenti

- [Roadmap](docs/roadmap.md): milestone, stato e decisioni prese
- [Architettura](docs/architettura.md): flusso dei dati, archivio offline, pendenze
- [Dati](docs/dati.md): servizi del portale regionale e generazione degli asset
- [Diario](docs/diario.md): passi svolti, verifiche fatte e punto da cui riprendere
