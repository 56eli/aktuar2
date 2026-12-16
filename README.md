# sicr 1.1.1: Prüfung von Paperkonformität, Rechenfehlern und Verbesserungen

Geprüft wurde das R-Paket [sicr](https://github.com/dskowasch/sicr) von Dirk Skowasch in Version 1.1.1
(Commit `c0ad2ad`) gegen den DAV-Ergebnisbericht [„Stochastische Einzelschadenreservierung“ vom
04.02.2025](https://aktuar.de/content/PDF/Fachwissen/2025-02-04_DAV_SV_EB_Stochastische_Einzelschadenreservierung.pdf).
Die Prüfung umfasst alle 83 Funktionen, stützt sich auf ausführbare Tests, eine unabhängige Gegenprüfung und
eine Nachrechnung mit eigenen Mutanten. Belegt sind 30 Fehler; zusätzlich liegen 12 Verbesserungsvorschläge
als lauffähiger Code vor.

Die Quelldateien und die Vignette von sicr 1.1.1 (Commit `c0ad2ad`) liegen nicht in diesem Repository.
Die in den Gruppenanalysen, Tests und Korrekturen genannten Dateinamen (`sicr.R`, `data_checks.R`, …),
Vignettenverweise (`vignettes/sicr.Rmd`) und Zeilenangaben („Z. …“, „Zeile …“) beziehen sich auf dessen
Quellcode und Vignette am Commit `c0ad2ad`
([`R/`](https://github.com/dskowasch/sicr/tree/c0ad2ad/R),
`vignettes/`); Funktionsverweise nennen die Paketfunktion. Die in `gegenpruefung/urteile.csv` genannten
Seitenextrakte `gegenpruefung/paper/seite_*.txt` werden nicht eingecheckt (Erzeugung in
[`gegenpruefung/reproduktion.md`](gegenpruefung/reproduktion.md)).

**Kernergebnis.** Das Verfahren ist im Kern paperkonform. Kein Befund ist kritisch; acht Fehler sind hoch und
in realistischen Datenlagen oder bei gesetzten Parametern reserve- oder auswertungsrelevant: positionsabhängige
Zuordnungen (B-F01, C-F03, D-F03, E-F02), Indexjahrabhängigkeit der künftigen Basisrenten (D-F07),
Nachlaufgrenzen (A-F01), XL-Aggregation (E-F01) und Backtesting (F-F01). sicr 1.1.1 ist mit kontrollierten
Eingaben und den mitgelieferten Korrekturen einsetzbar; vor produktivem Einsatz sollten die acht hohen Befunde
behoben oder durch Validierung und Korrekturen abgefangen werden.

**→ [Vollständiger Prüfbericht](bericht/bericht.md)**

**→ [Präsentation (HTML, offline nutzbar)](artefakt/sicr_methode.html)**

**→ [Befunde für den Paketautor (Handoff)](gegenpruefung/upstream.md)**

## Ergebnis auf einen Blick

| | |
|---|---|
| Prüfgegenstand | sicr 1.1.1, Commit `c0ad2ad`; 83 Funktionen (77 exportiert, 6 intern) in 17 Dateien |
| Paperkonformität | 46 eigene Prüfpunkte, aus Kapitel 2 abgeleitet (der DAV-Bericht hat keinen Anhang D): 31 konform · 10 konform mit belegtem Fehler · 2 methodisch abweichend · 2 optional · 1 ohne Paperbezug · 0 fehlend |
| Befunde | 30 belegt: 0 kritisch · 8 hoch · 17 mittel · 5 niedrig |
| Wirkung (Beispieldaten) | A-F01 −2,9 bis −5,0 % Poolmasse · D-F01 +1,86 % Rentenzahlungen · D-F07 −10,6 % künftige Basisrenten · E-F01 −7,04 % zediertes XL / +2,91 % netto (Priorität 500 Tsd., n = 1) · F-F01 +5,95 % Ist-Wert im Vignettenfall |
| Verbesserungen | 12 Vorschläge: 6 messbar schneller (1,7–2,0× bis 8,2–11,4×), 2 langsamer (nur Lesbarkeit), 4 ohne Benchmark |
| Absicherung | 156 `test_that`-Blöcke mit 2367 Erwartungen, alle grün; 30/30 Befunde both-ways geprüft (Original, Korrektur, Mutant), davon 10/10 unabhängig gestichprobt; 12/12 Verbesserungsmutanten erkannt; CI mit Render- und Wächterprüfungen |

## Die acht hohen Befunde

| ID | Betroffene Funktion | Befund und fachliche Folge | Messung (Beispieldaten) |
|---|---|---|---|
| A-F01 | `generate_pools()` | Ausreißergrenzen werden bei Nachlaufpools erst nach der Hochskalierung angewandt; die wirksame Grenze ist um den Tail-Faktor zu streng | −2,9 bis −5,0 % Nachlaufpoolmasse (Grenzen 0/500 Tsd. bis 0/100 Tsd.) |
| B-F01 | `expand_historic_indices()` | Historische Indizes werden nach Zeilenposition statt nach Kalenderjahr zugeordnet; unsortierte Reihen werden still verfälscht | 20,4 % der Jahre mit falschem Index (Permutation, Seed 42) |
| C-F03 | `get_expected_ibnr_numbers()` | Exposure wird nach Zeilenposition statt nach Anfalljahr zugeordnet | 38,3 statt 43,9 erwartete IBNR-Schäden (Permutation, Seed 42) |
| D-F03, E-F02 | `compute_small_claims()`, `aggregate_large_claims_results()` | Quota-Share wird positions- statt anfalljahrabhängig zugeordnet; zwei IDs desselben Musters | 22 von 35 Anfalljahren falsch, bis 50 Prozentpunkte Abweichung |
| D-F07 | `generate_small_claims_future_annuities()` | Künftige Basisrenten hängen vom gewählten Indexjahr ab (Faktor `I(Anfalljahr)/I(Indexjahr)`) | −10,6 % bei Indexjahr 2022 gegenüber 2018 |
| E-F01 | `aggregate_large_claims_results()` | XL-Anteil der IBNR-Zeilen fehlt in `large_ceded_xl_payments`; die Nettoreserve ist zu hoch | 0 % im Standardbeispiel; mit Priorität 500 Tsd. −7,04 % zediertes XL, +2,91 % netto (n = 1) |
| F-F01 | `backtesting_1y_per_reserve_class()`, `backtesting_1y_per_origin_year()` | Backtesting vergleicht nominale Prognose mit auf das Indexjahr deflationierten Ist-Werten | Faktor 1,0595 (+5,95 %) im Vignettenfall (Indexjahr 2022, Backtest 2023) |

Belege: `befunde/test-<ID>.R`; Korrekturen: `verbesserungen/<ID>.R`. Die Permutationszahlen zu B-F01, C-F03 und
D-F03/E-F02 hängen von der Zeilenreihenfolge ab und illustrieren den Mechanismus.

## Empfehlungen

### Für die Paketpflege

1. **D-F07, A-F01 und E-F01 zuerst beheben.** Sie wirken direkt auf Reserve oder Poolmasse; die Korrekturen
   liegen in `verbesserungen/D-F07.R`, `verbesserungen/A-F01.R` und `verbesserungen/E-F01.R`.
2. **Positionszuordnung durch `match()` ersetzen und Eingaben validieren.** B-F01, C-F03, D-F03 und E-F02
   ordnen Daten nach Zeilenposition statt nach Jahr zu; bei unsortierter Eingabe entstehen ohne Meldung falsche
   Werte. Die Korrekturen folgen dem Muster, das sicr an anderer Stelle bereits nutzt.
3. **Backtesting und Sterbealter angleichen.** F-F01 nominal gegen nominal vergleichen (oder die Prognose auf das
   Indexjahr deflationieren); D-F01 bei bekannten Renten `q(x+1)` ansetzen.
4. **Systemische Muster an der Wurzel schließen.** `1:n`- und `2:(n-1)`-Schleifen gegen leere und einspaltige
   Eingaben absichern (B-F03, D-F04, D-F05, D-F06, E-F03, F-F03), Parameterprüfungen vervollständigen (B-F02,
   E-F04, E-F06, E-F07) und die Paper-Abweichungen C-F05 (letztes Abwicklungsjahr im additiven
   Spätgroßschadenmodell) sowie AAD/AAL in der Rückversicherung schließen oder klar dokumentieren. Die
   Korrektur zu E-F07 weist RV-Datensätze mit AAD/AAL-Spalten ausdrücklich ab.

### Für die Anwendung von sicr 1.1.1

- **Eingabedaten prüfen:** Indexreihen, Exposure und RV-Daten nach Anfalljahr sortieren und auf Vollständigkeit
  prüfen oder die `match()`-Korrekturen verwenden.
- **Rückversicherung:** Aggregate mit XL und Spätgroßschäden nicht ungeprüft verwenden (E-F01); die
  Quotenabgabe hängt bei unsortierten RV-Daten von der Zeilenposition ab (E-F02).
- **Indexierung und Renten:** Das Indexjahr fest dokumentieren; künftige Basisrenten sind in sicr 1.1.1 vom
  Indexjahr abhängig (D-F07). Die Sterbekonvention bekannte Renten (D-F01) gegen die Jahrgangsmethode prüfen.
- **Backtesting:** Prognose und Ist-Wert auf derselben Preisbasis vergleichen (F-F01).
- **Korrekturen:** Die Dateien in `verbesserungen/` sind Einzelkorrekturen zum Nachvollziehen, kein gepflegter
  Fork. Gemeinsam laden lassen sie sich mit `source("verbesserungen/laden.R"); lade_korrekturen()`;
  zusammengeführte Funktionen, Validierung und AAD/AAL-Abgrenzung beschreibt
  [`verbesserungen/README.md`](verbesserungen/README.md). Der Handoff für den Paketautor steht in
  [`gegenpruefung/upstream.md`](gegenpruefung/upstream.md).

### Für die Weiterentwicklung der Methode

Eine priorisierte Liste methodischer Verbesserungen (Best Value zuerst) steht in
[`analyse/empfehlungen_methode.md`](analyse/empfehlungen_methode.md): Verteilung und Risikomaße,
Pool- und Parameterdiagnostik, Backtesting, Poolstabilität mit gekürzten Historien, Nachlauf und
Renten, stochastische Spätgroßschadenzahlen sowie bedingt AAD/AAL und gemeinsame Kalenderschocks.
M1 (Realisationsausgabe, Quantile/VaR/TVaR, Unterdeckungswahrscheinlichkeit, Monte-Carlo-Fehler;
äußerer Schaden-Bootstrap mit optionaler Kalenderjahr-Kohorte und Szenario-Ensemble mit getrennten
Komponenten) ist in [`methode/M1.R`](methode/M1.R) und
[`methode/M1b.R`](methode/M1b.R) umgesetzt, die Regeln für eine kombinierte
Unsicherheitsaussage stehen in
[`methode/M1_Regeln.md`](methode/M1_Regeln.md) (Owner-Entscheidung E1–E3: Option A; weiter
getrennte Ausweisung, keine stille Addition), M2 (Pool- und
Parameterdiagnostik, Szenario-/Tornado-Hülle) in [`methode/M2.R`](methode/M2.R), der
gemeinsame Standardlauf M1 + M2 (mit optionalem M3/M5-Backtest/Zeitreihe) in
[`methode/Standard.R`](methode/Standard.R), M3
(Ultimate-Backtesting, Kalibrierung aus eigener Historie, Verteilungsabdeckung) in
[`methode/M3.R`](methode/M3.R), M4 (Poolstabilität: IBNR-Pools und dünne
Pretail-/Nachlaufklassen fest oder adaptiv bündeln, Mindestpoolgröße, gekürzte Historien prüfen,
das Jahr des Großwerdens aus den vollen Jahrgängen schätzen, feste/adaptive Varianten mit der
M3-Abdeckung validieren, optional hierarchisches/empirisches-Bayes-Pooling über Jahre und
Reserveklassen mit ausgewiesener Pooling-Unsicherheit; Alt-Schäden-Ausschluss mit
Owner-Entscheidung Option A in
[`methode/M4_AltSchaeden.md`](methode/M4_AltSchaeden.md)) in
[`methode/M4.R`](methode/M4.R), M5 (Nachlauf, Renten-Nachlauf mit
belegtem Verdacht und optionaler getrennter Renten-Sensitivität, nichtlineare Tail-Form optional,
M/T-/Sterblichkeits-/Generationstafel-Szenarien, Kalibrierungs-/Diagnoseauswertung mit
M3-Abdeckung und Ultimate-Backtesting, Kalibrierungsdiagnose mit Empfehlung und
Owner-Entscheidung Option A in [`methode/M5_Entscheidung.md`](methode/M5_Entscheidung.md),
Zeitreihe über Bewertungsstichtage/Versionssätze mit Drift-Hinweis) in
[`methode/M5.R`](methode/M5.R) und M6 (stochastische
Spätgroßschadenzahlen: Poisson-/Negativ-Binomial-Zählschicht um die additive Erwartungsmatrix,
Überdispersionsprüfung, optionale `alpha`-MLE und Zellbündelung, deterministische Fassung als
Vergleichsfall, nichtparametrischer multiplikativer O/E-Bootstrap der additiven
Faktoren/Residuen als explizite Alternative, Validierung der Verteilung mit der M3-Abdeckung im
Vignetten-/Beispielszenario, Kalibrierungsdiagnose von Überdispersionsprüfung, Zellbündelung,
`alpha`-Schätzer und Bootstrap samt synthetischer NB2-/Poisson-Kalibrierung mit
Empfehlung und Owner-Entscheidung Option A in [`methode/M6_Kalibrierung.md`](methode/M6_Kalibrierung.md))
in [`methode/M6.R`](methode/M6.R), die End-to-End-Validierung mit
synthetischer Wahrheit (Gamma-DGP, Normalisierung, Permutations- und Failure-Injection-Prüfung,
Bias-/Abdeckungs-/SBC-Lauf) in [`methode/E2E.R`](methode/E2E.R) und die zentrale Eingabe- und
Annahme-Prüfung samt Reconciliation (Jahreszuordnung, Exposure-Vollständigkeit, G gegen
RV-Priorität, M/T-Konsistenz, bestehende Eingabeprüfungen, Brutto = Zediert + Netto) in
[`methode/Validierung.R`](methode/Validierung.R); für M8 zeigt die reproduzierbare
Evidenzprüfung auf den vorhandenen Beispiel-/synthetischen Daten keine belastbare gemeinsame
Kalenderjahr-Wirkung in den M3-Residuen ([`methode/M8_Evidenz.md`](methode/M8_Evidenz.md),
[`methode/M8.R`](methode/M8.R)), daher bleiben die Punkte 9–11 aus Issue #25 ohne
Default-Änderung zurückgestellt. Messung und offene Teile stehen in
[`methode/README.md`](methode/README.md).

Der Owner hat am 2026-12-16 die empfohlenen Optionen bestätigt („1-4 sounds good“):
Alt-Schäden-Ausschluss Option A ([`methode/M4_AltSchaeden.md`](methode/M4_AltSchaeden.md)),
M1 E1–E3 jeweils Option A ([`methode/M1_Regeln.md`](methode/M1_Regeln.md)),
M5 Option A für alle drei Themen ([`methode/M5_Entscheidung.md`](methode/M5_Entscheidung.md))
und M6 Option A für alle vier Themen ([`methode/M6_Kalibrierung.md`](methode/M6_Kalibrierung.md));
die paperkonformen Defaults bleiben unverändert. Reale Bestände für die Kalibrierung sind
zurückgestellt, da die Prüfung frei verfügbarer Abwicklungsdreiecks-Datensätze kein passendes
`sicr`-fähiges Schema ergab ([`methode/Realdaten.md`](methode/Realdaten.md)); die
[`Datenanforderungs-Checkliste`](methode/Realdaten_Anforderung.md) nennt die benötigten
Felder, Schemata und Vorgaben für reale Bestände.

## Paperkonformität

Die eigene Checkliste D.1–D.11 umfasst 46 Punkte aus Kapitel 2 des DAV-Ergebnisberichts; das Paper selbst hat
keinen Anhang D. 31 Punkte sind konform, 10 durch einen belegten Fehler beeinträchtigt, 2 methodisch abweichend
(C-F05, AAD/AAL in der Rückversicherung), 2 optional (Großschadenschwelle G, Ultimate-Backtesting) und 1 ohne
Paperbezug (D.11.4). Die vollständige Matrix mit Codefundstellen und Begründung steht in
[`analyse/paper_abgleich.md`](analyse/paper_abgleich.md).

## Methodische Absicherung

Jeder Fehler ist durch einen testthat-Test belegt (`befunde/test-<ID>.R`): Der Test ist grün, solange der Fehler
in sicr 1.1.1 besteht, und prüft, wo vorhanden, zusätzlich die Korrektur. Die Befunde wurden unabhängig
gegengeprüft (Both-ways: Original grün, Korrektur rot, Mutant rot) und in einer zweiten Runde mit eigenen
Mutanten für 10 der 30 Fehler sowie für alle 12 Verbesserungen nachgeprüft. Die Testsuite umfasst 156
`test_that`-Blöcke mit 2367 Erwartungen; die GitHub-Action führt Tests, Wächterprüfungen und das Rendern bei
jedem Push aus. Einzelheiten: [`bericht/bericht.md`](bericht/bericht.md),
[`gegenpruefung/bericht.md`](gegenpruefung/bericht.md), [`nachpruefung/bericht.md`](nachpruefung/bericht.md).

## Aufbau des Repositories

| Pfad | Inhalt |
|---|---|
| [`bericht/bericht.md`](bericht/bericht.md) | Konsolidierter Prüfbericht mit Grafiken, gerendert aus `bericht.Rmd` |
| [`artefakt/sicr_methode.html`](artefakt/sicr_methode.html) | Selbstenthaltene HTML-Präsentation: Methode, Befunde, Wirkung, Empfehlungen |
| [`analyse/`](analyse/) | Sechs Gruppenanalysen A–F mit je einem Abschnitt pro Funktion, die [Paperabgleich-Matrix](analyse/paper_abgleich.md) und die [Empfehlungen zur Methode](analyse/empfehlungen_methode.md) |
| [`befunde/`](befunde/) | `test-<ID>.R`: ein Test je Fehler; grün heißt, der Fehler besteht in sicr 1.1.1 |
| [`verbesserungen/`](verbesserungen/) | `<ID>.R`: Korrekturen und Verbesserungen als Funktionen `<name>_v()`; gemeinsame Fassung je Funktion, Laden über `laden.R`, Übersicht in [`README.md`](verbesserungen/README.md) |
| [`methode/`](methode/) | Lauffähige Umsetzungen der methodischen Empfehlungen (M1 in `M1.R`/`M1b.R`, M2 in `M2.R`, Standardlauf M1 + M2 mit optionalem M3/M5-Backtest in `Standard.R`, End-to-End-Validierung in `E2E.R`, Eingabe-/Annahme-Prüfung und Reconciliation in `Validierung.R`, M3 in `M3.R`, M4 in `M4.R` mit Entscheidungsvorlage `M4_AltSchaeden.md`, M5 in `M5.R` mit Entscheidungsvorlage `M5_Entscheidung.md`, M6 in `M6.R` mit Kalibrierung/Entscheidungsvorlage `M6_Kalibrierung.md`, M8-Evidenzprüfung in `M8.R` mit [`M8_Evidenz.md`](methode/M8_Evidenz.md), Realdaten-Status `Realdaten.md` und Datenanforderungs-Checkliste `Realdaten_Anforderung.md`), Übersicht in [`README.md`](methode/README.md) |
| [`tests/verbesserungen/`](tests/verbesserungen/), [`tests/methode/`](tests/methode/) | Gleichheits-, Kombinations- und Validierungstests gegen das Original; Tests der methodischen Umsetzungen |
| [`bench/`](bench/) | Benchmarks der Effizienzvorschläge (`bench::mark`) |
| [`gegenpruefung/`](gegenpruefung/) | Unabhängige Gegenprüfung (Runde 2), Both-ways-Nachweise, Urteile und Handoff `upstream.md` |
| [`nachpruefung/`](nachpruefung/) | Unabhängige Nachprüfung (Runde 3): Mutanten, Wirkungs- und Benchmark-Spannen |
| [`archiv/`](archiv/) | Historische Arbeitsdokumente und Protokolle früherer Prüfrunden |
| [`daten/`](daten/), [`ergebnisse/`](ergebnisse/) | Zuordnung Befund–Methodenschritt; Testergebnisse, Benchmarks und Metriken als CSV |
| [`skripte/`](skripte/), [`docker/`](docker/) | Testlauf, Benchmarks, Metriken, Grafiken, Rendern; Image mit R 4.4.2 und sicr 1.1.1 |

**IDs:** `<Gruppe>-F<nn>` Fehler · `-V<nn>` Verbesserung · `-H<nn>` Hinweis · `-K<nn>` Korrektheitsnachweis.
Gruppen: A Kernsimulation · B Datenaufbereitung · C IBNR, Sonderschäden, Rückversicherung · D Renten und
Basisschäden · E Ausgabe und Eingabeprüfungen · F Plots und Backtesting.

**Schwere:** *kritisch*: Reserve oder Verteilung im Normalfall falsch · *hoch*: falsch in realistischen
Datenlagen · *mittel*: Randfall oder Absturz · *niedrig*: Stil, Doku.

## Reproduzieren

```sh
docker build -t aktuar-r:1 docker
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work aktuar-r:1 Rscript skripte/umgebung.R
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work aktuar-r:1 Rscript skripte/tests_ausfuehren.R
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work aktuar-r:1 Rscript skripte/pruefe_guards.R
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/work -w /work aktuar-r:1 Rscript skripte/render.R
```

Eine einzelne Testdatei lässt sich mit `Rscript skripte/einzeltest.R <datei>` ausführen; die vollständige
Suite und die Wächterprüfungen entsprechen dem CI-Lauf. Den Messlauf zu M1 startet
`Rscript skripte/methode_m1.R minimal 50` (oder `full 10`), den zweiten M1-Schritt mit
Bootstrap und Szenario-Ensemble `Rscript skripte/methode_m1b.R minimal 5 5 2` (oder
`full 2 3 2`, optional fünftes Argument `calendar_year` für die Kalenderjahr-Kohorte), die
Pooldiagnose mit Szenarien `Rscript skripte/methode_m2.R minimal 10`
(oder `full 5`), der gemeinsame Standardlauf M1 + M2 samt M3/M5-Backtest-Zeitreihe
`Rscript skripte/methode_standard.R minimal 5 5 2` (oder `full 2 3 2`), das
Backtesting `Rscript skripte/methode_m3.R minimal 10` (oder `full 2`) und
die Poolstabilität `Rscript skripte/methode_m4.R minimal 10` (oder `full 5`), die
M4-Kalibrierung fester/adaptiver Schwellen mit M3-Abdeckung
`Rscript skripte/methode_m4_adaptive.R minimal 5` (oder `full 2`), der M4-EB-Pooling-Vergleich
`Rscript skripte/methode_m4_eb.R minimal 5` (oder `full 2`) und die
Nachlauf-/Sterblichkeitsszenarien `Rscript skripte/methode_m5.R minimal 5` (oder `full 2`)
die M5-Kalibrierungs-/Diagnoseauswertung mit M3-Zeitreihe
`Rscript skripte/methode_m5_backtest.R minimal 5` (oder `full 2`), die
M5-Kalibrierungsdiagnose mit Entscheidungsvorlage
`Rscript skripte/methode_m5_kalibrierung.R minimal 5` (oder `full 2`) und die
M6-Validierung mit der M3-Abdeckung
`Rscript skripte/methode_m6_backtest.R minimal 10` (oder `full 10`), die
M6-Kalibrierung von Überdispersion, Zellbündelung, `alpha`-Schätzer und Bootstrap
`Rscript skripte/methode_m6_kalibrierung.R minimal 2` (oder `full 2`)
sowie die End-to-End-Validierung `Rscript skripte/methode_e2e.R` (optional `R n`), die
Eingabe-/Annahme-Prüfung mit Reconciliation `Rscript skripte/methode_validierung.R minimal`
(oder `full`) und die M8-Evidenzprüfung auf gemeinsame Kalenderjahr-Effekte
`Rscript skripte/methode_m8.R minimal 100` (oder `full 100`).

Die vollständigen Befehle für Metriken, Benchmarks, Wirkungs- und Mutantenprüfungen stehen im Abschnitt
[Reproduktion](bericht/bericht.md#reproduktion) des Berichts, in [`nachpruefung/README.md`](nachpruefung/README.md)
und in [`gegenpruefung/reproduktion.md`](gegenpruefung/reproduktion.md). Die Both-ways-Rohdaten werden
mit `Rscript gegenpruefung/skripte/both_ways_auswerten.R` zu `gegenpruefung/both_ways.csv` ausgewertet.

## Hinweise

- Der DAV-Bericht liegt aus urheberrechtlichen Gründen nicht im Repo; er ist verlinkt und wird mit Seitenzahl
  zitiert.
- Lizenz: [GPL-3](LICENSE) wie sicr, weil Korrekturen und Verbesserungen aus dessen Code abgeleitet sind.
