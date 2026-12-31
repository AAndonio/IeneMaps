# Architettura

## Flusso dei dati

```
portale regionale ─> TileStore ─> disco (tiles/)
                         ├─> StoreTileProvider ─> CTR, ortofoto, rilievo
                         ├─> trails.dart ─> strade e sentieri
                         ├─> elevation.dart ─> quota di un punto
                         └─< ZoneManager (download delle zone)
assets/*.json ─> nomi, comuni, punti di interesse
```

`main.dart` crea gli oggetti e li passa a `MapPage`: non c'è un framework per lo stato.

## Archivio delle tile

`TileStore` legge prima dal disco e usa la rete solo per ciò che manca, salvando il risultato. Mappa e zone offline condividono lo stesso archivio, nella cartella dati dell'app:

- `tiles/<sorgente>/<z>/<x>/<y>.<estensione>`: un file per tile
- `zones.json`: elenco e stato delle zone

Le richieste contemporanee sono limitate per sorgente, perché il portale si satura facilmente. `MapSource.accepts` controlla il contenuto: il portale può restituire un errore anche con codice 200.

Se cambia la richiesta di una sorgente, va cambiato anche il suo `id` in `MapSource`: altrimenti l'app rilegge dal disco i dati vecchi.

## Zone offline

- Una zona è un insieme di celle di circa 900 m (`ZoneArea`), ricavate da comuni o da un riquadro.
- `Zone.levels` definisce le sorgenti e i livelli di zoom da scaricare.
- `ZoneManager` scarica una zona alla volta e riprende da solo quando torna la rete.
- Se una nuova versione richiede più dati, all'avvio le zone complete tornano in coda per scaricarli.

## Pendenza

`lib/core/slope.dart` divide ogni sterrato o sentiero in tratti di difficoltà omogenea, usando la quota dei vertici della CTR. La pendenza è misurata su 40 m, e le brevi pause tra due rampe vengono assorbite per evitare colori intermittenti. Le soglie si cambiano nell'enum `Grade`.

## Quota di un punto

`Elevation.at` restituisce i metri, o `null` dove il dato manca. Senza rete e fuori dalle zone scaricate lancia `TileException`.

## Percorsi

`MapPage` conserva la bozza `RoutePlan` e gestisce i tocchi entro 22 pixel dal vertice più vicino. L’editor sospende l’inseguimento GPS. `RouteLayer` disegna la traccia e `RouteEditor` gestisce comandi, selettore di file e profilo. La cronologia conserva al massimo 50 modifiche in memoria.

`readPlans` accetta tracce e rotte GPX. L’utente sceglie una traccia alla volta. L’esportazione scrive solo il percorso corrente, con le quote e gli orari originali dei vertici invariati. I waypoint e le altre tracce del file sorgente restano fuori dal nuovo file.

`sampleProfile` usa le quote importate e campiona il terreno fra vertici senza quota con un passo di almeno 30 m. L’asse orizzontale misura la distanza cumulata. Il grafico lascia interruzioni dove mancano dati e mostra i dislivelli solo con copertura completa. Il campionamento non modifica la traccia esportata.

## Archivio locale dei percorsi

`RouteLibrary` conserva un GPX indipendente per percorso in `routes/` nella cartella dati dell’app. L’ID nel nome del file resta stabile quando si cambia il nome visualizzato. La scrittura avviene su un file temporaneo che sostituisce la copia precedente solo a operazione ultimata. All’avvio un isolate legge la raccolta, ordinata per modifica più recente. I file illeggibili sono segnalati e conservati.

`RouteLibraryPage` offre ricerca, importazione di una traccia alla volta, gestione e accesso al profilo. L’editor usa una cronologia nuova per ogni apertura. Uscendo con modifiche si può salvare, scartare o continuare. I file originali restano separati. La raccolta è locale al dispositivo, senza sincronizzazione. Per una copia esterna occorre esportare un GPX.

`visibleRoute` in SharedPreferences memorizza l’ID visibile. Il salvataggio dall’editor mostra la traccia. La mappa principale la disegna in viola su bordo bianco, con partenza verde e arrivo rosso. Toccando il nome si inquadra la traccia e si sospende il centraggio GPS. Nascondere il percorso conserva il file. La guida lungo il percorso è prevista nella milestone 5.

## Trascinamento e sentieri

Il provider controlla le cancellazioni tra lettura e decodifica. Per la CTR raddoppia l’opacità nella copia in memoria, prima che Flutter la conservi nella cache. Il PNG su disco resta invariato. Le tile compaiono senza dissolvenza e Flutter Map precarica la corona adiacente predefinita.

`Nearby` mantiene gli elementi di un rettangolo più grande della vista. Nomi e POI conservano ordine e controlli di visibilità a ogni fotogramma. Il rettangolo si rinnova quando la vista ne esce, quando si ingrandisce molto o quando cambia la lista sorgente.

Dallo zoom 13 tutte le categorie di tracciati sono visibili. I tratti interni a una cella vengono uniti come prima. I tratti a cavallo dei bordi restano disponibili in ciascuna cella che li contiene. Prima di disegnare le linee, `uniqueTrails` elimina le copie usando l’identificativo ArcGIS e l’indice del tratto. Sono sufficienti i dati già scaricati.

## Zoom

Due dita permettono di ingrandire, ridurre e ruotare la mappa anche nello stesso gesto. Un gesto manuale interrompe l’inseguimento GPS. Con una posizione disponibile, il comando di centratura ripristina il nord in alto. Per il download offline si usa il rettangolo geografico che racchiude i quattro angoli della selezione.

`zoomUpdates` mantiene una coda separata per ogni livello raster. Durante lo zoom e la rotazione invia l’ultima vista ogni 90 ms. La fine del gesto e il trascinamento a scala costante aggiornano subito i caricamenti. Flutter Map continua a scalare le immagini disponibili. Lo spessore dei sentieri si aggiorna dopo 110 ms senza cambi di fascia, salvo quando servono nuove geometrie.

## Navigazione GPX in primo piano

Dopo «Mostra sulla mappa», il pulsante di avvio crea un Follower sul percorso visibile. MapPage elabora ogni nuova posizione attiva con accuratezza entro 60 m. La freccia indica un punto 50 m più avanti rispetto alla direzione di marcia. Trascinare sgancia solo la fotocamera. Terminare la guida lascia visibile il percorso.

Follower usa le distanze cumulative per cercare il segmento vicino al progresso precedente. Oltre 40 m più il margine GPS per due rilevazioni scatta un avviso, ripetibile dopo 20 secondi. Il canale Android it.ienemaps.app/alerts usa il volume delle notifiche. Disattivare il suono mantiene la vibrazione. La sessione resta in memoria e non registra in background.
