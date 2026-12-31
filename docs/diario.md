# Diario di sviluppo

Serve a passare il lavoro da un agente all'altro. La voce più recente sta in alto. Ogni voce riporta: cosa è stato fatto, come è stato verificato, cosa resta aperto e il prossimo passo. Le decisioni stabili vanno anche nella [roadmap](roadmap.md).

## 31 dicembre 2026 — Milestone 4 consegnata

Creato `milestone/4-percorsi` da `main`. L’editor usa la mappa esistente e i moduli GPX e quote.
Implementati il modello di modifica con annullamento, la selezione delle tracce GPX e il campionamento delle quote. Aggiunto `file_picker` per aprire e salvare file locali.
Integrati nella mappa i comandi di modifica, importazione ed esportazione e il grafico delle quote per distanza. La bozza resta in memoria quando si chiude il pannello.

**Verifiche**
- Analisi Flutter pulita e 45 test superati. Il test della mappa usa un archivio vuoto simulato per verificare anche la risposta in assenza di quote.
- Build di debug Linux e Android x64 riuscite. Generato e controllato l’archivio Android ARM64 release `le-iene-maps-m4.apk`.
- Evitato il ricentramento al primo fix GPS durante la modifica e limitati i tentativi sulle tile non disponibili durante il calcolo del profilo.

**Da verificare prima della milestone 5**

Su Linux e Android aprire Percorsi, tracciare tre punti e toccare quello centrale. Provare inserimento dopo il punto, spostamento, eliminazione e annullamento. Controllare il profilo dentro una zona scaricata senza rete. Esportare in un nuovo GPX, riaprirlo e confrontare il tracciato. Il selettore nativo e la prova sul telefono reale restano da verificare. Salvare prima di uscire dall’app.

## 31 dicembre 2026 — Milestone 3 approvata

L’utente ha approvato la milestone 3 (Punti di interesse e quote). Il branch `docs/diario-e-flutter` è stato integrato in `main`.

L’app è stata compilata e avviata in debug su Linux e sull’emulatore Android API 37. Restano aperte le prove su telefono reale indicate nella [roadmap](roadmap.md).

Il prossimo passo è la milestone 4 (Percorsi).

## 31 dicembre 2026: presa in carico del progetto

**Fatto**
- Letti documenti, avvio, schermata della mappa e moduli già pronti per i percorsi. Nessuna modifica al codice.
- Aggiunti questo diario e la regola di documentare durante lo sviluppo in `AGENTS.md`.
- Installato Flutter 3.50.4 con `fvm` e corretto il percorso in `AGENTS.md`: le versioni già presenti (3.47.6 e 3.29.2) hanno un Dart troppo vecchio per `^3.14.4`.
- Incluso `pubspec.lock` in git, con un'eccezione in `.gitignore`: tutte le macchine usano le stesse versioni delle dipendenze.
- Aggiunta alla roadmap la milestone 7, versione iOS, su richiesta dell'utente. Solo pianificata: nessun file iOS o workflow creato. Scelti SideStore per le prove e l'account Apple a pagamento solo se l'app va al gruppo.

**Verifiche**
- `flutter analyze`: nessun problema.
- `flutter test`: 40 test superati.
- Non provati: compilazione per Linux e Android, avvio dell'app.

**Aperto**
- La milestone 3 attende la verifica dell'utente (`le-iene-maps-m3.apk`).

**Prossimo passo**
- Dopo l'approvazione della milestone 3, la 4 (Percorsi). Punti di partenza:
  - `lib/core/gpx.dart`: lettura e scrittura GPX.
  - `lib/map/elevation.dart`: quota di un punto; `densify` e `climb` in `lib/core/geo.dart` servono al profilo altimetrico.
  - `lib/zones/zone_draft.dart` e `zone_editor.dart`: modello da seguire per una modalità di modifica dentro `MapPage`.
