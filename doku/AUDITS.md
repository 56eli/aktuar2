[← README](../README.md)

<a id="stufe-2-audits-und-befunde"></a>
## Stufe 2: Audits und Befunde

### Prüfgegenstand und Runden

Geprüft wurde `sicr` 1.1.1 (Commit `c0ad2ad`) vollständig mit allen 83 Funktionen
(77 exportiert, 6 intern) in 17 Quelldateien gegen den DAV-Ergebnisbericht vom 04.02.2025.
Die Prüfung war gestaffelt:

- **Runde 1 — eigene Prüfung:** Paperabgleich, Code-Review, testthat-Belege für jeden Fehler
  und lauffähige Korrekturen. Ergebnisse in [`analyse/`](../analyse/),
  [`befunde/`](../befunde/), [`verbesserungen/`](../verbesserungen/) und
  [`bericht/bericht.md`](../bericht/bericht.md) (PR
  [#1](https://github.com/56eli/aktuar2/pull/1)).
- **Runde 2 — unabhängige Gegenprüfung:** Gegenlesen jedes Befunds mit dem Auftrag zu
  widerlegen, inklusive Both-ways-Tests gegen Original, Korrektur und Mutanten; sie senkte
  sieben Schweregrade und widerlegte „Anhang D“ als Quelle der 46 Punkte. Siehe
  [`gegenpruefung/bericht.md`](../gegenpruefung/bericht.md),
  [`gegenpruefung/both_ways.csv`](../gegenpruefung/both_ways.csv),
  [`gegenpruefung/upstream.md`](../gegenpruefung/upstream.md),
  [`gegenpruefung/reproduktion.md`](../gegenpruefung/reproduktion.md) (PR
  [#3](https://github.com/56eli/aktuar2/pull/3)).
- **Runde 3 — unabhängige Nachprüfung:** eigene Skripte und Mutanten für strittige Punkte,
  Wirkungs- und Benchmark-Spannen aus fünf Läufen sowie 12 Verbesserungsmutanten. Siehe
  [`nachpruefung/bericht.md`](../nachpruefung/bericht.md) und
  [`nachpruefung/README.md`](../nachpruefung/README.md) (PR
  [#4](https://github.com/56eli/aktuar2/pull/4)).
- **Artefakt:** die selbstenthaltene HTML-Präsentation
  [`artefakt/sicr_methode.html`](../artefakt/sicr_methode.html) und die Zuordnung
  [`daten/befunde_methodenschritt.csv`](../daten/befunde_methodenschritt.csv) (PR
  [#5](https://github.com/56eli/aktuar2/pull/5)).

### Die acht hohen Befunde

Kein Befund ist kritisch; acht Fehler sind hoch und in realistischen Datenlagen oder bei
gesetzten Parametern reserve- oder auswertungsrelevant:

| ID | Betroffene Funktion | Befund und fachliche Folge | Messung (Beispieldaten) |
|---|---|---|---|
| [A-F01](../befunde/test-A-F01.R) | `generate_pools()` | Ausreißergrenzen werden bei Nachlaufpools erst nach der Hochskalierung angewandt; die wirksame Grenze ist um den Tail-Faktor zu streng | −2,9 bis −5,0 % Nachlaufpoolmasse (Grenzen 0/500 Tsd. bis 0/100 Tsd.) |
| [B-F01](../befunde/test-B-F01.R) | `expand_historic_indices()` | Historische Indizes werden nach Zeilenposition statt nach Kalenderjahr zugeordnet; unsortierte Reihen werden still verfälscht | 20,4 % der Jahre mit falschem Index (Permutation, Seed 42) |
| [C-F03](../befunde/test-C-F03.R) | `get_expected_ibnr_numbers()` | Exposure wird nach Zeilenposition statt nach Anfalljahr zugeordnet | 38,3 statt 43,9 erwartete IBNR-Schäden (Permutation, Seed 42) |
| [D-F03](../befunde/test-D-F03.R), [E-F02](../befunde/test-E-F02.R) | `compute_small_claims()`, `aggregate_large_claims_results()` | Quota-Share wird positions- statt anfalljahrabhängig zugeordnet; zwei IDs desselben Musters | 22 von 35 Anfalljahren falsch, bis 50 Prozentpunkte Abweichung |
| [D-F07](../befunde/test-D-F07.R) | `generate_small_claims_future_annuities()` | Künftige Basisrenten hängen vom gewählten Indexjahr ab (Faktor `I(Anfalljahr)/I(Indexjahr)`) | −10,6 % bei Indexjahr 2022 gegenüber 2018 |
| [E-F01](../befunde/test-E-F01.R) | `aggregate_large_claims_results()` | XL-Anteil der IBNR-Zeilen fehlt in `large_ceded_xl_payments`; die Nettoreserve ist zu hoch | 0 % im Standardbeispiel; mit Priorität 500 Tsd. −7,04 % zediertes XL, +2,91 % netto (n = 1) |
| [F-F01](../befunde/test-F-F01.R) | `backtesting_1y_per_reserve_class()`, `backtesting_1y_per_origin_year()` | Backtesting vergleicht nominale Prognose mit auf das Indexjahr deflationierten Ist-Werten | Faktor 1,0595 (+5,95 %) im Vignettenfall (Indexjahr 2022, Backtest 2023) |

Belege: [`befunde/test-<ID>.R`](../befunde/); Korrekturen: `verbesserungen/<ID>.R`. Die
Permutationszahlen zu B-F01, C-F03 und D-F03/E-F02 hängen von der Zeilenreihenfolge ab und
illustrieren den Mechanismus.

### Weitere Ergebnisse der Prüfrunden

- **Fehler:** 30 belegt (0 kritisch, 8 hoch, 17 mittel, 5 niedrig), jeder mit testthat-Test;
  die vollständige Tabelle, Wirkungsgrafik und Einzelheiten stehen in
  [`bericht/bericht.md`](../bericht/bericht.md).
- **Verbesserungen:** 12 Vorschläge mit Gleichheitstest; die 8 Effizienzvorschläge wurden
  zusätzlich mit `bench::mark` in fünf Läufen gemessen. Sechs sind 1,7–2,0× bis 8,2–11,4×
  schneller, zwei sind langsamer und nur Lesbarkeitsgewinn, vier haben keinen Benchmark;
  Details in [`bericht/bericht.md`](../bericht/bericht.md) und
  [`nachpruefung/bericht.md`](../nachpruefung/bericht.md).
- **Paperkonformität:** Von 46 eigenen Prüfpunkten (D.1–D.11 aus Kapitel 2; der DAV-Bericht
  hat keinen Anhang D) sind 31 konform, 10 durch einen belegten Fehler beeinträchtigt, 2
  methodisch abweichend (C-F05 im additiven Spätgroßschadenmodell, AAD/AAL in der
  Rückversicherung), 2 optional (Großschadenschwelle G, Ultimate-Backtesting) und 1 ohne
  Paperbezug (D.11.4). Die Matrix mit Codefundstellen steht in
  [`analyse/paper_abgleich.md`](../analyse/paper_abgleich.md).
- **Belastbarkeit:** Jeder Fehlertest ist grün, solange der Fehler in sicr 1.1.1 besteht, und
  prüft – wo vorhanden – zusätzlich die Korrektur. Die Both-ways-Prüfung hat alle 30 Fehler gegen
  Original, Korrektur und Mutant geprüft (30/30), die Nachprüfung wiederholte das mit eigenen
  Mutanten für 10 der 30 Fehler (10/10) und prüfte alle 12 Verbesserungen mit einem falschen
  `_v()`-Mutanten (12/12 erkannt). Die Testsuite umfasst 255 `test_that`-Blöcke mit 3421
  Erwartungen, alle grün; die GitHub-Action
  [`r-tests.yml`](../.github/workflows/r-tests.yml) führt Tests, Wächterprüfungen, das
  Rendern und die Node-Tests der Methodenseite bei jedem Push aus.
- **Grenzen:** Die Befunde gelten für sicr 1.1.1 (Commit `c0ad2ad`); neuere Versionen wurden
  nicht geprüft. Die Fehlertests nutzen kleine konstruierte Eingaben; die Wirkung auf eine
  echte Reserve ist nur für einige schwere Befunde auf den Beispieldaten beziffert. Die
  Korrekturen und Verbesserungen sind Einzelfunktionen, kein gepflegter Fork. Das Paper liegt
  aus urheberrechtlichen Gründen nicht im Repository.

### Empfehlungen

#### Für die Paketpflege

1. **D-F07, A-F01 und E-F01 zuerst beheben.** Sie wirken direkt auf Reserve oder Poolmasse;
   die Korrekturen liegen in `verbesserungen/D-F07.R`, `verbesserungen/A-F01.R` und
   `verbesserungen/E-F01.R`.
2. **Positionszuordnung durch `match()` ersetzen und Eingaben validieren.** B-F01, C-F03,
   D-F03 und E-F02 ordnen Daten nach Zeilenposition statt nach Jahr zu; bei unsortierter
   Eingabe entstehen ohne Meldung falsche Werte. Die Korrekturen folgen dem Muster, das sicr
   an anderer Stelle bereits nutzt.
3. **Backtesting und Sterbealter angleichen.** F-F01 nominal gegen nominal vergleichen (oder
   die Prognose auf das Indexjahr deflationieren); D-F01 bei bekannten Renten `q(x+1)`
   ansetzen.
4. **Systemische Muster an der Wurzel schließen.** `1:n`- und `2:(n-1)`-Schleifen gegen leere
   und einspaltige Eingaben absichern (B-F03, D-F04, D-F05, D-F06, E-F03, F-F03),
   Parameterprüfungen vervollständigen (B-F02, E-F04, E-F06, E-F07) und die
   Paper-Abweichungen C-F05 sowie AAD/AAL in der Rückversicherung schließen oder klar
   dokumentieren. Die Korrektur zu E-F07 weist RV-Datensätze mit AAD/AAL-Spalten ausdrücklich
   ab.

#### Für die Anwendung von sicr 1.1.1

- **Eingabedaten prüfen:** Indexreihen, Exposure und RV-Daten nach Anfalljahr sortieren und
  auf Vollständigkeit prüfen oder die `match()`-Korrekturen verwenden.
- **Rückversicherung:** Aggregate mit XL und Spätgroßschäden nicht ungeprüft verwenden
  (E-F01); die Quotenabgabe hängt bei unsortierten RV-Daten von der Zeilenposition ab (E-F02).
- **Indexierung und Renten:** Das Indexjahr fest dokumentieren; künftige Basisrenten sind in
  sicr 1.1.1 vom Indexjahr abhängig (D-F07). Die Sterbekonvention bekannter Renten (D-F01)
  gegen die Jahrgangsmethode prüfen.
- **Backtesting:** Prognose und Ist-Wert auf derselben Preisbasis vergleichen (F-F01).
- **Korrekturen:** Die Dateien in [`verbesserungen/`](../verbesserungen/) sind Einzelkorrekturen
  zum Nachvollziehen, kein gepflegter Fork. Gemeinsam laden lassen sie sich mit
  `source("verbesserungen/laden.R"); lade_korrekturen()`; zusammengeführte Funktionen,
  Validierung und AAD/AAL-Abgrenzung beschreibt
  [`verbesserungen/README.md`](../verbesserungen/README.md). Der Handoff für den Paketautor
  steht in [`gegenpruefung/upstream.md`](../gegenpruefung/upstream.md).
