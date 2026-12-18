# Stochastische Einzelschadenreservierung: Audit von sicr 1.1.1 und verbesserte Methode

Dieses Repository verfolgt zwei Ziele:

- **Prüfen:** Das R-Paket [sicr](https://github.com/dskowasch/sicr) in Version 1.1.1
  (Commit `c0ad2ad`) wird gegen den DAV-Ergebnisbericht [„Stochastische
  Einzelschadenreservierung“ vom 04.02.2025](https://aktuar.de/content/PDF/Fachwissen/2025-02-04_DAV_SV_EB_Stochastische_Einzelschadenreservierung.pdf)
  geprüft.
- **Weiterentwickeln:** Die Methode wird auf dieser Grundlage messbar verbessert.

`sicr` 1.1.1 selbst bleibt unverändert; Korrekturen, Diagnosen und Validierungen liegen als
dünne, nachvollziehbare R-Hülle im Repository. Die paperkonformen Defaults und die
bestätigten Owner-Entscheidungen werden nicht still geändert.

**Drei getrennte Oberflächen:** Der öffentliche, vereinfachte Rechner liegt unter
[56eli.github.io/aktuar2](https://56eli.github.io/aktuar2/) (GitHub Pages, rein
clientseitig, keine Realdaten). Der geschützte Dienst
[tanjaki.duckdns.org/sicr](https://tanjaki.duckdns.org/sicr/) (HTTP Basic Auth mit
per-IP-Login-Bremse, Zugang beim Betreiber) führt die unveränderte `sicr`-1.1.1-Pipeline
per webR/R im Browser aus, mit Parametern, CSV-Uploads (Trennzeichen `,`/`;`/Tab,
Dezimalzeichen passend zum Trennzeichen) und CSV-Exporten für Ergebnis, Methodendiagnose
und Backtest. Optionale, browser-adaptierte Methodendiagnose (M1/M1b) und
Backtest/Zählschicht (M3/M5/M6) aus diesem Repository sind illustrativ, nicht kalibriert,
lassen die Defaults unverändert und weisen getrennte Komponenten ohne Gesamtzahl aus. Ein
separater Empfänger nimmt optional echte Realdaten-Uploads an (hinter demselben Login-Gate,
1 GiB Gesamtvolumen, Uploads stoppen vor weniger als 1 GiB freiem Speicher, Aufbewahrung
bis zur manuellen Löschung durch den Betreiber, kein Backup); Rechen-Eingaben und
CSV-Uploads bleiben sonst im Browser. Servicevertrag und Teststand liegen im internen
botrunner-Betriebsrepo. Die in diesem Repository entwickelte Methode (M1–M6, M8-Evidenzprüfung,
Validierung, Realdaten-Checkliste und FR/Proxy-only-Kalibrierung) steht als R-Hülle in
[`methode/`](methode/README.md).

Dieses README führt in drei Stufen durch das Repository:

1. **[Stufe 1: Methode](#stufe-1-methode)** — was die Methode tut, welche Bausteine dazugekommen
   sind und wie man die verbesserte Methode aus R nutzt.
2. **[Stufe 2: Audits und Befunde](#stufe-2-audits-und-befunde)** — was die Prüfrunden gefunden
   haben, wie belastbar die Befunde sind und welche Empfehlungen daraus folgen.
3. **[Stufe 3: Ergänzungen seit PR #3](#stufe-3-ergänzungen-seit-pr-3)** — wie die Methode über
   die Versionen verbessert wurde und eine vollständige, verlinkte Liste aller Änderungen seit
   PR #3.

Dazu kommen im [Anhang](#anhang-aufbau-reproduktion-und-hinweise) Repository-Aufbau,
Reproduktionsbefehle, Kennungen und Lizenzhinweise.

## Ergebnis auf einen Blick

| | |
|---|---|
| Prüfgegenstand | sicr 1.1.1, Commit `c0ad2ad`; 83 Funktionen (77 exportiert, 6 intern) in 17 Dateien |
| Paperkonformität | 46 eigene Prüfpunkte, aus Kapitel 2 abgeleitet (der DAV-Bericht hat keinen Anhang D): 31 konform · 10 konform mit belegtem Fehler · 2 methodisch abweichend · 2 optional · 1 ohne Paperbezug · 0 fehlend |
| Befunde | 30 belegt: 0 kritisch · 8 hoch · 17 mittel · 5 niedrig |
| Wirkung (Beispieldaten) | A-F01 −2,9 bis −5,0 % Poolmasse · D-F01 +1,86 % Rentenzahlungen · D-F07 −10,6 % künftige Basisrenten · E-F01 −7,04 % zediertes XL / +2,91 % netto (Priorität 500 Tsd., n = 1) · F-F01 +5,95 % Ist-Wert im Vignettenfall |
| Verbesserungen | 12 Vorschläge: 6 messbar schneller (1,7–2,0× bis 8,2–11,4×), 2 langsamer (nur Lesbarkeit), 4 ohne Benchmark |
| Absicherung | 255 `test_that`-Blöcke mit 3420 Erwartungen, alle grün; 30/30 Befunde both-ways geprüft (Original, Korrektur, Mutant), davon 10/10 unabhängig gestichprobt; 12/12 Verbesserungsmutanten erkannt; CI mit Render-, Wächter- und Seitenprüfungen |
| Methode | M1–M6, M8-Evidenzprüfung und Validierung als optionale Hülle um sicr 1.1.1; paperkonforme Defaults, bestätigte Owner-Entscheidungen; M3–M6 auf dem öffentlichen CASdatasets-Feuerbestand als FR/Proxy-only kalibriert, deutsche Realdaten weiterhin zurückgestellt |

**→ [Vollständiger Prüfbericht](bericht/bericht.md)** ·
**[Präsentation (HTML, offline nutzbar)](artefakt/sicr_methode.html)** ·
**[Interaktiver Rechner (GitHub Pages)](https://56eli.github.io/aktuar2/)** ·
**[Befunde für den Paketautor (Handoff)](gegenpruefung/upstream.md)**

<a id="stufe-1-methode"></a>
## Stufe 1: Methode

### Was sicr 1.1.1 tut

Die Skowasch-Methode modelliert die Einzelschadenreservierung nicht nur mit einer
Punktschätzung, sondern als Verteilung über simulierte Schadenverläufe. Die Kette folgt dem
DAV-Ergebnisbericht und ist in [`analyse/paper_abgleich.md`](analyse/paper_abgleich.md) Punkt
für Punkt dokumentiert:

1. **Datenaufbereitung:** Schadendaten, historische Indizes, Exposure, Rentenbestände,
   Sterbetafel/Altersverschiebung und Rückversicherungsprogramm werden validiert und in
   Dreiecke, Pools und Erwartungsmatrizen überführt.
2. **Pools und Parameter:** Je Abwicklungsjahr und Reserveklasse entstehen Schadenpools;
   Großschäden, Spätgroßschäden (IBNR) und Renten werden getrennt behandelt. Parameter wie
   Großschadenschwelle `G`, Nachlauf `M`/`T`, Ausreißergrenzen, Indexjahr und Historienfenster
   steuern die Rechnung.
3. **Simulation:** Für jede Realisation werden Schadenpfade, Pools, Spätgroßschadenzahlen,
   Renten, Rückversicherung (Quote und XL) und die Indexierung gezogen; der lineare
   Nachlauf bildet den Übergang in die Zukunft.
4. **Auswertung und Backtesting:** Aggregation zu brutto/zediert/netto, Vergleich mit
   Benchmarks und eigene Historie, Verteilungsabdeckung, Szenarien und Sensitivitäten.

`sicr` 1.1.1 setzt diese Methode im Kern paperkonform um; die Prüfung fand aber 30 belegte
Fehler (acht davon hoch) und 12 Verbesserungsmöglichkeiten (Details in
[Stufe 2](#stufe-2-audits-und-befunde)). Die Quelldateien und die Vignette von `sicr` 1.1.1
(Commit `c0ad2ad`) liegen nicht in diesem Repository; Dateinamen, Vignettenverweise und
Zeilenangaben in Analysen und Tests beziehen sich auf dessen Quellcode
([`R/`](https://github.com/dskowasch/sicr/tree/c0ad2ad/R), `vignettes/`).

### Bausteine der verbesserten Methode

Alle Bausteine sind optionale Hüllen um unverändertes `sicr` 1.1.1; die Defaults und
Rückgabeverträge des Pakets bleiben paperkonform. Übersicht, Messungen und Grenzen stehen
in [`methode/README.md`](methode/README.md), die Priorisierung in
[`analyse/empfehlungen_methode.md`](analyse/empfehlungen_methode.md).

| Baustein | Was er hinzufügt | Datei / Doku |
|---|---|---|
| **Korrekturen** | 30 belegte Fehler als ladbare Korrekturen `<name>_v()`; gemeinsame Fassung je Funktion, Laden über `laden.R` | [`verbesserungen/README.md`](verbesserungen/README.md), [`verbesserungen/laden.R`](verbesserungen/laden.R) |
| **M1** | Realisationsausgabe, Quantile/VaR/TVaR, Unterdeckungswahrscheinlichkeit, Monte-Carlo-Fehler | [`methode/M1.R`](methode/M1.R) |
| **M1b** | äußerer Schaden-Bootstrap (optional nach Kalenderjahr-Kohorte) und Szenario-Ensemble, Komponenten getrennt ausgewiesen | [`methode/M1b.R`](methode/M1b.R), [`methode/M1_Regeln.md`](methode/M1_Regeln.md) |
| **M2** | Pooldiagnose (Besetzung, Zusammensetzung, Parameterstand) und Szenario-/Tornado-Hülle mit gekoppelten Seeds | [`methode/M2.R`](methode/M2.R) |
| **M3** | Ultimate-Backtesting, Kalibrierung der Benchmark aus eigener Historie, Verteilungsabdeckung (Überdeckung, PIT, CRPS) | [`methode/M3.R`](methode/M3.R) |
| **M4** | Poolstabilität: IBNR-/Pretail-/Nachlaufbündelung fest oder adaptiv, gekürzte Historien, Schätzung des Jahres des Großwerdens, optionales EB-Pooling mit Pooling-Unsicherheit | [`methode/M4.R`](methode/M4.R), [`methode/M4_AltSchaeden.md`](methode/M4_AltSchaeden.md) |
| **M5** | Nachlauf-/Sterblichkeitsszenarien, optionale getrennte Renten-Nachlauf-Sensitivität, Generationstafel, Kalibrierungsdiagnose, Zeitreihe über Bewertungsstichtage mit Drift-Hinweis | [`methode/M5.R`](methode/M5.R), [`methode/M5_Entscheidung.md`](methode/M5_Entscheidung.md) |
| **M6** | stochastische Zählschicht für Spätgroßschadenzahlen (Poisson/Negativ-Binomial/Bootstrap), `alpha`-MLE, Zellbündelung, M3-Validierung, Kalibrierungsdiagnose | [`methode/M6.R`](methode/M6.R), [`methode/M6_Kalibrierung.md`](methode/M6_Kalibrierung.md) |
| **Standardlauf** | `sicr_standard_report()` führt M1/M1b, M2 und optional M3/M5-Backtest maschinenlesbar zusammen, `sicr_standard_write()` schreibt CSVs | [`methode/Standard.R`](methode/Standard.R) |
| **Validierung** | `sicr_validate()` prüft Jahreszuordnung, Exposure, G gegen RV-Priorität, M/T-Konsistenz, bestehende Eingabeprüfungen und Reconciliation Brutto = Zediert + Netto | [`methode/Validierung.R`](methode/Validierung.R) |
| **E2E-Validierung** | synthetischer Gamma-DGP mit bekannter Wahrheit, Normalisierung, Permutations- und Failure-Injection-Prüfung, Bias-/Abdeckungs-/SBC-Lauf | [`methode/E2E.R`](methode/E2E.R) |
| **M8-Evidenzprüfung** | Prüfung auf gemeinsame Kalenderjahr-Effekte in M1-/M3-Residuen; keine belastbare Evidenz auf Beispiel-/synthetischen Daten, daher keine gemeinsamen Schocks und keine Default-Änderung | [`methode/M8.R`](methode/M8.R), [`methode/M8_Evidenz.md`](methode/M8_Evidenz.md) |
| **Realdaten** | FR/Proxy-only-Kalibrierungslauf M3–M6 auf dem öffentlichen CASdatasets-Feuerbestand, deutsche Realkalibrierung zurückgestellt, geprüfter `/sicr`-Testdienst und Datenanforderungs-Checkliste | [`methode/Realdaten.md`](methode/Realdaten.md), [`methode/Realdaten_Kalibrierung.R`](methode/Realdaten_Kalibrierung.R), [`methode/Realdaten_Anforderung.md`](methode/Realdaten_Anforderung.md) |

Owner-Entscheidungen vom 2026-12-16: M1 E1–E3, M4 Alt-Schäden, M5 und M6 sind jeweils mit
Option A bestätigt; die paperkonformen Defaults bleiben unverändert, eine kombinierte
Unsicherheitsausgabe ist nicht implementiert. Der öffentliche CASdatasets-Feuerbestand
(`freclaimset3fire9207`, 58.056 französische kommerzielle Schäden 1992–2007) wurde im
geschützten `/sicr`-Dienst konvertiert und mit deutschen CPI-/GDV-Proxy-Indizes/-Exposure
sowie deaktivierten Renten/RV getestet; für M3–M6 liegt ein reproduzierbarer
**FR/Proxy-only**-Kalibrierungslauf mit 18 kleinen Ergebnis-CSVs vor
([`methode/Realdaten.md`](methode/Realdaten.md); Rohdaten werden nicht committet). Das ist
keine deutsche Realkalibrierung: deutsche Einzelschäden, individuelle Renten/Sterblichkeit
und echte Rückversicherung bleiben zurückgestellt, bis der Owner geeignete Bestände liefert
oder ein lizenzkompatibler Bestand vorliegt; die
[Datenanforderungs-Checkliste](methode/Realdaten_Anforderung.md) nennt Felder, Schemata und
Vorgaben. Punkte 9–11 aus [Issue #25](https://github.com/56eli/aktuar2/issues/25) bleiben
ohne Evidenz bzw. Bedarf zurückgestellt.

### Die Methode in R nutzen

Die Korrekturen lassen sich gebündelt laden; die Methodenbausteine werden wie in
[`methode/README.md`](methode/README.md) beschrieben geladen. `base` ist die benannte
Eingabeliste. Ihre Felder sind in [`methode/README.md`](methode/README.md) und der
[Datenanforderungs-Checkliste](methode/Realdaten_Anforderung.md) beschrieben; ein
vollständiges Beispiel steht in [`skripte/methode_standard.R`](skripte/methode_standard.R).
Ein Minimalbeispiel aus der Repo-Wurzel:

```r
# Paket und Korrekturen für sicr 1.1.1 laden (kein Fork, nur laufende Korrekturen)
library(sicr)
source("verbesserungen/laden.R")
lade_korrekturen()

# Eingabe prüfen und Standardlauf M1 + M2 (optional mit M3/M5-Backtest) ausführen
source("methode/Validierung.R")
source("methode/Standard.R")
validierung <- sicr_validate(base)
bericht <- sicr_standard_report(
   base, n = 5, n_boot = 5, n_scenario = 2,
   seed = 12345, process_seed = 12345, scenario_seed = 12345
)
bericht$risk_measures
bericht$diagnostics$occupancy
```

Für die Diagnosen M3–M6 und M8 stehen eigene Skripte bereit: `skripte/methode_m3.R`,
`skripte/methode_m4.R`, `skripte/methode_m4_adaptive.R`, `skripte/methode_m4_eb.R`,
`skripte/methode_m5.R`, `skripte/methode_m5_backtest.R`,
`skripte/methode_m5_kalibrierung.R`, `skripte/methode_m6.R`,
`skripte/methode_m6_backtest.R`, `skripte/methode_m6_kalibrierung.R` und
`skripte/methode_m8.R`; der FR/Proxy-only-Kalibrierungslauf liegt in
`skripte/methode_kalibrierung_casdatasets.R` (Eingaben nicht im Repository). Die
vollständigen Befehle stehen im [Anhang](#reproduzieren). Die Both-ways-Rohdaten wertet
`gegenpruefung/skripte/both_ways_auswerten.R` in reinem R aus.

### Interaktive Methodenseite (GitHub Pages)

Für eigene Eingabewerte im Browser gibt es die statische, selbstenthaltene Seite
[`docs/index.html`](docs/index.html), erreichbar unter
[https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/). Sie rechnet eine
vereinfachte, illustrative Erwartungskette für Ultimate, Best Estimate und
Rückversicherung sowie eine geseedete Monte-Carlo-Schicht mit Mittelwert, Quantilen, VaR,
TVaR und Unterdeckungswahrscheinlichkeit für brutto, zediert und netto. Damit greift sie
die Ideen von M1 (Verteilung und Risikomaße), M5 (Renten-/Sterblichkeitsdauer) und M6
(Poisson-Schadenzahl) auf. Sie ist **kein Ersatz für `sicr` 1.1.1 oder die R-Hülle** in
diesem Repository: Dreiecke, Pools, Reserveklassen, IBNR-Modell, Backtesting, Bootstrap
und Szenario-Ensemble werden nicht nachgebildet. Annahmen, Formeln, Abgrenzung und
dokumentierte Rechenbeispiele stehen in [`docs/README.md`](docs/README.md); die Tests
laufen mit `node --test tests/site/methode.test.cjs` und
`Rscript skripte/einzeltest.R tests/methode/test-Seite.R`.

Der geschützte Dienst [https://tanjaki.duckdns.org/sicr/](https://tanjaki.duckdns.org/sicr/)
führt dagegen die unveränderte vendored `sicr`-1.1.1-Pipeline per webR/R im Browser aus:
mit Parametern, CSV-Uploads (Semikolon bindet Dezimalkomma, Komma/Tab Dezimalpunkt;
Werte außerhalb der Dateikonvention werden abgelehnt) und CSV-Exporten für Ergebnis,
Methodendiagnose und Backtest (deutsches Excel-Format; das Ergebnis-CSV enthält auch die
R-Hinweise). Optional laufen im Browser die aus diesem Repository adaptierte
Methodendiagnose (M1/M1b: Prozessverteilung, Parameter-Bootstrap, Szenario-Ensemble und
Tornado) und der opt-in Backtest mit Zählschicht (M3/M5/M6: Abdeckung, Ultimate-Vergleich,
Überdispersionsprüfung und IBNR-Zellabdeckung) mit begrenzten Läufen; beide sind
illustrativ und nicht kalibriert, ändern keine Defaults und weisen getrennte Komponenten
ohne kombinierte Gesamtzahl aus. Realdaten-Uploads nimmt ein separater Empfänger hinter
demselben HTTP-Basic-Auth-Gate an (10 Fehlversuche je 24 h und IP, 24-h-Bann, vierter Bann
permanent; 1 GiB Gesamtvolumen, Uploads stoppen vor weniger als 1 GiB freiem Speicher,
Aufbewahrung bis zur Löschung durch den Betreiber, kein Backup); er ist kein Teil dieser
statischen Seite und nicht mit dem öffentlichen GitHub-Pages-Rechner zu verwechseln.
Der geprüfte Realdatenstand (CASdatasets `freclaimset3fire9207`, französische kommerzielle
Feuerdaten 1992–2007, Proxy-Indizes, ohne Renten/RV), der FR/Proxy-only-Kalibrierungslauf für
M3–M6 und die offenen Grenzen stehen in [`methode/Realdaten.md`](methode/Realdaten.md).

<a id="stufe-2-audits-und-befunde"></a>
## Stufe 2: Audits und Befunde

### Prüfgegenstand und Runden

Geprüft wurde `sicr` 1.1.1 (Commit `c0ad2ad`) vollständig mit allen 83 Funktionen
(77 exportiert, 6 intern) in 17 Quelldateien gegen den DAV-Ergebnisbericht vom 04.02.2025.
Die Prüfung war gestaffelt:

- **Runde 1 — eigene Prüfung:** Paperabgleich, Code-Review, testthat-Belege für jeden Fehler
  und lauffähige Korrekturen. Ergebnisse in [`analyse/`](analyse/),
  [`befunde/`](befunde/), [`verbesserungen/`](verbesserungen/) und
  [`bericht/bericht.md`](bericht/bericht.md) (PR
  [#1](https://github.com/56eli/aktuar2/pull/1)).
- **Runde 2 — unabhängige Gegenprüfung:** Gegenlesen jedes Befunds mit dem Auftrag zu
  widerlegen, inklusive Both-ways-Tests gegen Original, Korrektur und Mutanten; sie senkte
  sieben Schweregrade und widerlegte „Anhang D“ als Quelle der 46 Punkte. Siehe
  [`gegenpruefung/bericht.md`](gegenpruefung/bericht.md),
  [`gegenpruefung/both_ways.csv`](gegenpruefung/both_ways.csv),
  [`gegenpruefung/upstream.md`](gegenpruefung/upstream.md),
  [`gegenpruefung/reproduktion.md`](gegenpruefung/reproduktion.md) (PR
  [#3](https://github.com/56eli/aktuar2/pull/3)).
- **Runde 3 — unabhängige Nachprüfung:** eigene Skripte und Mutanten für strittige Punkte,
  Wirkungs- und Benchmark-Spannen aus fünf Läufen sowie 12 Verbesserungsmutanten. Siehe
  [`nachpruefung/bericht.md`](nachpruefung/bericht.md) und
  [`nachpruefung/README.md`](nachpruefung/README.md) (PR
  [#4](https://github.com/56eli/aktuar2/pull/4)).
- **Artefakt:** die selbstenthaltene HTML-Präsentation
  [`artefakt/sicr_methode.html`](artefakt/sicr_methode.html) und die Zuordnung
  [`daten/befunde_methodenschritt.csv`](daten/befunde_methodenschritt.csv) (PR
  [#5](https://github.com/56eli/aktuar2/pull/5)).

### Die acht hohen Befunde

Kein Befund ist kritisch; acht Fehler sind hoch und in realistischen Datenlagen oder bei
gesetzten Parametern reserve- oder auswertungsrelevant:

| ID | Betroffene Funktion | Befund und fachliche Folge | Messung (Beispieldaten) |
|---|---|---|---|
| [A-F01](befunde/test-A-F01.R) | `generate_pools()` | Ausreißergrenzen werden bei Nachlaufpools erst nach der Hochskalierung angewandt; die wirksame Grenze ist um den Tail-Faktor zu streng | −2,9 bis −5,0 % Nachlaufpoolmasse (Grenzen 0/500 Tsd. bis 0/100 Tsd.) |
| [B-F01](befunde/test-B-F01.R) | `expand_historic_indices()` | Historische Indizes werden nach Zeilenposition statt nach Kalenderjahr zugeordnet; unsortierte Reihen werden still verfälscht | 20,4 % der Jahre mit falschem Index (Permutation, Seed 42) |
| [C-F03](befunde/test-C-F03.R) | `get_expected_ibnr_numbers()` | Exposure wird nach Zeilenposition statt nach Anfalljahr zugeordnet | 38,3 statt 43,9 erwartete IBNR-Schäden (Permutation, Seed 42) |
| [D-F03](befunde/test-D-F03.R), [E-F02](befunde/test-E-F02.R) | `compute_small_claims()`, `aggregate_large_claims_results()` | Quota-Share wird positions- statt anfalljahrabhängig zugeordnet; zwei IDs desselben Musters | 22 von 35 Anfalljahren falsch, bis 50 Prozentpunkte Abweichung |
| [D-F07](befunde/test-D-F07.R) | `generate_small_claims_future_annuities()` | Künftige Basisrenten hängen vom gewählten Indexjahr ab (Faktor `I(Anfalljahr)/I(Indexjahr)`) | −10,6 % bei Indexjahr 2022 gegenüber 2018 |
| [E-F01](befunde/test-E-F01.R) | `aggregate_large_claims_results()` | XL-Anteil der IBNR-Zeilen fehlt in `large_ceded_xl_payments`; die Nettoreserve ist zu hoch | 0 % im Standardbeispiel; mit Priorität 500 Tsd. −7,04 % zediertes XL, +2,91 % netto (n = 1) |
| [F-F01](befunde/test-F-F01.R) | `backtesting_1y_per_reserve_class()`, `backtesting_1y_per_origin_year()` | Backtesting vergleicht nominale Prognose mit auf das Indexjahr deflationierten Ist-Werten | Faktor 1,0595 (+5,95 %) im Vignettenfall (Indexjahr 2022, Backtest 2023) |

Belege: [`befunde/test-<ID>.R`](befunde/); Korrekturen: `verbesserungen/<ID>.R`. Die
Permutationszahlen zu B-F01, C-F03 und D-F03/E-F02 hängen von der Zeilenreihenfolge ab und
illustrieren den Mechanismus.

### Weitere Ergebnisse der Prüfrunden

- **Fehler:** 30 belegt (0 kritisch, 8 hoch, 17 mittel, 5 niedrig), jeder mit testthat-Test;
  die vollständige Tabelle, Wirkungsgrafik und Einzelheiten stehen in
  [`bericht/bericht.md`](bericht/bericht.md).
- **Verbesserungen:** 12 Vorschläge mit Gleichheitstest; die 8 Effizienzvorschläge wurden
  zusätzlich mit `bench::mark` in fünf Läufen gemessen. Sechs sind 1,7–2,0× bis 8,2–11,4×
  schneller, zwei sind langsamer und nur Lesbarkeitsgewinn, vier haben keinen Benchmark;
  Details in [`bericht/bericht.md`](bericht/bericht.md) und
  [`nachpruefung/bericht.md`](nachpruefung/bericht.md).
- **Paperkonformität:** Von 46 eigenen Prüfpunkten (D.1–D.11 aus Kapitel 2; der DAV-Bericht
  hat keinen Anhang D) sind 31 konform, 10 durch einen belegten Fehler beeinträchtigt, 2
  methodisch abweichend (C-F05 im additiven Spätgroßschadenmodell, AAD/AAL in der
  Rückversicherung), 2 optional (Großschadenschwelle G, Ultimate-Backtesting) und 1 ohne
  Paperbezug (D.11.4). Die Matrix mit Codefundstellen steht in
  [`analyse/paper_abgleich.md`](analyse/paper_abgleich.md).
- **Belastbarkeit:** Jeder Fehlertest ist grün, solange der Fehler in sicr 1.1.1 besteht, und
  prüft – wo vorhanden – zusätzlich die Korrektur. Die Both-ways-Prüfung hat alle 30 Fehler gegen
  Original, Korrektur und Mutant geprüft (30/30), die Nachprüfung wiederholte das mit eigenen
  Mutanten für 10 der 30 Fehler (10/10) und prüfte alle 12 Verbesserungen mit einem falschen
  `_v()`-Mutanten (12/12 erkannt). Die Testsuite umfasst 255 `test_that`-Blöcke mit 3420
  Erwartungen, alle grün; die GitHub-Action
  [`r-tests.yml`](.github/workflows/r-tests.yml) führt Tests, Wächterprüfungen, das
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
- **Korrekturen:** Die Dateien in [`verbesserungen/`](verbesserungen/) sind Einzelkorrekturen
  zum Nachvollziehen, kein gepflegter Fork. Gemeinsam laden lassen sie sich mit
  `source("verbesserungen/laden.R"); lade_korrekturen()`; zusammengeführte Funktionen,
  Validierung und AAD/AAL-Abgrenzung beschreibt
  [`verbesserungen/README.md`](verbesserungen/README.md). Der Handoff für den Paketautor
  steht in [`gegenpruefung/upstream.md`](gegenpruefung/upstream.md).

<a id="stufe-3-ergänzungen-seit-pr-3"></a>
## Stufe 3: Ergänzungen seit PR #3

### Wie die Methode über die Versionen besser wurde

Die Entwicklung lässt sich in vier Stände fassen. Jeder Stand beantwortet eine andere Frage:
Was rechnet `sicr`? Wo rechnet es falsch? Welche Unsicherheit und Diagnostik fehlt? Was hat
der Owner entschieden, was liefert ein öffentlicher Proxy-Bestand und was braucht weiterhin
reale deutsche Daten?

**1. Ausgangsstand — sicr 1.1.1 (Commit `c0ad2ad`).** Das Paket implementiert die
Skowasch-Methode paperkonform im Kern, aber nur als Punkt- und Realisationsrechnung mit
wenigen Eingabeprüfungen: 83 Funktionen, 76 `test_that`-Blöcke mit 200 Erwartungen im
ersten Stand (PR [#1](https://github.com/56eli/aktuar2/pull/1)), 30 belegte Fehler (8 hoch)
und 12 Verbesserungsvorschläge. Risikomaße, Pooldiagnostik, Ultimate-Backtesting,
Verteilungsabdeckung, Poolstabilität, Nachlaufkalibrierung und stochastische
Spätgroßschadenzahlen fehlen oder sind nur ansatzweise vorhanden.

**2. Befunde und Korrekturen (PRs #3–#9).** Die unabhängige Gegenprüfung (PR
[#3](https://github.com/56eli/aktuar2/pull/3)) und die Nachprüfung (PR
[#4](https://github.com/56eli/aktuar2/pull/4)) machten aus dem Audit einen belastbaren
Befundstand: Both-ways 30/30, unabhängige Mutanten 10/10, Verbesserungsmutanten 12/12. Die
Korrekturen wurden je Funktion zusammengeführt (`verbesserungen/README.md`, `laden.R`, PR
[#8](https://github.com/56eli/aktuar2/pull/8)); die Wirkung der schweren Befunde ist auf
den Beispieldaten beziffert (A-F01 −2,9 bis −5,0 % Poolmasse, D-F01 +1,86 %
Rentenzahlungen, D-F07 −10,6 % künftige Basisrenten, E-F01 −7,04 % zediertes XL / +2,91 %
netto, F-F01 +5,95 %). Die Effizienzvorschläge sparen bei C-V02 8,2–11,4×, E-V01 6,4–6,6×,
D-V01 3,1–4,4× und F-V01 2,2–2,5× Zeit; A-V02 und B-V02 sind langsamer und nur
Lesbarkeitsgewinn. Dazu kamen reproduzierbare CI mit Render-/Wächterprüfungen (PR
[#6](https://github.com/56eli/aktuar2/pull/6)) und die selbstenthaltene Präsentation (PR
[#5](https://github.com/56eli/aktuar2/pull/5)).

**3. M1–M6, Validierung und E2E (PRs #10–#41).** Die Empfehlungsliste (PR
[#10](https://github.com/56eli/aktuar2/pull/10)) wurde schrittweise als optionale Hülle
umgesetzt und gemessen:

- **M1/M1b:** Verteilung und Risikomaße, getrennte Prozess-/Parameter-/Modellunsicherheit;
  Regeln für eine kombinierte Aussage als Entscheidungsvorlage (PRs
  [#11](https://github.com/56eli/aktuar2/pull/11), [#16](https://github.com/56eli/aktuar2/pull/16),
  [#30](https://github.com/56eli/aktuar2/pull/30), [#32](https://github.com/56eli/aktuar2/pull/32)).
- **M2/M3:** Pooldiagnostik und Szenario-Hülle, Ultimate-Backtesting, Verteilungsabdeckung
  und Benchmark-Kalibrierung aus eigener Historie (PRs
  [#13](https://github.com/56eli/aktuar2/pull/13), [#14](https://github.com/56eli/aktuar2/pull/14),
  [#26](https://github.com/56eli/aktuar2/pull/26)).
- **M4:** feste/adaptive Poolschwellen mit M3-Validierung, 3.2.7-Schätzung des Jahres des
  Großwerdens und EB-Pooling mit ausgewiesener Pooling-Unsicherheit (PRs
  [#15](https://github.com/56eli/aktuar2/pull/15), [#19](https://github.com/56eli/aktuar2/pull/19),
  [#29](https://github.com/56eli/aktuar2/pull/29), [#38](https://github.com/56eli/aktuar2/pull/38),
  [#41](https://github.com/56eli/aktuar2/pull/41)). Auf den Beispieldaten ist das EB-Pooling
  im `minimal`-Fall besser als die Baseline, im `full`-Fall bleibt die Baseline vorn; alles
  ist illustrativ, ohne Realbestand-Validierung.
- **M5:** Nachlauf-/Sterblichkeitsszenarien, getrennte Renten-Nachlauf-Sensitivität als
  Option, Generationstafel, Kalibrierungsdiagnose und Zeitreihe über Bewertungsstichtage mit
  Drift-Hinweis (PRs
  [#17](https://github.com/56eli/aktuar2/pull/17), [#21](https://github.com/56eli/aktuar2/pull/21),
  [#22](https://github.com/56eli/aktuar2/pull/22), [#23](https://github.com/56eli/aktuar2/pull/23),
  [#24](https://github.com/56eli/aktuar2/pull/24), [#39](https://github.com/56eli/aktuar2/pull/39)).
  Die Score-Unterschiede auf den Beispieldaten sind klein und verrauscht; kein Default ändert
  sich.
- **M6:** stochastische Zählschicht (Poisson/NB/deterministisch, später multiplikativer
  O/E-Bootstrap), optionale `alpha`-MLE/Zellbündelung, M3-Validierung und Kalibrierungsdiagnose
  samt synthetischer NB2-/Poisson-Kalibrierung (PRs
  [#18](https://github.com/56eli/aktuar2/pull/18), [#20](https://github.com/56eli/aktuar2/pull/20),
  [#27](https://github.com/56eli/aktuar2/pull/27), [#28](https://github.com/56eli/aktuar2/pull/28),
  [#40](https://github.com/56eli/aktuar2/pull/40)). Messbar: Im `minimal`-Beispiel steigt der
  Brutto-TVaR 95 % von 5,12 Mio. (deterministisch) auf 11,64 Mio. (Poisson, +127 %), das
  Brutto-SD im `full`-Beispiel um 25,9 %; die synthetische Kalibrierung hält das Niveau
  (Ablehnung 0,04 bei 0,05) und zeigt die Dämpfung des `alpha`-Schätzers durch Zellbündelung.
- **Standardlauf, Validierung, E2E:** `sicr_standard_report()` führt M1/M1b, M2 und optional
  M3/M5-Backtest maschinenlesbar zusammen; `sicr_validate()` prüft Eingaben und
  Reconciliation (43 bestandene Prüfungen in den Beispieldaten, keine stillen Korrekturen);
  die E2E-Validierung mit synthetischer Wahrheit bestätigt Bias innerhalb der
  Monte-Carlo-Streuung, Überdeckung 0,90 = 0,875 und SBC-Mittelrang 0,434 (PRs
  [#34](https://github.com/56eli/aktuar2/pull/34), [#35](https://github.com/56eli/aktuar2/pull/35),
  [#36](https://github.com/56eli/aktuar2/pull/36), [#37](https://github.com/56eli/aktuar2/pull/37)).
  Die Dokument- und Zitatbereinigung (PRs
  [#31](https://github.com/56eli/aktuar2/pull/31), [#33](https://github.com/56eli/aktuar2/pull/33))
  ersetzte verwaiste Quellcode-Zeilenverweise durch stabile Paketfunktionen.

**4. Owner-Entscheidungen, Realdaten und Kalibrierung (PRs #42–#52).** Am
2026-12-16 bestätigte der Owner die empfohlenen Optionen („1-4 sounds good“) für M1 E1–E3,
den Alt-Schäden-Ausschluss in M4, M5 und M6; die paperkonformen Defaults bleiben unverändert,
eine kombinierte Unsicherheitsausgabe ist nicht implementiert. Auf die Realdatenfrage
antwortete er („5 dont know where to get. either acquire them if freely available or
defer“): Die Prüfung aggregierter öffentlicher Dreiecke ergab kein passendes schadenebenes
Schema; die Checkliste aus PR [#44](https://github.com/56eli/aktuar2/pull/44) beschreibt, was
ein Realbestand mitbringen muss. Ein öffentlicher schadenebener CASdatasets-Feuerbestand
(`freclaimset3fire9207`, 58.056 französische kommerzielle Schäden 1992–2007) wurde im
geschützten `/sicr`-Dienst konvertiert und mit deutschen Proxy-Indizes/-Exposure sowie
deaktivierten Renten/RV getestet; PR [#52](https://github.com/56eli/aktuar2/pull/52)
kalibrierte darauf M3–M6 reproduzierbar als ausdrücklich **FR/Proxy-only** (18 kleine
Ergebnis-CSVs unter `ergebnisse/methode_kalibrierung_casdatasets_fire_*.csv`, keine Rohdaten
im Repository; M3: 15 Kennzahljahre 1993–2007, Mittel 0,8704; M4: Baseline Rang 7 von 9;
M5: Ein-Jahres-Horizont 2006→2007, alle sieben Szenarien wie Baseline; M6: Überdispersion
2,5693, `negbin`, 58 Zellen), ohne Defaults zu ändern. Deutsche Einzelschäden, individuelle
Renten/Sterblichkeit und echte Rückversicherung deckt der Bestand nicht ab; diese deutsche
Realkalibrierung bleibt zurückgestellt ([`methode/Realdaten.md`](methode/Realdaten.md)). Die
M8-Evidenzprüfung (PR [#45](https://github.com/56eli/aktuar2/pull/45)) findet in den
M3-Residuen der Beispieldaten keine belastbare gemeinsame Kalenderjahr-Wirkung
(p = 0,34–0,72; synthetische Kontrolle hält das Niveau 0,04 und hat bei `year_sd = 0,1`
Power 0,83); Punkte 9–11 aus Issue #25 bleiben ohne Default-Änderung zurückgestellt. Die
Both-ways-Auswertung erfolgt seit PR [#46](https://github.com/56eli/aktuar2/pull/46)
kanonisch in R (`gegenpruefung/skripte/both_ways_auswerten.R`) und reproduziert
`gegenpruefung/both_ways.csv` byte-identisch.

Die Testsuite wuchs von 76 Blöcken/200 Erwartungen am Anfang auf 255 Blöcke/3420 Erwartungen.
PR [#47](https://github.com/56eli/aktuar2/pull/47) gliederte dieses README in die drei Stufen
und ergänzte die vollständige Änderungsliste; PR
[#48](https://github.com/56eli/aktuar2/pull/48) ergänzte die statische, selbstenthaltene
GitHub-Pages-Seite unter [`docs/`](docs/index.html), die seit PR
[#49](https://github.com/56eli/aktuar2/pull/49) unter
[https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/) live ist (Quelle
`main`/`docs`, byte-identisch ausgeliefert) und lesbare Live-Formulierungen trägt. PR
[#50](https://github.com/56eli/aktuar2/pull/50) machte die drei Oberflächen (öffentlicher
Rechner, geschützter `/sicr`-Dienst, R-Hülle) und den getesteten CASdatasets-Stand explizit;
PR [#52](https://github.com/56eli/aktuar2/pull/52) ergänzte den FR/Proxy-only-Kalibrierungslauf
und die Ergebnis-CSVs; PR [#53](https://github.com/56eli/aktuar2/pull/53) aktualisiert dieses
README auf den Entwicklungsstand durch #49, #50 und #52 (Status, Testzahlen,
Änderungsliste). PR [#54](https://github.com/56eli/aktuar2/pull/54) beschreibt den aktuellen
`/sicr`-Deploy-Stand (CSV-Uploads und -Exporte, optionale browser-adaptierte
Methodendiagnose/Backtest-Schicht, Login-Bremse und Realdaten-Empfänger) in
[`README.md`](README.md), [`docs/README.md`](docs/README.md), [`docs/index.html`](docs/index.html),
[`methode/README.md`](methode/README.md) und [`methode/Realdaten.md`](methode/Realdaten.md).

### Vollständige Änderungsliste seit PR #3

Die folgenden Tabellen nennen jeden seit PR #3 gemergten Pull Request und den der
README-Aktualisierung (#53), chronologisch nach Themen gruppiert; die PR-Nummer verlinkt den
Pull Request, die Dateispalte die wichtigsten Belege im Repository (weitere Dateien, Ergebnisse
und Tests stehen im jeweiligen PR).

#### Prüfrunden, Artefakt und Konsolidierung (PR #3–#9)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#3](https://github.com/56eli/aktuar2/pull/3) | Unabhängige Gegenuntersuchung des Audits: Both-ways-Prüfung aller 30 Befunde, Urteile, Upstream-Handoff, Widerlegung „Anhang D“, Reproduktionsbefehle | [`gegenpruefung/bericht.md`](gegenpruefung/bericht.md), [`gegenpruefung/upstream.md`](gegenpruefung/upstream.md), [`gegenpruefung/urteile.csv`](gegenpruefung/urteile.csv), [`gegenpruefung/both_ways.csv`](gegenpruefung/both_ways.csv), [`gegenpruefung/reproduktion.md`](gegenpruefung/reproduktion.md) |
| [#4](https://github.com/56eli/aktuar2/pull/4) | Unabhängige Nachprüfung (Runde 3), konsolidierter Bericht und Präsentation: eigene Mutanten, Wirkungs-/Benchmark-Spannen | [`nachpruefung/bericht.md`](nachpruefung/bericht.md), [`nachpruefung/README.md`](nachpruefung/README.md), [`bericht/bericht.md`](bericht/bericht.md), [`artefakt/sicr_methode.html`](artefakt/sicr_methode.html) |
| [#5](https://github.com/56eli/aktuar2/pull/5) | Selbstenthaltenes HTML-Artefakt, Zuordnung Befund–Methodenschritt, Render-Wächter gegen externe Ressourcen und MathJax | [`artefakt/sicr_methode.html`](artefakt/sicr_methode.html), [`daten/befunde_methodenschritt.csv`](daten/befunde_methodenschritt.csv), [`skripte/render.R`](skripte/render.R) |
| [#6](https://github.com/56eli/aktuar2/pull/6) | Audit-Follow-up: positionssichere Korrekturen D-F02/D-F03, Gleichheitstests, CI mit gepinntem Checkout und Docker-`--user`, testbare Wächter, reproduzierbare Testtabelle | [`verbesserungen/D-F02.R`](verbesserungen/D-F02.R), [`verbesserungen/D-F03.R`](verbesserungen/D-F03.R), [`skripte/pruefe_guards.R`](skripte/pruefe_guards.R), [`skripte/umgebung.R`](skripte/umgebung.R), [`r-tests.yml`](.github/workflows/r-tests.yml) |
| [#7](https://github.com/56eli/aktuar2/pull/7) | Konsolidierung: fachliche Kurzfassung und Empfehlungen für Aktuare, Aufräumen der Analysestruktur, Archiv der frühen Gegenprüfungsnotizen | [`bericht/bericht.md`](bericht/bericht.md), [`archiv/README.md`](archiv/README.md), [`analyse/paper_abgleich.md`](analyse/paper_abgleich.md) |
| [#8](https://github.com/56eli/aktuar2/pull/8) | Empfehlungen umgesetzt: Korrekturen je Funktion zusammengeführt, `lade_korrekturen()`, Positionszuordnung/Validierung, AAD/AAL-Abgrenzung, Anwendungshilfe | [`verbesserungen/README.md`](verbesserungen/README.md), [`verbesserungen/laden.R`](verbesserungen/laden.R), [`verbesserungen/C-F03.R`](verbesserungen/C-F03.R), [`tests/verbesserungen/test-kombiniert.R`](tests/verbesserungen/test-kombiniert.R) |
| [#9](https://github.com/56eli/aktuar2/pull/9) | Aufräumen: Protokolle archiviert, Shell-Schleifen konsolidiert, Korrektur-Shims vereinfacht, LF-Zeilenenden, `.gitignore` ergänzt | [`archiv/README.md`](archiv/README.md), [`archiv/gegenpruefung_logs.tar.gz`](archiv/gegenpruefung_logs.tar.gz), [`gegenpruefung/both_ways.csv`](gegenpruefung/both_ways.csv), [`.gitignore`](.gitignore) |

#### Empfehlungen und methodische Bausteine M1–M6 (PR #10–#33)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#10](https://github.com/56eli/aktuar2/pull/10) | Priorisierte Empfehlungen zur Weiterentwicklung der Methode (M1–M8, Best Value zuerst) und Einordnung in den Bericht | [`analyse/empfehlungen_methode.md`](analyse/empfehlungen_methode.md), [`bericht/bericht.md`](bericht/bericht.md) |
| [#11](https://github.com/56eli/aktuar2/pull/11) | M1 erster Schritt: Realisationsausgabe, Quantile/VaR/TVaR, Unterdeckungswahrscheinlichkeit, Monte-Carlo-Fehler | [`methode/M1.R`](methode/M1.R), [`skripte/methode_m1.R`](skripte/methode_m1.R), [`tests/methode/test-M1.R`](tests/methode/test-M1.R) |
| [#13](https://github.com/56eli/aktuar2/pull/13) | M2: Pooldiagnose (Besetzung, Zusammensetzung, Parameter) und Szenario-/Tornado-Hülle mit gekoppelten Seeds | [`methode/M2.R`](methode/M2.R), [`skripte/methode_m2.R`](skripte/methode_m2.R), [`tests/methode/test-M2.R`](tests/methode/test-M2.R) |
| [#14](https://github.com/56eli/aktuar2/pull/14) | M3: Ultimate-Backtesting, Verteilungsabdeckung (Überdeckung, PIT, CRPS), Ist-Zahlungsmatrix | [`methode/M3.R`](methode/M3.R), [`skripte/methode_m3.R`](skripte/methode_m3.R), [`tests/methode/test-M3.R`](tests/methode/test-M3.R) |
| [#15](https://github.com/56eli/aktuar2/pull/15) | M4 erster Schritt: IBNR-Pools nach späten Abwicklungsjahren oder Mindestpoolgröße bündeln, gekürzte Historien prüfen | [`methode/M4.R`](methode/M4.R), [`skripte/methode_m4.R`](skripte/methode_m4.R), [`tests/methode/test-M4.R`](tests/methode/test-M4.R) |
| [#16](https://github.com/56eli/aktuar2/pull/16) | M1 zweiter Schritt: äußerer Schaden-Bootstrap und Szenario-Ensemble, Prozess-/Parameter-/Modellunsicherheit getrennt | [`methode/M1b.R`](methode/M1b.R), [`skripte/methode_m1b.R`](skripte/methode_m1b.R), [`tests/methode/test-M1b.R`](tests/methode/test-M1b.R) |
| [#17](https://github.com/56eli/aktuar2/pull/17) | M5 erster Schritt: Nachlauf-/Sterblichkeitsszenarien, Nachweis des Renten-Nachlauf-Verdachts | [`methode/M5.R`](methode/M5.R), [`skripte/methode_m5.R`](skripte/methode_m5.R), [`tests/methode/test-M5.R`](tests/methode/test-M5.R) |
| [#18](https://github.com/56eli/aktuar2/pull/18) | M6 erster Schritt: stochastische Zählschicht für Spätgroßschadenzahlen mit Überdispersionsprüfung und deterministischem Vergleichsfall | [`methode/M6.R`](methode/M6.R), [`skripte/methode_m6.R`](skripte/methode_m6.R), [`tests/methode/test-M6.R`](tests/methode/test-M6.R) |
| [#19](https://github.com/56eli/aktuar2/pull/19) | M4 zweiter Schritt: dünne Pretail-/Nachlaufklassen fest bündeln, Dummy-Zeilen entfernen | [`methode/M4.R`](methode/M4.R), [`methode/README.md`](methode/README.md) |
| [#20](https://github.com/56eli/aktuar2/pull/20) | M6: optionale `alpha`-MLE und Zellbündelung aufeinanderfolgender Anfalljahrszellen, Variantenvergleich | [`methode/M6.R`](methode/M6.R), [`skripte/methode_m6.R`](skripte/methode_m6.R), [`tests/methode/test-M6.R`](tests/methode/test-M6.R) |
| [#21](https://github.com/56eli/aktuar2/pull/21) | M5: optionale getrennte Renten-Nachlauf-Sensitivität `annuity_tail = "none"` (Default bleibt paperkonform) | [`methode/M5.R`](methode/M5.R), [`tests/methode/test-M5.R`](tests/methode/test-M5.R) |
| [#22](https://github.com/56eli/aktuar2/pull/22) | M5: Kalibrierungs-/Diagnoseauswertung der Szenarien mit M3-Abdeckung und Ultimate-Backtesting | [`methode/M5.R`](methode/M5.R), [`skripte/methode_m5_backtest.R`](skripte/methode_m5_backtest.R), [`tests/methode/test-M5.R`](tests/methode/test-M5.R) |
| [#23](https://github.com/56eli/aktuar2/pull/23) | M5: optionale Generationstafel als Sterblichkeitssensitivität über die vorhandene `age_shift`-Struktur | [`methode/M5.R`](methode/M5.R), [`skripte/methode_m5.R`](skripte/methode_m5.R), [`tests/methode/test-M5.R`](tests/methode/test-M5.R) |
| [#24](https://github.com/56eli/aktuar2/pull/24) | M5: Zeitreihe über Bewertungsstichtage/Versionssätze mit Drift-Hinweis (Schwellenmarkierung, keine Signifikanzaussage) | [`methode/M5.R`](methode/M5.R), [`skripte/methode_m5_backtest.R`](skripte/methode_m5_backtest.R), [`tests/methode/test-M5.R`](tests/methode/test-M5.R) |
| [#26](https://github.com/56eli/aktuar2/pull/26) | M3: Benchmark je Bestand aus eigener Ultimate-Historie kalibrieren (`ultimate_history_benchmark()`) | [`methode/M3.R`](methode/M3.R), [`skripte/methode_m3.R`](skripte/methode_m3.R), [`tests/methode/test-M3.R`](tests/methode/test-M3.R) |
| [#27](https://github.com/56eli/aktuar2/pull/27) | M6: multiplikativer O/E-Bootstrap der additiven Faktoren/Residuen als explizite Alternative | [`methode/M6.R`](methode/M6.R), [`skripte/methode_m6.R`](skripte/methode_m6.R), [`tests/methode/test-M6.R`](tests/methode/test-M6.R) |
| [#28](https://github.com/56eli/aktuar2/pull/28) | M6: Verteilungsabdeckung der Zählschicht mit M3 validieren, Zellen im Ist-Jahr | [`methode/M6.R`](methode/M6.R), [`skripte/methode_m6_backtest.R`](skripte/methode_m6_backtest.R), [`tests/methode/test-M6.R`](tests/methode/test-M6.R) |
| [#29](https://github.com/56eli/aktuar2/pull/29) | M4: Jahr des Großwerdens aus vollständigen Jahrgängen schätzen; optionale Hülle um `prepare_data()` | [`methode/M4.R`](methode/M4.R), [`skripte/methode_m4.R`](skripte/methode_m4.R), [`tests/methode/test-M4.R`](tests/methode/test-M4.R) |
| [#30](https://github.com/56eli/aktuar2/pull/30) | M1: optionale Kalenderjahr-Kohorten (`unit = "calendar_year"`) im Bootstrap | [`methode/M1b.R`](methode/M1b.R), [`skripte/methode_m1b.R`](skripte/methode_m1b.R), [`tests/methode/test-M1b.R`](tests/methode/test-M1b.R) |
| [#31](https://github.com/56eli/aktuar2/pull/31) | Doku: nicht mehr vorhandene `R/*.R`-Zitate durch sicr-Paketfunktionen ersetzen | [`analyse/empfehlungen_methode.md`](analyse/empfehlungen_methode.md), [`bericht/bericht.md`](bericht/bericht.md) |
| [#32](https://github.com/56eli/aktuar2/pull/32) | M1: Regeln für eine kombinierte Unsicherheitsaussage als Entscheidungsvorlage (E1–E3), keine stille Addition | [`methode/M1_Regeln.md`](methode/M1_Regeln.md), [`methode/README.md`](methode/README.md) |
| [#33](https://github.com/56eli/aktuar2/pull/33) | Doku: `R/*.R`-Verweise in Analysen, Befunden, Handoff und Urteilen auf sicr-Funktionen bereinigen | [`analyse/paper_abgleich.md`](analyse/paper_abgleich.md), [`gegenpruefung/urteile.csv`](gegenpruefung/urteile.csv), [`gegenpruefung/upstream.md`](gegenpruefung/upstream.md) |

#### Issue-#25-Punkte 1–8 und Owner-Entscheidungen (PR #34–#42)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#34](https://github.com/56eli/aktuar2/pull/34) | Punkt 1: gemeinsamer Standardlauf M1 + M2 mit maschinenlesbaren Tabellen und CSV-Writer | [`methode/Standard.R`](methode/Standard.R), [`skripte/methode_standard.R`](skripte/methode_standard.R), [`tests/methode/test-Standard.R`](tests/methode/test-Standard.R) |
| [#35](https://github.com/56eli/aktuar2/pull/35) | Punkt 2: End-to-End-Validierung mit synthetischer Wahrheit (Gamma-DGP, Permutation, Failure-Injection, Bias/Abdeckung/SBC) | [`methode/E2E.R`](methode/E2E.R), [`skripte/methode_e2e.R`](skripte/methode_e2e.R), [`tests/methode/test-E2E.R`](tests/methode/test-E2E.R) |
| [#36](https://github.com/56eli/aktuar2/pull/36) | Punkt 3: M3/M5-Zeitreihe und Ultimate-Backtesting im Standardlauf maschinenlesbar | [`methode/Standard.R`](methode/Standard.R), [`skripte/methode_standard.R`](skripte/methode_standard.R), [`tests/methode/test-Standard.R`](tests/methode/test-Standard.R) |
| [#37](https://github.com/56eli/aktuar2/pull/37) | Punkt 4: zentrale Eingabe-/Annahme-Prüfung und Reconciliation in Standardlauf integriert | [`methode/Validierung.R`](methode/Validierung.R), [`skripte/methode_validierung.R`](skripte/methode_validierung.R), [`tests/methode/test-Validierung.R`](tests/methode/test-Validierung.R) |
| [#38](https://github.com/56eli/aktuar2/pull/38) | Punkt 5: adaptive M4-Poolschwellen mit M3-Validierung und Entscheidungsvorlage zum Alt-Schäden-Ausschluss | [`methode/M4.R`](methode/M4.R), [`methode/M4_AltSchaeden.md`](methode/M4_AltSchaeden.md), [`skripte/methode_m4_adaptive.R`](skripte/methode_m4_adaptive.R), [`tests/methode/test-M4.R`](tests/methode/test-M4.R) |
| [#39](https://github.com/56eli/aktuar2/pull/39) | Punkt 6: M5-Kalibrierungsdiagnose mit Empfehlung und Entscheidungsvorlage, Mehrjahres-Horizont | [`methode/M5.R`](methode/M5.R), [`methode/M5_Entscheidung.md`](methode/M5_Entscheidung.md), [`skripte/methode_m5_kalibrierung.R`](skripte/methode_m5_kalibrierung.R), [`tests/methode/test-M5.R`](tests/methode/test-M5.R) |
| [#40](https://github.com/56eli/aktuar2/pull/40) | Punkt 7: M6-Kalibrierungsdiagnose und synthetische NB2-/Poisson-Kalibrierung | [`methode/M6.R`](methode/M6.R), [`methode/M6_Kalibrierung.md`](methode/M6_Kalibrierung.md), [`skripte/methode_m6_kalibrierung.R`](skripte/methode_m6_kalibrierung.R), [`tests/methode/test-M6.R`](tests/methode/test-M6.R) |
| [#41](https://github.com/56eli/aktuar2/pull/41) | Punkt 8: hierarchisches/empirisches-Bayes-Pooling in M4 mit ausgewiesener Pooling-Unsicherheit | [`methode/M4.R`](methode/M4.R), [`skripte/methode_m4_eb.R`](skripte/methode_m4_eb.R), [`tests/methode/test-M4.R`](tests/methode/test-M4.R) |
| [#42](https://github.com/56eli/aktuar2/pull/42) | Owner-Entscheidungen (Option A) und Realdaten-Status (zurückgestellt) in Vorlagen und Doku festhalten | [`methode/M1_Regeln.md`](methode/M1_Regeln.md), [`methode/M4_AltSchaeden.md`](methode/M4_AltSchaeden.md), [`methode/M5_Entscheidung.md`](methode/M5_Entscheidung.md), [`methode/M6_Kalibrierung.md`](methode/M6_Kalibrierung.md), [`methode/Realdaten.md`](methode/Realdaten.md) |

#### Issue-#43-Meilensteine (PR #44–#46)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#44](https://github.com/56eli/aktuar2/pull/44) | Meilenstein 1 / Empfehlung 4: Datenanforderungs-Checkliste für künftige reale Bestände und Test ihrer Verlinkung | [`methode/Realdaten_Anforderung.md`](methode/Realdaten_Anforderung.md), [`tests/methode/test-Realdaten-Anforderung.R`](tests/methode/test-Realdaten-Anforderung.R) |
| [#45](https://github.com/56eli/aktuar2/pull/45) | Meilenstein 2 / Empfehlung 3: M8-Evidenzprüfung auf gemeinsame Kalenderjahr-Effekte in M1-/M3-Residuen, Ergebnis-CSVs | [`methode/M8.R`](methode/M8.R), [`methode/M8_Evidenz.md`](methode/M8_Evidenz.md), [`skripte/methode_m8.R`](skripte/methode_m8.R), [`tests/methode/test-M8.R`](tests/methode/test-M8.R) |
| [#46](https://github.com/56eli/aktuar2/pull/46) | Meilenstein 3: Both-ways-Auswertung kanonisch in R, byte-identisch zu `both_ways.csv`, früheren doppelten Auswerter entfernt | [`gegenpruefung/skripte/both_ways_auswerten.R`](gegenpruefung/skripte/both_ways_auswerten.R), [`gegenpruefung/reproduktion.md`](gegenpruefung/reproduktion.md), [`tests/methode/test-Reproduktion.R`](tests/methode/test-Reproduktion.R) |

#### README und GitHub-Pages-Seite (PR #47–#48)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#47](https://github.com/56eli/aktuar2/pull/47) | README in drei Stufen (Methode, Audits und Befunde, Ergänzungen seit PR #3), vollständige Änderungsliste mit Referenzlinks, Methodenentwicklung, Link-/Anker- und Listen-Test | [`README.md`](README.md), [`tests/methode/test-README.R`](tests/methode/test-README.R) |
| [#48](https://github.com/56eli/aktuar2/pull/48) | Statische, selbstenthaltene GitHub-Pages-Seite mit interaktivem, vereinfachtem Rechenmodell (M1-/M5-/M6-Motive), Presets, Abgrenzung zu `sicr`/R und Tests | [`docs/index.html`](docs/index.html), [`docs/methode.js`](docs/methode.js), [`docs/README.md`](docs/README.md), [`tests/methode/test-Seite.R`](tests/methode/test-Seite.R), [`tests/site/methode.test.cjs`](tests/site/methode.test.cjs) |

#### Pages-Live-Status, `/sicr`-Dienst und FR/Proxy-only-Kalibrierung (PR #49–#54)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#49](https://github.com/56eli/aktuar2/pull/49) | GitHub Pages live (`https://56eli.github.io/aktuar2/`, Quelle `main`/`docs`, byte-identisch ausgeliefert), Live-Formulierungen in README/Methodendoku/Seitendoku, lesbarere README und `methode/README.md`; Test erwartet PRs #3–#48 | [`README.md`](README.md), [`docs/README.md`](docs/README.md), [`methode/README.md`](methode/README.md), [`tests/methode/test-README.R`](tests/methode/test-README.R), [`tests/methode/test-Seite.R`](tests/methode/test-Seite.R) |
| [#50](https://github.com/56eli/aktuar2/pull/50) | Geschützten `/sicr`-Dienst und getesteten CASdatasets-Realdatenstand (`freclaimset3fire9207`) integriert: drei Oberflächen, Proxy-Grenzen, Doku und Guards | [`methode/Realdaten.md`](methode/Realdaten.md), [`README.md`](README.md), [`docs/README.md`](docs/README.md), [`docs/index.html`](docs/index.html), [`tests/methode/test-README.R`](tests/methode/test-README.R), [`tests/methode/test-Seite.R`](tests/methode/test-Seite.R) |
| [#52](https://github.com/56eli/aktuar2/pull/52) | M3–M6 auf CASdatasets-Feuerdaten als FR/Proxy-only kalibriert: Kalibrierungshilfe, reproduzierbarer Lauf, 18 Ergebnis-CSVs mit Provenienz-Labels, `NULL`-Renten in M2/M5/Validierung, Doku und Tests | [`methode/Realdaten_Kalibrierung.R`](methode/Realdaten_Kalibrierung.R), [`skripte/methode_kalibrierung_casdatasets.R`](skripte/methode_kalibrierung_casdatasets.R), [`tests/methode/test-Realdaten-Kalibrierung.R`](tests/methode/test-Realdaten-Kalibrierung.R), [`methode/Realdaten.md`](methode/Realdaten.md), [`ergebnisse/methode_kalibrierung_casdatasets_fire_metadata.csv`](ergebnisse/methode_kalibrierung_casdatasets_fire_metadata.csv) |
| [#53](https://github.com/56eli/aktuar2/pull/53) | README-Entwicklungsstand und PR-Trail durch #49, #50 und #52 aktualisiert: FR/Proxy-only-Kalibrierstatus statt zurückgestellter Kalibrierung, Testzahlen, Links und Testwächter | [`README.md`](README.md), [`tests/methode/test-README.R`](tests/methode/test-README.R), [`docs/README.md`](docs/README.md) |
| [#54](https://github.com/56eli/aktuar2/pull/54) | Doku: aktuellen `/sicr`-Deploy-Stand beschrieben (CSV-Uploads mit trennzeichengebundenem Dezimalzeichen, CSV-Exporte inklusive R-Hinweisen, optionale browser-adaptierte Methodendiagnose M1/M1b und Backtest/Zählschicht M3/M5/M6, HTTP-Basic-Auth-Login-Bremse, Realdaten-Empfänger mit 1-GiB-Volumen und Aufbewahrung bis Löschung) | [`README.md`](README.md), [`docs/README.md`](docs/README.md), [`docs/index.html`](docs/index.html), [`methode/README.md`](methode/README.md), [`methode/Realdaten.md`](methode/Realdaten.md), [`tests/methode/test-README.R`](tests/methode/test-README.R), [`tests/methode/test-Seite.R`](tests/methode/test-Seite.R) |

#### Geschwindigkeitsmessung (Issue #55/63, PR #56–#57, #59–#62, #64–#78)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#56](https://github.com/56eli/aktuar2/pull/56) | Schritt 1: reproduzierbare Komponentenzeiten und `Rprof()`-Funktionsprofil für `minimal`/`full` mit festen Seeds, Aufwärmlauf und Vorher-Werten | [`methode/Geschwindigkeit.R`](methode/Geschwindigkeit.R), [`skripte/methode_geschwindigkeit.R`](skripte/methode_geschwindigkeit.R), [`tests/methode/test-Geschwindigkeit.R`](tests/methode/test-Geschwindigkeit.R), [`ergebnisse/methode_geschwindigkeit_komponenten_minimal.csv`](ergebnisse/methode_geschwindigkeit_komponenten_minimal.csv), [`methode/README.md`](methode/README.md) |
| [#57](https://github.com/56eli/aktuar2/pull/57) | Schritt 2: `sicr_batch()` (Setup einmal je Aufruf, exakt gekoppelte Seeds `seed - 1 + i`) für M1/M1b/M2/M4-EB/M5/M6/E2E, exakte Gleichheitstests auf `minimal`/`full`, Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M1.R`](methode/M1.R), [`methode/M2.R`](methode/M2.R), [`methode/M4.R`](methode/M4.R), [`methode/M5.R`](methode/M5.R), [`methode/M6.R`](methode/M6.R), [`tests/methode/test-Batch.R`](tests/methode/test-Batch.R), [`methode/README.md`](methode/README.md) |
| [#59](https://github.com/56eli/aktuar2/pull/59) | Schritt 3: Case-Caching für `prepare_data()`/`generate_pools()` in M2/M5/M1b/Standard (schlüsselbasiert, explizit invalierbar, ohne wirksame Eingaben zu verändern), Gleichheits- und Cache-Tests, Nachher-Messung | [`methode/M2.R`](methode/M2.R), [`methode/M5.R`](methode/M5.R), [`methode/M1b.R`](methode/M1b.R), [`methode/Standard.R`](methode/Standard.R), [`tests/methode/test-Cache.R`](tests/methode/test-Cache.R), [`methode/README.md`](methode/README.md) |
| [#60](https://github.com/56eli/aktuar2/pull/60) | Schritt 4: `distribution_coverage()` vektorisiert (Zellsortierung, Quantile, PIT/CRPS und Gruppenaggregation matrixweise; Mid-Rank-/Intervall-Semantik unverändert), Gleichheitstest per `expect_identical` gegen die skalare Referenz, Nachher-Messung | [`methode/M3.R`](methode/M3.R), [`tests/methode/test-M3.R`](tests/methode/test-M3.R), [`methode/README.md`](methode/README.md) |
| [#61](https://github.com/56eli/aktuar2/pull/61) | Schritt 5: profilgesteuerte Kernschleifen in der lokalen `sicr_batch()`-Kopie (`xl_cashflow()`, `sample_next_year()`/`get_matrix_info()`, `sample_ibnr()`), Lookup-Tabellen und RNG-exakte Gleichheitstests, Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`tests/methode/test-Kernschleifen.R`](tests/methode/test-Kernschleifen.R), [`methode/README.md`](methode/README.md) |
| [#62](https://github.com/56eli/aktuar2/pull/62) | Schritt 6: Profilprüfung `C-V02`/`D-V01` nach Schritt 5, Methoden-Layer-Nachbauten für `ibnr_transform2dataframe()`/`prepare_ibnr()` und `generate_annuity_payments()` ohne Namespace-Änderung, Gleichheitstests per `expect_identical`, Rückfallpfade und Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M1b.R`](methode/M1b.R), [`methode/M2.R`](methode/M2.R), [`methode/M4.R`](methode/M4.R), [`methode/M6.R`](methode/M6.R), [`tests/methode/test-Effizienz.R`](tests/methode/test-Effizienz.R), [`methode/README.md`](methode/README.md) |
| [#64](https://github.com/56eli/aktuar2/pull/64) | Issue #63, Schritt 1: unkomprimierte Case-Cache-Schlüssel, exakte Memoisierung erfolgreicher Validierungen und reiner Setup-Helfer (`prepare_ibnr()`, `pools2matrix()`, `generate_annuity_probabilities()`), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/Validierung.R`](methode/Validierung.R), [`methode/M2.R`](methode/M2.R), [`methode/M4.R`](methode/M4.R), [`methode/M5.R`](methode/M5.R), [`tests/methode/test-Memo.R`](tests/methode/test-Memo.R), [`methode/README.md`](methode/README.md) |
| [#65](https://github.com/56eli/aktuar2/pull/65) | Issue #63, Schritt 2: Bootstrap-Vorbereitung optimiert (invariante Basis einmal vorbereiten, Replikat-Setup aus wiederverwendeten Claim-Blöcken bündeln, konservativer Fallback), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/M1b.R`](methode/M1b.R), [`methode/M2.R`](methode/M2.R), [`tests/methode/test-Bootstrap-Vorbereitung.R`](tests/methode/test-Bootstrap-Vorbereitung.R), [`methode/README.md`](methode/README.md) |
| [#66](https://github.com/56eli/aktuar2/pull/66) | Issue #63, Schritt 3: gezielte `prepare_data()`/`generate_pools()`-Hotspots optimiert (`add_missing_years()` und `generate_pools()` über Integer-Schlüssel/vektorierte Masken mit Paket-Fallback, Einbindung in `M1b`/`M2`/`M5`), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M1b.R`](methode/M1b.R), [`methode/M2.R`](methode/M2.R), [`methode/M5.R`](methode/M5.R), [`tests/methode/test-Hotspots.R`](tests/methode/test-Hotspots.R), [`methode/README.md`](methode/README.md) |
| [#67](https://github.com/56eli/aktuar2/pull/67) | Issue #63, Schritt 4: Kernschleifen in der lokalen `sicr_batch()`-Kopie weiter geschärft (`xl_cashflow()`/`inc2cum()`/`cum2inc()` über Nichtnull-Indizes und direkte Spaltendifferenz, `sample_next_year()` mit gecachtem Standard-Tailfaktor, `sample_ibnr()` mit gecachten Metadaten/Faktortabelle und vektorisierter Nullmaske, Future-Renten-Scan auf `end_of_tail` begrenzt und 7-Ebenen-Ausgabe bei `detailed_export = FALSE`), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`tests/methode/test-Kernschleifen.R`](tests/methode/test-Kernschleifen.R), [`methode/README.md`](methode/README.md) |
| [#68](https://github.com/56eli/aktuar2/pull/68) | Issue #63, Schritt 5: Setup-Sharing über Szenario-/Backtest-Aufrufe und aktuar3-Audit-Ergänzungen (`generate_annuity_probabilities()` vektorisiert, `generate_history_per_claim()` über Integer-Codes/`xtabs`-Attribute, Annuitätenzahlungs- und XL-Indizes-Memo über wirksame Felder, Wiederverwendung der Standard-`sicr_batch()`-Hülle, `prepare_ibnr()`-Innenschleifen nach Profil beim Paket belassen), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M1b.R`](methode/M1b.R), [`methode/M2.R`](methode/M2.R), [`methode/M5.R`](methode/M5.R), [`tests/methode/test-Setup-Sharing.R`](tests/methode/test-Setup-Sharing.R), [`methode/README.md`](methode/README.md) |
| [#69](https://github.com/56eli/aktuar2/pull/69) | Issue #63, Schritt 6: 2D-Matrizen statt 12-/15-Ebenen-Arrays in der lokalen `sicr_batch()`-Kopie, Metadaten nur bei `detailed_export`, Future-Renten-Scan über 2D-Matrizen und `sample_ibnr()`-Scan über lineare Indizes/gecachte Leading-Maske mit unveränderter RNG-Reihenfolge, Transition-Faktor-Vorberechnung, Golden-Tests `detailed_export = TRUE/FALSE` mit/ohne IBNR/Renten, Can-fail, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`tests/methode/test-Kernschleifen.R`](tests/methode/test-Kernschleifen.R), [`tests/methode/test-Kernschleifen-2D.R`](tests/methode/test-Kernschleifen-2D.R), [`methode/README.md`](methode/README.md) |
| [#70](https://github.com/56eli/aktuar2/pull/70) | Issue #63, Schritt 7: XL-Umbau in der lokalen `sicr_batch()`-Kopie (`.xl_prepare_state()` einmal je Aufruf mit geteilter Historie/Indizes/Priorität/Limit/Quote, getrennte `.xl_cashflow_internal()`-Pfade für `future`/`history`/`total` mit Trim der trailing-zero-Zukunftsspalten, exakten Dimnames inklusive NULL-Spaltennamen und einzeiligem `cum2inc()`-Zeilennamen, `.xl_cashflow_reference()`-/Paket-Fallback für Randfälle und eigene Hooks), Gleichheits-/RNG-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`tests/methode/test-XL-Umbau.R`](tests/methode/test-XL-Umbau.R), [`methode/README.md`](methode/README.md) |
| [#71](https://github.com/56eli/aktuar2/pull/71) | Issue #63, Schritt 8: vollständige Base-R-Neufassung der übrigen `prepare_data()`-Schritte (`sicr_reduce_data()`, `sicr_add_columns()`, `sicr_add_indexed_columns()`, `sicr_filter_large_claims()`, `sicr_add_classes()`, `sicr_attach_future_annuities()`) mit radix-Sortierung, exakten Gruppen-Cumsummen, Attribut-/Warnungs-/RNG-Erhalt, Paket-Fallback und Einbindung in `.sicr_prepare_data_clone()`/Bootstrap-Schnellpfad, Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M1b.R`](methode/M1b.R), [`tests/methode/test-Base-R-Prepare.R`](tests/methode/test-Base-R-Prepare.R), [`methode/README.md`](methode/README.md) |
| [#72](https://github.com/56eli/aktuar2/pull/72) | Issue #63, Schritt 9: leichte Paket-Helfer als lokale Base-R-Schnellpfade mit Paket-Fallback (`sicr_get_additive_ibnr_model()`, `sicr_round_expected_ibnr_numbers()`, `sicr_generate_ibnr_pools()`, vektorisierte `sicr_generate_xl_indices_per_claim()`, `sicr_pools2matrix()` samt wirksamem Memo-Schlüssel ohne äußere Pool-Attribute) und Einbindung in `prepare_ibnr()`/M4/M5/M6, Gleichheits-/Randfall-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M4.R`](methode/M4.R), [`methode/M5.R`](methode/M5.R), [`methode/M6.R`](methode/M6.R), [`tests/methode/test-Leichte-Helfer.R`](tests/methode/test-Leichte-Helfer.R), [`methode/README.md`](methode/README.md) |
| [#73](https://github.com/56eli/aktuar2/pull/73) | Issue #63, Schritt 10: Body-/Formals-Template-Cache für `sicr_batch()`-Custom-Hüllen in `.sicr_batch_cache` (exakte Schlüssel, Limit 32, Statistik/Reset, Fehler nicht gecacht), je Aufruf frische Kern-Umgebung für eigene `sim_fun`/Hooks, Gleichheits-/Randfall-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`tests/methode/test-Batch-Cache.R`](tests/methode/test-Batch-Cache.R), [`methode/README.md`](methode/README.md) |
| [#74](https://github.com/56eli/aktuar2/pull/74) | Issue #63, Schritt 11: lokaler `sicr_series()`-Wrapper mit Setup-Sharing über Realisationen (einmaliges `sicr()`-Setup, exakte Seeds `seed - 1 + i`, RNG-/Ausgabe-/Warnungs-/Fehler-/`conditionCall`-Parität, Paket-Fallback, JIT kurzfristig aus und wiederhergestellt), Erreichbarkeit über `M3.R`/`Simulation.R` in den Skriptpfaden, Gleichheits-/Can-fail-Tests und Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M3.R`](methode/M3.R), [`tests/methode/test-Series.R`](tests/methode/test-Series.R), [`methode/README.md`](methode/README.md) |
| [#75](https://github.com/56eli/aktuar2/pull/75) | Issue #63, Schritt 12: Kernschleife `sample_next_year()`/Profilrest geschärft (gemeinsame Cache-Vorbereitung mit exakten Lookup-/Tailfaktor-Tabellen und Paket-Fallback, inline Jahresschleife der lokalen `sicr_batch()`-Kopie ohne 8-Spalten-Allokation je Jahr, `known_claims_reserve`/`known_claims_dev` und XL-/IBNR-Arrays nur bei Bedarf bzw. ohne Nullinitialisierung, unveränderte `runif()`-Reihenfolge), Gleichheits-/Randfall-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`tests/methode/test-Kernschleife-Feinschliff.R`](tests/methode/test-Kernschleife-Feinschliff.R), [`methode/README.md`](methode/README.md) |
| [#76](https://github.com/56eli/aktuar2/pull/76) | Issue #63, Schritt 13: Szenario-/Backtest-Kontext-Architektur (Backtest-Ansichten auf Ist-Jahre beschränkt und `detailed_export = FALSE`, `distribution_coverage()` ohne Zell-`data.frame` mit exakter `rowsum()`-Aggregation, `sicr_generate_pools()`-Zellkonstruktion mit Attribut-Guard/Paket-Fallback und exakten Zeilennamen, AST-basierte Batch-Hüllenmuster statt `deparse()`/`gsub()`), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/M3.R`](methode/M3.R), [`methode/M5.R`](methode/M5.R), [`methode/Simulation.R`](methode/Simulation.R), [`tests/methode/test-Kontext-Architektur.R`](tests/methode/test-Kontext-Architektur.R), [`methode/README.md`](methode/README.md) |
| [#77](https://github.com/56eli/aktuar2/pull/77) | Issue #63, Schritt 14: profilgetriebene Setup- und `prepare_data()`-Restpfade (identitätsbasierter Case-Key-Cache mit exakten `serialize()`-Bytes, schneller exakter `claims_data_ok()`-Pfad mit Paket-Fallback, gruppierte Cumsummen/Zerobehandlung/Identitäts-Reihenfolge in `prepare_data()`), Gleichheits-/Randfall-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M2.R`](methode/M2.R), [`tests/methode/test-M14-Restpfade.R`](tests/methode/test-M14-Restpfade.R), [`methode/README.md`](methode/README.md) |
| [#78](https://github.com/56eli/aktuar2/pull/78) | Issue #63, Schritt 15: vollständiger gemeinsamer `sicr()`-Setup-Kontext für Szenario-/Stichtags-/Backtest-Schleifen (Validierung, Pools, IBNR, Annuitäten, XL und wirksame Flags als gemeinsames Kontextobjekt mit exakten Feld-Schlüsseln, Wiederbenutzung unveränderter Bausteine und Paket-/Warnungs-/Fehler-Fallback), strikte effektive Case-Cache-Schlüssel ohne erneute Serialisierung sowie schneller `sicr_generate_pools()`-Pfad für nichtlineare Tail-Formen per `tail_factor`, Bitgleichheits-/RNG-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](methode/Simulation.R), [`methode/M2.R`](methode/M2.R), [`methode/M5.R`](methode/M5.R), [`tests/methode/test-Setup-Kontext.R`](tests/methode/test-Setup-Kontext.R), [`methode/README.md`](methode/README.md) |

#### Gesamtbilanz der Geschwindigkeits-PRs (Issue #55/#63)

Diese Bilanz fasst den Endstand `8e50392` nach PR #78 zusammen; die deutschen
Einzelzusammenfassungen aller PRs stehen auf [Issue #58](https://github.com/56eli/aktuar2/issues/58),
die Mess- und Gleichheitsbelege auf [Issue #63](https://github.com/56eli/aktuar2/issues/63).

**Messaufbau.** R 4.6.2, `sicr` 1.1.1, Linux aarch64, Seed 12345, Standardbericht
`sicr_benchmark_lauf()` für `minimal` (n = 5, B = 5×5, Szenarien = 2, Backtest = TRUE) und
`full` (n = 2, B = 3×2, Szenarien = 2). Getrennte R-Prozesse je Messung, Aufwärmlauf, vor
jedem gemessenen Lauf geleerte Memo-, Template- und Case-Key-Caches; alternierende
Paar-Runden (ABBA-Reihenfolge). Vergleichsbasen sind `a6908f6` (Merge PR #56,
Ausgangsbasis vor den Speed-up-PRs; 3 Paare à 1 Messlauf je Seite) und `66c84d3` (Merge
PR #62, Ausgangspunkt Issue #63; 5 Paare à 2 Messläufe je Seite). Absolute Zeiten sind
host- und laufzeitabhängig; maßgeblich sind die paarweisen Prozente innerhalb derselben
Messreihe. Die ursprüngliche PR-#56-Messung nannte `minimal` 13,70 s / `full` 52,83 s; die
tagesaktuelle Neumessung derselben Basis auf diesem Host ergab 15,76 s / 58,20 s.

**Gesamtergebnis (gepaarte Standardläufe).**

| Vergleich | Datensatz | Basis-Median | Endstand-Median | Änderung Median | Paar-Median | Faktor | Paare |
|---|---|---:|---:|---:|---:|---:|---|
| gegen PR #56 (`a6908f6`) | `minimal` | 15,7597 s | 2,2296 s | **−85,9 %** | −85,9 % | **7,1×** | −85,4 / −86,5 / −85,9 % |
| gegen PR #56 (`a6908f6`) | `full` | 58,2039 s | 8,5252 s | **−85,4 %** | −85,4 % | **6,8×** | −85,7 / −85,0 / −85,4 % |
| gegen Issue #63 (`66c84d3`) | `minimal` | 6,4371 s | 2,0527 s | **−68,1 %** | −68,3 % | **3,1×** | −68,3 / −66,5 / −72,6 / −71,1 / −65,6 % |
| gegen Issue #63 (`66c84d3`) | `full` | 30,8902 s | 7,9424 s | **−74,3 %** | −73,7 % | **3,9×** | −74,7 / −73,8 / −73,7 / −72,9 / −74,2 % |

**Komponenten-Median (Sekunden).**

| Komponente | `minimal` PR #56 → Endstand | Δ | `full` PR #56 → Endstand | Δ |
|---|---:|---:|---:|---:|
| Prozess | 0,4894 → 0,1323 s | −73,0 % | 1,1665 → 0,2339 s | −80,0 % |
| Bootstrap | 2,1895 → 0,2708 s | −87,6 % | 4,9847 → 0,9038 s | −81,9 % |
| Szenarien | 4,2500 → 0,4515 s | −89,4 % | 23,6282 → 3,2103 s | −86,4 % |
| Diagnose | 0,5139 → 0,3855 s | −25,0 % | 1,0250 → 0,4133 s | −59,7 % |
| Backtest | 8,0688 → 0,9360 s | −88,4 % | 28,4603 → 3,7463 s | −86,8 % |

| Komponente | `minimal` Issue #63 → Endstand | Δ | `full` Issue #63 → Endstand | Δ |
|---|---:|---:|---:|---:|
| Prozess | 0,1689 → 0,1126 s | −33,3 % | 0,5357 → 0,2404 s | −55,1 % |
| Bootstrap | 1,2159 → 0,2656 s | −78,2 % | 3,7096 → 0,8046 s | −78,3 % |
| Szenarien | 1,9373 → 0,3791 s | −80,4 % | 12,9532 → 3,0758 s | −76,3 % |
| Diagnose | 0,4593 → 0,3391 s | −26,2 % | 1,2378 → 0,4348 s | −64,9 % |
| Backtest | 2,3940 → 0,8964 s | −62,6 % | 11,8144 → 3,3701 s | −71,5 % |

**Vergleich mit Legacy-`sicr` 1.1.1.** Direkte Gegenüberstellung der unveränderten
Paketfunktionen (`sicr::…`) mit den lokalen Endstand-Funktionen bei gleichen Eingaben und
Seeds; alle Vergleiche `identical = TRUE` und `serialize(..., version = 2L)` TRUE:

| Funktion | `minimal` Legacy → Endstand | Δ | `full` Legacy → Endstand | Δ |
|---|---:|---:|---:|---:|
| `prepare_data()` | 0,1312 → 0,0060 s | −95,4 % | 0,4248 → 0,0888 s | −79,1 % |
| `generate_pools()` | 0,0243 → 0,0053 s | −78,2 % | 0,1434 → 0,0110 s | −92,3 % |
| `sicr()` n = 5/2 | 0,1530 → 0,0400 s | −73,9 % | 0,4610 → 0,1190 s | −74,2 % |
| `sicr_series()` n = 5/2 | 0,2500 → 0,0320 s | −87,2 % | 0,6580 → 0,3500 s | −46,8 % |

**Regressionsfreiheit und Tests.** Standardbericht `minimal`/`full` ohne Zeiten sind per
`identical()` und `serialize(..., version = 2L)` sowie im `.Random.seed` bitgleich gegen
beide Basen (`66c84d3`, `a6908f6`). Die zusätzliche Mehrseed-Prüfung besteht 24/24 Fälle
(`minimal`/`full` × Seeds 12345, 5151, 20261223 × voll / `detailed_export = FALSE` / ohne
Renten / ohne IBNR; `identical`, `serialize` und RNG TRUE gegen `sicr::sicr(n = 1)`). Die
volle Suite meldet **255/255** Tests bestanden (0 fehlgeschlagen, 0 Abbruch, 0 übersprungen),
die Wächterprüfungen „Wächterprüfungen ok“ und die Node-Tests **11/11**. `sicr` 1.1.1 samt
Namespace, paperkonforme Defaults/Methodenregeln und versionierte Ergebnis-CSVs bleiben
unverändert. `Rprof()` (10 ms, Aufwärmlauf, geleerte Caches) sinkt gegenüber `66c84d3` auf
`full` von 33,00 s auf 8,38 s (−74,6 %) und auf `minimal` von 7,29 s auf 2,59 s (−64,5 %).

**Wirkung je Speed-up-PR.** Wo der Standardlauf im Hostrauschen lag, sind die belastbareren
direkten Kernschleifen-, `Rprof()`- oder Mikromessungen genannt.

| PR | Gemessene Wirkung | Ehrliche Einordnung / Rauschen |
|---|---|---|
| [#56](https://github.com/56eli/aktuar2/pull/56) | Ausgangsmessung; keine Laufzeitänderung | Basis ursprünglich 13,70 s / 52,83 s (`minimal`/`full`), Neumessung 15,76 s / 58,20 s |
| [#57](https://github.com/56eli/aktuar2/pull/57) | `minimal` 13,70 → 10,74 s (−22 %, 1,28×); `full` 52,83 → 49,55 s (−6 %, 1,07×) | Setup nur noch einmal je `sicr_batch()`-Aufruf |
| [#59](https://github.com/56eli/aktuar2/pull/59) | `minimal` 14,66 → 9,21 s (−37 %); `full` 56,99 → 37,74 s (−34 %) | Backtest −48 % / −32 % |
| [#60](https://github.com/56eli/aktuar2/pull/60) | `minimal` 8,44 → 7,87 s (−7 %); `full` 39,07 → 32,40 s (−17 %) | Backtest −19 % / −35 %; direkt 3,7× / 7,2× |
| [#61](https://github.com/56eli/aktuar2/pull/61) | Kernschleife `full` n = 20 4,373 → 3,427 s (−21,6 %) | Standardlauf im Rauschen (`minimal` 6,52 → 6,38 s; `full` 29,08 → 29,33 s) |
| [#62](https://github.com/56eli/aktuar2/pull/62) | `ibnr_transform2dataframe()` 9,83 → 0,29 ms, `prepare_ibnr()` 15,50 → 5,57 ms; gesamt gegenüber PR #56 `minimal` −55 % (2,2×), `full` −47 % (1,9×) | Standard gegen Vorgänger im Rauschen (6,97 → 6,12 s / 28,12 → 28,05 s) |
| [#64](https://github.com/56eli/aktuar2/pull/64) | `minimal` 5,911 → 5,673 s (−4,0 %); `full` 27,957 → 22,456 s (−19,7 %) | Case-Key, Validierungs- und Setup-Memo; isolierte Beiträge nicht addierbar |
| [#65](https://github.com/56eli/aktuar2/pull/65) | `minimal` 5,519 → 5,017 s (−9,1 %); `full` 23,301 → 21,980 s (−5,7 %) | Bootstrap-Komponente −37,6 % / −31,3 % |
| [#66](https://github.com/56eli/aktuar2/pull/66) | `full` 21,518 → 18,973 s (−11,8 %); `add_missing_years()` −65 %, `generate_pools()` −87 % je Aufruf | `minimal` im Rauschen (paarweise ca. −1,9 %) |
| [#67](https://github.com/56eli/aktuar2/pull/67) | Kernschleife `full` n = 20 4,220 → 3,819 s (−9,5 %); `xl_cashflow()` −36,0 %, `sample_next_year()` −8,9 %, `sample_ibnr()` −3,7 % | Standardlauf-Wanduhr auf geteiltem Host stark verrauscht |
| [#68](https://github.com/56eli/aktuar2/pull/68) | `minimal` 5,458 → 4,956 s (−9,2 %); `full` 22,512 → 16,889 s (−25,0 %) | Hostrauschen; `Rprof` −2,6 %; `generate_history_per_claim()` −80,1 %, `generate_annuity_probabilities()` −72,3 % `full` / −32,5 % `minimal` |
| [#69](https://github.com/56eli/aktuar2/pull/69) | `full` 16,769 → 12,661 s (−24,5 %); Kernschleife `full` n = 20 −31,6 %; `Rprof` `full` −17,1 % | `minimal` im Rauschen (4,742 → 4,881 s); gegenüber PR #56 ca. 2,8× / 4,2× |
| [#70](https://github.com/56eli/aktuar2/pull/70) | Kernschleife `full` n = 40 2,6125 → 2,4815 s (−5,0 %); XL `history` −79,2 %, `total` −44,4 % | `minimal` n = 200 −1,6 %; `future` mit geteiltem Zustand −4,9 % (direkt +0,2 % im Rauschen) |
| [#71](https://github.com/56eli/aktuar2/pull/71) | `prepare_data()` direkt `minimal` −94,5 % (119,85 → 6,65 ms), `full` −65,4 % (367,8 → 127,3 ms); Standard `minimal`/`full` je −18,2 % | Base-R-Neufassung der übrigen `prepare_data()`-Schritte |
| [#72](https://github.com/56eli/aktuar2/pull/72) | `generate_xl_indices_per_claim()` 2,58 → 0,82 / 8,17 → 3,45 ms; `pools2matrix()` 11,23 → 2,68 / 25,26 → 7,49 ms; Standard `minimal` Median −10,0 % | `full` Standardlauf +1,7 % im Rauschen |
| [#73](https://github.com/56eli/aktuar2/pull/73) | `Rprof`: `.sicr_batch_build()` 0,510 → 0 s `full` / 0,400 → 0 s `minimal`; Standard `minimal` Median −4,9 % (Paar-Median −10,5 %) | `full` Standardlauf +2,3 % im Rauschen; entfernte Build-Zeit per `Rprof` belegt |
| [#74](https://github.com/56eli/aktuar2/pull/74) | `methode_m3.R minimal 10` −27,9 %, Serienblock −70,3 %; `full 2` gesamt −20,5 %; isoliert `sicr_series()` n = 5 `full` 1,499 → 0,495 s | Standardbericht 0 % (nutzt `sicr_batch()`, nicht `sicr_series()`) |
| [#75](https://github.com/56eli/aktuar2/pull/75) | Standard `minimal` 3,676 → 3,187 s (−13,3 %), `full` 10,692 → 10,193 s (−4,7 %); Kernschleife `minimal` n = 200 −49,0 % | `full` n = 20 nur −3,6 % im Rauschen; `Rprof` −9,8 % / −5,1 % |
| [#76](https://github.com/56eli/aktuar2/pull/76) | Standard `minimal` 3,455 → 2,440 s (−29,4 %), `full` 10,302 → 9,294 s (−9,8 %); Backtest −31,1 % / −22,3 % | `Rprof` −36,5 % / −18,7 % |
| [#77](https://github.com/56eli/aktuar2/pull/77) | Standard `full` 9,126 → 8,622 s (−5,5 %), Benutzer-CPU −6,4 %; `prepare_data()` `full` 129,8 → 100,8 ms, `claims_data_ok()` −90,4 % | `minimal` Benutzer-CPU −1,9 %, Wanduhr unter Hostlast stark schwankend |
| [#78](https://github.com/56eli/aktuar2/pull/78) | `full` Benutzer-CPU 7,941 → 7,572 s (−4,6 %, **knapp unter 5-%-Ziel**); Wanduhr-Paar-Median −5,9 %; `minimal` CPU −2,7 %; nichtlineare Pool-Tails `full` 18,1× / 24,4× schneller | Hostlast-Rauschen (ca. 2,4–3,6); nichtlineare Tails `minimal` 4,8× / 3,4× |

**Einordnung.** Der Gesamtgewinn ist die Summe vieler kleiner, bitgleicher Schritte: Die
größten Anteile kommen aus Case-Caching und Setup-Sharing, den Kernschleifen- und
Base-R-`prepare_data()`-Umbauten sowie der Szenario-/Backtest-Kontext-Architektur. Mehrere
Standardlauf-Messungen lagen im Hostrauschen; die Tabelle nennt deshalb jeweils die
belastbareren direkten oder Profil-Belege. PR #78 verfehlte sein eigenes 5-%-Ziel auf `full`
mit −4,6 % Benutzer-CPU knapp, lieferte aber den gemeinsamen `sicr()`-Setup-Kontext und
18,1×/24,4× schnellere nichtlineare Pool-Tails. Alle Änderungen sind regressionslos; es gibt
keine Änderung an Defaults, Methodenregeln, `sicr` 1.1.1 oder versionierten Ergebnis-CSVs.

### Owner-Entscheidungen und offene Punkte

| Thema | Stand (2026-12-16) | Link |
|---|---|---|
| M1 E1–E3 (Ausgabeform, Quellen, Freigabe) | Option A bestätigt: getrennte Ausweisung bleibt Default, keine kombinierte Ausgabe implementiert | [`methode/M1_Regeln.md`](methode/M1_Regeln.md) |
| M4 Alt-Schäden-Ausschluss | Option A bestätigt: paperkonformer Ausschluss bleibt Default, keine stille Änderung | [`methode/M4_AltSchaeden.md`](methode/M4_AltSchaeden.md) |
| M5 (Tail-Form, `annuity_tail`, Sterblichkeit/Generationstafel) | Option A bestätigt: paperkonforme Defaults beibehalten | [`methode/M5_Entscheidung.md`](methode/M5_Entscheidung.md) |
| M6 (Überdispersionsprüfung, Zellbündelung, `alpha`, Zählmethode) | Option A bestätigt: paperkonforme Defaults beibehalten | [`methode/M6_Kalibrierung.md`](methode/M6_Kalibrierung.md) |
| Realdaten-Kalibrierung | FR/Proxy-only-Kalibrierungslauf M3–M6 auf dem öffentlichen CASdatasets-Feuerbestand abgeschlossen (PR #52; französisch, Proxy-Indizes, ohne Renten/RV, keine Rohdaten im Repo); deutsche Realkalibrierung zurückgestellt: deutsche Einzelschäden, Renten/Sterblichkeit und echte RV fehlen (Owner-Upload oder Versichererkooperation/NDA); Checkliste liegt vor | [`methode/Realdaten.md`](methode/Realdaten.md), [`methode/Realdaten_Anforderung.md`](methode/Realdaten_Anforderung.md) |
| M8/Punkte 9–11 (gemeinsame Kalenderjahr-Schocks, AAD/AAL, unterjährige Sichten) | ohne belastbare Evidenz bzw. Owner-Bedarf zurückgestellt; keine Default-Änderung | [`methode/M8_Evidenz.md`](methode/M8_Evidenz.md), [`analyse/empfehlungen_methode.md`](analyse/empfehlungen_methode.md) |

Die [Datenanforderungs-Checkliste](methode/Realdaten_Anforderung.md) bleibt die Vorlage für
künftige deutsche Bestände; die deutsche Realkalibrierung bleibt zurückgestellt, bis der
Owner geeignete Bestände liefert oder Versichererkooperation/NDA möglich ist. Der
FR/Proxy-only-Kalibrierungslauf M3–M6 auf dem öffentlichen CASdatasets-Feuerbestand, seine
Grenzen und die Wege nach vorn stehen in [`methode/Realdaten.md`](methode/Realdaten.md). Die
statische GitHub-Pages-Seite liegt unter [`docs/index.html`](docs/index.html) und ist unter
[https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/) veröffentlicht. Annahmen,
Abgrenzung zu `sicr`/R und Rechenbeispiele stehen in [`docs/README.md`](docs/README.md);
der geschützte `/sicr`-Dienst unter
[https://tanjaki.duckdns.org/sicr/](https://tanjaki.duckdns.org/sicr/) führt dagegen die
vollständige vendored `sicr`-1.1.1-Pipeline per webR/R im Browser aus, ergänzt um
CSV-Uploads und -Exporte sowie die optionale browser-adaptierte Methodendiagnose/Backtest-
Schicht; Realdaten-Uploads laufen über einen separaten Empfänger hinter demselben Login-Gate.

<a id="anhang-aufbau-reproduktion-und-hinweise"></a>
## Anhang: Aufbau, Reproduktion und Hinweise

### Aufbau des Repositories

| Pfad | Inhalt |
|---|---|
| [`bericht/bericht.md`](bericht/bericht.md) | Konsolidierter Prüfbericht mit Grafiken, gerendert aus `bericht.Rmd` |
| [`artefakt/sicr_methode.html`](artefakt/sicr_methode.html) | Selbstenthaltene HTML-Präsentation: Methode, Befunde, Wirkung, Empfehlungen |
| [`docs/`](docs/index.html) | Statische, selbstenthaltene GitHub-Pages-Seite mit interaktivem, vereinfachtem Rechenmodell (M1-/M5-/M6-Motive); Annahmen und Beispiele in [`docs/README.md`](docs/README.md) |
| [`analyse/`](analyse/) | Sechs Gruppenanalysen A–F mit je einem Abschnitt pro Funktion, die [Paperabgleich-Matrix](analyse/paper_abgleich.md) und die [Empfehlungen zur Methode](analyse/empfehlungen_methode.md) |
| [`befunde/`](befunde/) | `test-<ID>.R`: ein Test je Fehler; grün heißt, der Fehler besteht in sicr 1.1.1 |
| [`verbesserungen/`](verbesserungen/) | `<ID>.R`: Korrekturen und Verbesserungen als Funktionen `<name>_v()`; gemeinsame Fassung je Funktion, Laden über `laden.R`, Übersicht in [`README.md`](verbesserungen/README.md) |
| [`methode/`](methode/) | Lauffähige Umsetzungen der methodischen Empfehlungen (M1/M1b, M2, Standardlauf, E2E, Validierung, M3–M6, M8-Evidenzprüfung, Realdaten-Status, FR/Proxy-only-Kalibrierung und -Checkliste), Übersicht in [`README.md`](methode/README.md) |
| [`tests/verbesserungen/`](tests/verbesserungen/), [`tests/methode/`](tests/methode/) | Gleichheits-, Kombinations- und Validierungstests gegen das Original; Tests der methodischen Umsetzungen |
| [`bench/`](bench/) | Benchmarks der Effizienzvorschläge (`bench::mark`) |
| [`gegenpruefung/`](gegenpruefung/) | Unabhängige Gegenprüfung (Runde 2), Both-ways-Nachweise, Urteile und Handoff `upstream.md` |
| [`nachpruefung/`](nachpruefung/) | Unabhängige Nachprüfung (Runde 3): Mutanten, Wirkungs- und Benchmark-Spannen |
| [`archiv/`](archiv/) | Historische Arbeitsdokumente und Protokolle früherer Prüfrunden |
| [`daten/`](daten/), [`ergebnisse/`](ergebnisse/) | Zuordnung Befund–Methodenschritt; Testergebnisse, Benchmarks, Mess- und Ergebnis-CSVs (inklusive der kleinen FR/Proxy-only-Kalibrierungs-CSVs) |
| [`skripte/`](skripte/), [`docker/`](docker/) | Testlauf, Benchmarks, Metriken, Grafiken, Rendern, Methoden-Messläufe; Image mit R 4.4.2 und sicr 1.1.1 |

**IDs:** `<Gruppe>-F<nn>` Fehler · `-V<nn>` Verbesserung · `-H<nn>` Hinweis ·
`-K<nn>` Korrektheitsnachweis.
Gruppen: A Kernsimulation · B Datenaufbereitung · C IBNR, Sonderschäden, Rückversicherung ·
D Renten und Basisschäden · E Ausgabe und Eingabeprüfungen · F Plots und Backtesting.

**Schwere:** *kritisch*: Reserve oder Verteilung im Normalfall falsch · *hoch*: falsch in
realistischen Datenlagen · *mittel*: Randfall oder Absturz · *niedrig*: Stil, Doku.

### Reproduzieren

```sh
docker build -t aktuar-r:1 docker
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work aktuar-r:1 Rscript skripte/umgebung.R
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work aktuar-r:1 Rscript skripte/tests_ausfuehren.R
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work aktuar-r:1 Rscript skripte/pruefe_guards.R
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work aktuar-r:1 Rscript skripte/render.R
```

Eine einzelne Testdatei lässt sich mit `Rscript skripte/einzeltest.R <datei>` ausführen; die
vollständige Suite und die Wächterprüfungen entsprechen dem CI-Lauf. Die Messläufe je
Baustein:

- **M1 und M1b:** `Rscript skripte/methode_m1.R minimal 50` (oder `full 10`);
  `Rscript skripte/methode_m1b.R minimal 5 5 2` (oder `full 2 3 2`, optional als fünftes
  Argument `calendar_year` für die Kalenderjahr-Kohorte).
- **M2 und Standardlauf:** `Rscript skripte/methode_m2.R minimal 10` (oder `full 5`);
  `Rscript skripte/methode_standard.R minimal 5 5 2` (oder `full 2 3 2`) für M1 + M2 samt
  M3/M5-Backtest-Zeitreihe.
- **Geschwindigkeitsmessung (Issue #55):** `Rscript skripte/methode_geschwindigkeit.R`
  misst Komponentenzeiten und Funktionsprofil für `minimal`/`full` mit festen Seeds;
  Vorher-Werte in [`methode/README.md`](methode/README.md#geschwindigkeitsmessung-issue-55-schritt-1),
  gebatchte Simulation und Nachher-Werte in
  [`methode/README.md`](methode/README.md#gebatchte-simulation-issue-55-schritt-2); die
  Kernschleifen-Optimierungen aus Schritt 5 stehen unter
  [`methode/README.md`](methode/README.md#kernschleifen-optimierungen-issue-55-schritt-5).
- **M3 und M4:** `Rscript skripte/methode_m3.R minimal 10` (oder `full 2`);
  `Rscript skripte/methode_m4.R minimal 10` (oder `full 5`);
  `Rscript skripte/methode_m4_adaptive.R minimal 5` (oder `full 2`);
  `Rscript skripte/methode_m4_eb.R minimal 5` (oder `full 2`).
- **M5:** `Rscript skripte/methode_m5.R minimal 5` (oder `full 2`);
  `Rscript skripte/methode_m5_backtest.R minimal 5` (oder `full 2`);
  `Rscript skripte/methode_m5_kalibrierung.R minimal 5` (oder `full 2`).
- **M6:** `Rscript skripte/methode_m6_backtest.R minimal 10` (oder `full 10`);
  `Rscript skripte/methode_m6_kalibrierung.R minimal 2` (oder `full 2`).
- **Validierung, E2E und M8:** `Rscript skripte/methode_validierung.R minimal` (oder `full`);
  `Rscript skripte/methode_e2e.R` (optional `R n`);
  `Rscript skripte/methode_m8.R minimal 100` (oder `full 100`).
- **Realdaten-Kalibrierung (FR/Proxy-only):**
  `Rscript skripte/methode_kalibrierung_casdatasets.R <sicr-claims-fire.csv> <historic_indices_1992_2007.csv> <exposure_1992_2007.csv> ergebnisse 2 42`
  (Eingaben nicht im Repository; Herkunft, Hashes und Grenzen in
  [`methode/Realdaten.md`](methode/Realdaten.md)).

Die vollständigen Befehle für Metriken, Benchmarks, Wirkungs- und Mutantenprüfungen stehen im
Abschnitt [Reproduktion](bericht/bericht.md#reproduktion) des Berichts, in
[`nachpruefung/README.md`](nachpruefung/README.md) und in
[`gegenpruefung/reproduktion.md`](gegenpruefung/reproduktion.md). Die Both-ways-Rohdaten
werden mit `Rscript gegenpruefung/skripte/both_ways_auswerten.R` zu
`gegenpruefung/both_ways.csv` ausgewertet.

### Hinweise

- Der DAV-Bericht liegt aus urheberrechtlichen Gründen nicht im Repository; er ist verlinkt
  und wird mit Seitenzahl zitiert. Die Seitenextrakte
  `gegenpruefung/paper/seite_*.txt` werden nicht eingecheckt (Erzeugung in
  [`gegenpruefung/reproduktion.md`](gegenpruefung/reproduktion.md)).
- Lizenz: [GPL-3](LICENSE) wie sicr, weil Korrekturen und Verbesserungen aus dessen Code
  abgeleitet sind.
- Die GitHub-Action [`r-tests.yml`](.github/workflows/r-tests.yml) führt Tests,
  Wächterprüfungen, das Rendern und die Node-Tests der Methodenseite bei jedem Push aus; das
  Docker-Image nutzt R 4.4.2 und sicr 1.1.1 (Commit `c0ad2ad`).
