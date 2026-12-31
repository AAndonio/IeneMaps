# Roadmap

Aggiornata al 31 dicembre 2026. Una milestone inizia solo dopo che l'utente ha verificato la precedente.

| # | Milestone | Stato |
|---|---|---|
| 1 | Mappa e GPS | Approvata |
| 2 | Zone offline e difficoltà | Approvata |
| 3 | Punti di interesse e quote | Consegnata, in attesa di verifica |
| 4 | Percorsi | Da fare |
| 5 | In moto | Da fare |
| 6 | Rifinitura | Da fare |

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

Già pronti: `lib/core/gpx.dart` e `lib/map/elevation.dart`.

## 5. In moto

- Segui traccia, con avviso di fuori percorso
- Registrazione della traccia a schermo spento
- Punti personali con foto
- Uso con i guanti

Già pronto: `lib/core/follow.dart`.

## 6. Rifinitura

- Prova sul campo
- Versione Windows
- Firma definitiva dell'APK (oggi usa la chiave di debug)
- Verifica della licenza delle ortofoto prima di distribuire l'app

## Da verificare su un telefono reale

- Rotazione della iena in movimento: l'emulatore non fornisce una direzione attendibile
- Download di una zona grande: provati 62 MB, non i circa 760 MB di Campagna con i comuni confinanti

## Decisioni prese

- Percorsi solo manuali, nessun calcolo automatico.
- Le zone offline le sceglie l'utente.
- Il desktop serve a pianificare.
- Google Maps escluso, sia come sfondo sia come pulsante "Apri in Google Maps".
