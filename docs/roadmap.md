# Roadmap

Aggiornata al 31 dicembre 2026. Una milestone inizia solo dopo che l'utente ha verificato la precedente.

| # | Milestone | Stato |
|---|---|---|
| 1 | Mappa e GPS | Approvata |
| 2 | Zone offline e difficoltà | Approvata |
| 3 | Punti di interesse e quote | Approvata |
| 4 | Percorsi | Funzionalità verificate dall’utente |
| 4.1 | Fluidità e continuità dei sentieri | Prestazioni verificate, continuità dei sentieri da confermare |
| 4.2 | Gesti sulla mappa e tracciati CTR | Gesti verificati, versione senza OSM da provare |
| 4.3 | I miei percorsi | Consegnata, in attesa di verifica |
| 5 | In moto | 5.1 in verifica su Android |
| 6 | Rifinitura | Da fare |
| 7 | Versione iOS | Da fare |

## 1. Mappa e GPS

- CTR 2020, ortofoto AGEA 2020 e vista combinata; rilievo ombreggiato da lontano
- Posizione e direzione di marcia
- Strade asfaltate, sterrati e sentieri evidenziati
- Nomi di comuni, frazioni e monti anche da lontano

## 2. Zone offline e difficoltà

- Download per comuni (con i confinanti) o per riquadro, con peso previsto
- Ripresa automatica se cade la rete
- Sterrati e sentieri colorati per pendenza: soglie 10, 20 e 30%
- Logo e iena come indicatore di posizione

## 3. Punti di interesse e quote

- Acqua, carburante, soccorso, campeggi e luoghi notevoli
- Quota del terreno, anche offline
- Selezione di un punto e copia delle coordinate

## 4. Percorsi

- Creazione e modifica manuale, su telefono e desktop
- Profilo altimetrico
- Importazione ed esportazione GPX

Dalla 4.3 si può salvare il percorso nella raccolta locale ed esportarne una copia GPX.

## 4.1. Fluidità e continuità dei sentieri

- Ridurre il lavoro durante il trascinamento offline con CTR e ortofoto.
- Accorpare i caricamenti durante lo zoom continuo.
- Mostrare sentieri e mulattiere dallo zoom 13, anche quando il punto iniziale esce dalle celle caricate.
- Fluidità confermata dall’utente. Resta da controllare la continuità dei sentieri ai cambi di zoom.

## 4.2. Gesti sulla mappa e tracciati CTR

- Zoom e rotazione con due dita, senza pulsanti di zoom.
- Tracciati della CTR regionale con colorazione per tipo o pendenza.
- Integrazione OpenStreetMap sospesa su richiesta dell’utente. Il branch `milestone/4.2-osm` conserva la versione precedente.

## 4.3. I miei percorsi

- Creare un percorso o importare una traccia GPX. Salvarla con un nome nella raccolta locale.
- Cercare, rinominare, modificare, esportare ed eliminare con conferma. Consultare il profilo altimetrico.
- Mostrare un percorso alla volta sulla mappa principale, inquadrarlo e nasconderlo. Ricordare la scelta al riavvio.
- I GPX esportati prima della 4.3 si aggiungono con Importa GPX. Le vecchie bozze non salvate erano solo in memoria.

## 5. In moto

- 5.1 Navigazione GPX in primo piano su Android, in verifica. Avanzamento, direzione, distanza residua e avvisi di fuori traccia.
- 5.2 Registrazione della traccia a schermo spento
- 5.3 Punti personali con foto
- 5.4 Uso con i guanti

## 6. Rifinitura

- Prova sul campo
- Versione Windows
- Firma definitiva dell'APK (oggi usa la chiave di debug)
- Verifica della licenza delle ortofoto prima di distribuire l'app

## 7. Versione iOS

- Progetto `ios/`, oggi assente, con nome, icone e testi dei permessi di posizione
- Lettura del GPS in Swift: `GpsController` usa il canale nativo `it.ienemaps.app/gps`, che esiste solo per Android, e fuori da Android disattiva il GPS
- Funzioni in moto su iOS: registrazione a schermo spento, avvisi sonori e foto
- Workflow GitHub Actions su runner macOS: analisi, test e build senza firma, con l'IPA scaricabile come artefatto
- Installazione su iPhone reali tramite sideloading: l'IPA viene firmato al momento dell'installazione con l'Apple ID di chi prova
- Guida in `docs/` per scaricare, installare e rinnovare l'app

Da tenere presente:

- Firma per le prove: Apple ID gratuito con SideStore. Dura 7 giorni e si rinnova dal telefono; il rinnovo automatico può saltare, quindi va controllato prima di ogni uscita. Non disinstallare l'app per rinnovarla: si perdono zone e percorsi salvati.
- Se l'app va al gruppo: account Apple Developer (99 $ l'anno), con firma valida fino a 1 anno e fino a 100 iPhone registrati. TestFlight è più comodo, ma ogni build scade dopo 90 giorni.
- Nessuna credenziale Apple nel repository o nei segreti di GitHub: la firma avviene fuori dalla build.
- Il repository è pubblico, quindi i runner standard di GitHub, macOS compreso, sono gratuiti. Se diventasse privato, il piano gratuito coprirebbe circa 190 minuti macOS al mese ([tariffe](https://docs.github.com/en/billing/reference/actions-runner-pricing), dicembre 2026).
- Build avviata a mano o su tag, non a ogni push. Gli IPA prodotti sono scaricabili da chiunque abbia un account GitHub.

Da decidere all'inizio della milestone: versione minima di iOS e iPhone disponibili per le prove.

## Da verificare su un telefono reale

- Rotazione della iena in movimento: l'emulatore non fornisce una direzione attendibile
- Download di una zona grande: provati 62 MB, non i circa 760 MB di Campagna con i comuni confinanti

## Decisioni prese

- Percorsi solo manuali, nessun calcolo automatico.
- Le zone offline le sceglie l'utente.
- Il desktop serve a pianificare.
- iOS: build con GitHub Actions e prove su dispositivi reali tramite sideloading (SideStore), senza App Store. Account Apple a pagamento solo se l'app va al gruppo.
- Google Maps escluso, sia come sfondo sia come pulsante "Apri in Google Maps".
