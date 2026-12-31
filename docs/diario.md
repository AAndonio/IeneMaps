# Diario di sviluppo

Serve a passare il lavoro da un agente all'altro. La voce più recente sta in alto. Ogni voce riporta: cosa è stato fatto, come è stato verificato, cosa resta aperto e il prossimo passo. Le decisioni stabili vanno anche nella [roadmap](roadmap.md).

## 31 dicembre 2026 — M5.1, navigazione GPX

Sul ramo `milestone/5.1-navigazione` la guida dei percorsi salvati e importati si avvia dal banner in mappa. Aggiunti direzione, avanzamento, distanza residua, arrivo e avvisi visivi, sonori e aptici. Migliorata la ricerca dei segmenti e gestito il ritorno su tratti sovrapposti.

Analisi senza problemi e 56 test superati con GPS simulato. Compilazione Linux release riuscita. APK 1.0.12 (2010) compilato con stesso identificativo e certificato della 1.0.11. Provare su telefono in zona offline, verificando avvisi, volume, rientro e arrivo prima della 5.2.

## 31 dicembre 2026 — Rinomina in IeneMaps

Aggiornati il nome Android, i titoli Flutter, Linux e Windows, i metadati Windows e il campo creator dei nuovi GPX. Su richiesta aggiornati anche il pacchetto Dart e gli eseguibili (`ienemaps`), il namespace Kotlin e gli ID Android e Linux (`it.ienemaps.app`), la Preview (`it.ienemaps.app.preview`) e il canale GPS (`it.ienemaps.app/gps`). Le vecchie installazioni e i relativi dati rimangono separati.

Analisi pulita, 55 test superati e build release Linux e Android riuscite. Verificati nome, attività di avvio, firma e identificativo della Preview `IeneMaps-1.0.11.apk` (2009). Windows aggiornato nei sorgenti, non compilato. Per conservare percorsi della vecchia app esportarli in GPX prima di disinstallarla.

## 31 dicembre 2026 — M4.3, archivio percorsi

Creato `milestone/4.3-archivio-percorsi` dalla variante CTR. Prima della navigazione GPS, aggiungiamo una raccolta locale e la visualizzazione di un percorso sulla mappa principale.

Implementato un archivio GPX nella cartella dati dell’app, con ID separati dai nomi e scrittura tramite file temporaneo. Aggiunti ricerca, importazione, rinomina, modifica, esportazione, profilo ed eliminazione con conferma. La mappa mostra un solo percorso per volta.

**Verifiche**

Analisi Flutter pulita, 55 test superati e build release Linux e Android riuscite. Controllati anche riavvio, aggiornamento della traccia, isolamento dei file illeggibili, ricerca, inquadratura e occultamento. La Preview 1.0.10 (2008) mantiene firma e identificativo della 1.0.9.

**Prova sul telefono**

Aprire Percorsi, importare un vecchio GPX e scegliere Mostra sulla mappa. Controllare il ripristino al riavvio, quindi modificare, salvare, nascondere e riaprire la traccia in modalità aereo. Il selettore nativo e la prova sul dispositivo restano da verificare prima della milestone 5.

## 31 dicembre 2026 — M4.2, sospensione OpenStreetMap

Creato `milestone/4.2-ctr` per mantenere la versione con OpenStreetMap sul branch precedente. Ripristinati i soli tracciati CTR e rimosse le opzioni e i dati OSM dalla build. Mantenuti gesti, percorsi e formato delle zone offline.

L’utente conferma il funzionamento dei gesti e i miglioramenti delle prestazioni. La conferma precede la prova della nuova versione senza OSM.

Analisi pulita, 51 test superati e build release Linux e Android riuscite. Verificata l’assenza di `osm.bin` nei pacchetti. La Preview 1.0.9 (2007) mantiene identificativo e firma della 1.0.8.

## 31 dicembre 2026 — M4.2, gesti sulla mappa

Rimossi i comandi di zoom e la relativa animazione. Abilitata la rotazione a due dita. La navigazione manuale sospende l’inseguimento GPS e la selezione offline usa i quattro angoli del riquadro ruotato.

Analisi pulita, 58 test superati e build release Linux e Android riuscite. Test con due dita simulate, aggiornamento GPS, ritorno a nord e copertura del riquadro ruotato. `le-iene-maps-m4.2-gesture-preview.apk` (1.0.8, codice 2006) ha lo stesso ID e la stessa firma della 1.0.7. Da verificare sul telefono la fluidità dei gesti combinati.

## 31 dicembre 2026 — M4.2 consegnata

Creato `milestone/4.2-osm` dalla 4.1 su richiesta dell’utente. Previste sorgenti separate, confronto geometrico per cella e uso offline. La verifica della fluidità della 4.1 sul telefono resta aperta.

Preparato `tool/build_osm.py` per estrarre celle OSM z13, ostacoli e guadi dal PBF Geofabrik. In `osm.dart` il confronto usa una griglia metrica, tre campioni per tratto di al massimo 15 m e tolleranza 5 m. Le pendenze usano solo TIFF locali, senza richieste aggiuntive.

Archivio generato e controllato su 1.128 celle. I footway sono esclusi salvo indicazione esplicita di accesso per moto. Su 37 celle CTR locali il confronto ha mantenuto 453.811 m dei 907.643 m OSM. Distanze stimate, non verificate sul campo. Aggiunti selettore delle sorgenti e opzioni di visualizzazione persistenti.

**Verifiche**
- Estratto del 30 dicembre 2026. L’archivio contiene 47.379 tratti dopo il taglio ai bordi e 10.674 nodi di ostacoli e guadi. Questi conteggi precedono il confronto con la CTR.
- Analisi pulita, 58 test superati e confronto opzionale sulle celle locali riuscito. Verificati anche pendenze con quote parziali, conservazione degli avvisi e preferenze su schermo telefonico.
- Build release Android e Linux riuscite. Archivio OSM identico nelle due build e nel progetto. `le-iene-maps-m4.2-preview.apk` (1.0.7, codice 2005) mantiene firma e identificativo della 4.1 Preview.

**Prossima verifica**

Sul telefono aggiornare la Preview senza disinstallare. In modalità aereo confrontare Solo CTR, Solo OpenStreetMap e CTR + OpenStreetMap in una zona scaricata. Provare le aggiunte turchesi, i tratti paralleli, gli avvisi di accesso, la pendenza, le barriere e le etichette del fondo. Verificare anche zoom e trascinamento. Eventuali doppioni o omissioni richiedono coordinate e livello di zoom per regolare le soglie. Attendere la prova prima della milestone 5.

## 31 dicembre 2026 — M4.1, scatti durante lo zoom

L’utente segnala scatti anche durante lo zoom. I pulsanti cambiano livello istantaneamente e i livelli raster ricevono ogni evento della camera. Intervento sullo stesso branch, mantenendo la selezione finale alla risoluzione prevista.

Implementata una transizione di 180 ms sui pulsanti. Durante lo zoom le richieste raster vengono raggruppate su finestre di 90 ms e le variazioni di spessore dei sentieri vengono differite di 110 ms.

Analisi pulita, 51 test superati e build release Linux e Android riuscite. `le-iene-maps-m4.1-zoom-preview.apk` (1.0.6, codice 2004) mantiene firma e identificativo della Preview 2003. Da verificare sul telefono in modalità aereo con CTR e ortofoto, usando sia due dita sia i pulsanti. Nessuna misurazione dei tempi dei fotogrammi sul dispositivo.

## 31 dicembre 2026 — Milestone 4.1, trascinamento offline

Creato `milestone/4.1-prestazioni` dalla M4. Il provider decodifica anche dopo una lettura locale annullata. Il filtro CTR è applicato durante il disegno e nomi e POI riesaminano gli elenchi regionali a ogni movimento. Flutter Map precarica già una corona di tile.

Corrette la soglia separata dei sentieri e la perdita di tratti fra celle. Il filtro CTR viene applicato prima della cache e le richieste annullate interrompono il lavoro fra le fasi di decodifica.

**Verifiche**
- Analisi Flutter pulita, 49 test superati e build release Linux e Android riuscite. Test aggiunti per lettura annullata, opacità, attraversamento delle celle e selezione dei nomi.
- Con 100 spostamenti simulati sugli stessi 4.400 nomi, circa 11.700 elementi esaminati invece di 440.000. Identici nomi visibili. La misura riguarda solo la selezione, non i tempi di rendering.
- `tool/build_preview.sh` produce `le-iene-maps-m4.1-preview.apk`. Verificati firma e ID uguali alla M4 Preview, codice versione 2003 anziché 2002.

**Prova sul telefono ancora aperta**

Aggiornare la M4 Preview senza disinstallarla. In modalità aereo trascinare due volte la stessa area in vista combinata e confrontare con i singoli livelli. Ingrandire da 13 a 17 e tornare indietro su un sentiero noto, sia per tipo sia per pendenza. Sotto 13 il livello vettoriale resta nascosto. Attendere la verifica prima di iniziare la milestone 5.

## 31 dicembre 2026 — Verifica dei percorsi e fluidità della mappa

L’utente conferma creazione, salvataggio, esportazione e importazione GPX e profilo altimetrico.

Con CTR e ortofoto insieme il trascinamento rallenta anche offline. Da misurare sul telefono a zoom fisso, confrontando i livelli singoli con la vista combinata e ripetendo lo stesso tragitto. Verificare le decodifiche delle tile già uscite dallo schermo e il costo del filtro CTR. Causa ancora da confermare.

## 31 dicembre 2026 — Installazione Android della M4

La M3 e la M4 originali hanno firme diverse e il codice versione scende da 2001 a 1. Per aggiornare in sede serve la chiave originale della M3 e un codice versione superiore.

Creato `tool/build_preview.sh` per generare `le-iene-maps-m4-preview.apk` con ID separato `it.leiene.maps.preview`, versione 1.0.4 (2002). La M3 conserva i dati. Le zone della versione di prova vanno scaricate separatamente. La build ordinaria mantiene il nome e ID originali.

Verificati firma APK, manifest e librerie ARM64, ARM a 32 bit e x86_64. Telefono non collegato ad ADB, installazione da confermare.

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
