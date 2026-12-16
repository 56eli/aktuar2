# Empfehlungen zur Weiterentwicklung der Methode

Gegenstand ist die **Skowasch-Methode** der stochastischen Einzelschadenreservierung, wie sie der
DAV-Ergebnisbericht [„Stochastische Einzelschadenreservierung“ vom 04.02.2025](https://aktuar.de/content/PDF/Fachwissen/2025-02-04_DAV_SV_EB_Stochastische_Einzelschadenreservierung.pdf)
beschreibt und wie sie in `sicr` 1.1.1 (Commit `c0ad2ad`) umgesetzt ist.

Dieses Dokument ergänzt die Befund- und Korrekturliste in
[`bericht/bericht.md`](../bericht/bericht.md) und [`verbesserungen/`](../verbesserungen/) um
**methodische** Vorschläge: was die Methode selbst robuster oder aussagekräftiger machen würde.
Es sind keine neuen Befunde. Voraussetzung für jede Messung einer methodischen Änderung bleibt, dass
die acht hohen Befunde (D-F07, A-F01, E-F01, B-F01, C-F03, D-F03, E-F02, F-F01) sowie C-F05 und D-F01
behoben oder über die Korrekturen abgefangen sind; sonst misst man Methodenänderungen auf verzerrten
Ergebnissen. Die Vorschläge sind Empfehlungen (oc1), keine Zusage des DAV-Berichts.

## Bewertungsmaßstab

- **Wert:** erwarteter Gewinn für Best Estimate, Verteilung und Risikomaße, Brutto/Netto- und
  RV-Sicht, Robustheit bei dünner Datenlage oder Validierbarkeit.
- **Aufwand:** Modellierungs-, Daten- und Implementierungsaufwand.
- **Best Value:** hoher Wert bei niedrigem oder mittlerem Aufwand, möglichst aufbauend auf
  vorhandenen Simulations- oder Poolobjekten.

Die Einstufungen sind qualitativ aus dem DAV-Bericht und dem Prüfbericht abgeleitet und nicht an
Realbeständen gemessen. Mehrere Vorschläge greifen ausdrücklich im Bericht genannte Punkte auf
(M1 Verteilungsausgabe, M3–M6 sowie M7 AAD/AAL); M2, M8 und die getrennte Parameterunsicherheit in
M1 gehen über den Bericht hinaus.

## Stand der Umsetzung

- **M1:** umgesetzt in [`methode/M1.R`](../methode/M1.R) (erster Schritt: Realisationsausgabe,
  Risikomaße und Monte-Carlo-Fehler) und [`methode/M1b.R`](../methode/M1b.R) (zweiter Schritt:
  äußerer Schaden-Bootstrap mit optionaler Kalenderjahr-Kohorte (`unit = "calendar_year"`) und
  Szenario-Ensemble, Komponenten getrennt ausgewiesen); Regeln für eine kombinierte
  Unsicherheitsaussage als Entscheidungsvorlage in
  [`methode/M1_Regeln.md`](../methode/M1_Regeln.md), Messung und Einordnung in
  [`methode/README.md`](../methode/README.md). Der Owner hat E1–E3 am 2026-12-16 jeweils als
  Option (A) bestätigt; eine optionale kombinierte Ausgabe ist nicht implementiert. Offen bzw.
  zurückgestellt bleiben weitere Resampling-Einheiten und die Kalibrierung der Szenariobreiten
  auf Realbeständen ([`methode/Realdaten.md`](../methode/Realdaten.md)).
- **M2:** umgesetzt in [`methode/M2.R`](../methode/M2.R); Poolbesetzung und -zusammensetzung,
  Parameterstand und Szenario-/Tornado-Hülle mit gekoppelten Seeds, Messung in
  [`methode/README.md`](../methode/README.md).
- **Standardlauf M1 + M2 (mit optionalem M3/M5-Backtest):** umgesetzt in
  [`methode/Standard.R`](../methode/Standard.R):
  `sicr_standard_report()` führt Verteilung/Risikomaße, getrennte Unsicherheitskomponenten und
  Pool-/Parameterdiagnostik maschinenlesbar zusammen, `sicr_standard_write()` schreibt die
  Tabellen als CSV; das optionale Argument `backtest` bindet `sicr_tail_scenario_timeseries()`
  (Coverage über Bewertungsstichtage/Versionssätze mit Drift-Hinweis) und bei Dreiecken
  `ultimate_backtest()` maschinenlesbar ein, mit `backtest_note` als Abgrenzung zur
  Signifikanz; Defaults unverändert, keine Gesamtzahl; Messung in
  [`methode/README.md`](../methode/README.md).
- **End-to-End-Validierung (Punkt 2):** umgesetzt in [`methode/E2E.R`](../methode/E2E.R)
  (synthetischer Gamma-DGP mit bekannter Wahrheit und Quote-RV, kanonische Normalisierung,
  Permutationsprüfung, Failure-Injection, Kalibrierungslauf mit Bias, Intervallüberdeckung und
  SBC-Mittelrang, Skript `skripte/methode_e2e.R`); Messung, Grenzen und die zurückgestellte
  Validierung auf Realbeständen stehen in [`methode/README.md`](../methode/README.md).
- **Eingabe- und Annahme-Prüfung sowie Reconciliation (Punkt 4):** umgesetzt in
  [`methode/Validierung.R`](../methode/Validierung.R): `sicr_validate()` liefert einen
  maschinenlesbaren Bericht zu Jahreszuordnung, Exposure-Vollständigkeit, G gegen RV-Priorität,
  M/T-Konsistenz, den bestehenden `sicr`-Eingabeprüfungen und optional zur Reconciliation
  Brutto = Zediert + Netto (sowie Zediert = XL + Quote) auf Realisationen und Mittelwerten; keine
  stillen Korrekturen oder Default-Änderungen. Der Standardlauf prüft Eingaben vor der Simulation,
  bricht bei Fehlern ab und führt den Bericht als `report$validation` und CSV-Tabelle mit;
  Messung, Prüfumfang und Can-fail-Belege stehen in
  [`methode/README.md`](../methode/README.md).
- **M3:** umgesetzt in [`methode/M3.R`](../methode/M3.R): Ultimate-Kennzahl aus vorhandenen
  Dreiecken gegen Benchmark/eigene Historie, Kalibrierung der Benchmark je Bestand aus eigener
  Historie (`ultimate_history_benchmark()`) und Verteilungsabdeckung (Intervallüberdeckung,
  PIT/CRPS) aus `sicr_series()`; Messung im Vignettenbeispiel in
  [`methode/README.md`](../methode/README.md). Die Zeitreihe über Bewertungsstichtage und
  Versionssätze mit Drift-Hinweis ist mit `sicr_tail_scenario_timeseries()` in
  [`methode/M5.R`](../methode/M5.R) umgesetzt und über das optionale `backtest`-Argument Teil
  des Standardberichts (`methode_standard_backtest_*`); die Kalibrierung auf reale Bestände ist
  zurückgestellt ([`methode/Realdaten.md`](../methode/Realdaten.md)), offen bleibt die
  Festlegung von Statistik/Fenster.
- **M4 (Schritte 1–2 + adaptive Schwellen + 3.2.7-Schätzung + EB-Pooling):** umgesetzt in [`methode/M4.R`](../methode/M4.R): optionale Bündelung später
  IBNR-Abwicklungsjahre (`group_from`), dünner Pools (`min_pool_size`) mit Anfalljahrsgrenze oder
  adaptiver Schwellen aus der beobachteten Poolstreuung (`adaptive_target_rel_se`,
  `adaptive_max_pool_size`, `adaptive_pool_threshold()`),
  Bündelung dünner Pretail-Zellen entlang Abwicklungsjahren und dünner Nachlaufklassen entlang
  Reserveklassen fest oder adaptiv (`pretail_tail_pool_groups()`), dünne Hülle um
  `sicr()` (`sicr_pool_stability()`), Messung der Wirkung auf Poolgrößen, Best Estimate und
  Verteilung, M3-Validierung fester und adaptiver Varianten im Vignettenbeispiel
  (`sicr_pool_threshold_calibration()`, `distribution_coverage()`, Skript
  `skripte/methode_m4_adaptive.R`), optionales hierarchisches/empirisches-Bayes-Pooling über
  Jahre und Reserveklassen mit ausgewiesener Pooling-Unsicherheit als Prototyp
  (`eb_pool_shrinkage()`, `eb_pooling` in `sicr_pool_stability()` und in der Kalibrierung,
  Skript `skripte/methode_m4_eb.R`) sowie Schätzung des
  Jahres des Großwerdens aus den vollständigen Jahrgängen als optionale Hülle
  (`estimate_year_of_growing_large()`, `prepare_data_growing_large()`, implementiert und getestet)
  in [`methode/README.md`](../methode/README.md). Der Owner hat den Alt-Schäden-Ausschluss am
  2026-12-16 als Option (A) bestätigt ([`methode/M4_AltSchaeden.md`](../methode/M4_AltSchaeden.md),
  keine stille Änderung); die Kalibrierung/Validierung der Schwellen, des EB-Poolings und des
  Schätzers auf Realbeständen ist zurückgestellt ([`methode/Realdaten.md`](../methode/Realdaten.md)).
- **M5 (erster Schritt + Renten-Sensitivität + Diagnoseauswertung + Generationstafel +
  Kalibrierungsdiagnose mit Entscheidungsvorlage):** umgesetzt
  in [`methode/M5.R`](../methode/M5.R):
  lineare Paper-Tailform als Default plus optionale Power-/Exponential-Formen, Szenario-Hülle für
  M/T/Tail-Form und Sterblichkeitstrend (`age_shift`/`mortality`) mit gekoppelten Seeds und
  Wirkung auf Best Estimate/RV-Anteil; Verdacht zum Renten-Nachlauf im vollständigen
  Rentenbeispiel belegt, getrennte Renten-Nachlauf-Behandlung als optionale Sensitivitätsvariante
  `annuity_tail = "none"` getrennt ausgewiesen (Default `"shared"` bleibt paperkonform),
  Kalibrierungs-/Diagnoseauswertung `sicr_tail_scenario_calibration()` vergleicht die
  M5-Varianten über die M3-Verteilungsabdeckung im Vignettenbeispiel (optional über mehrere
  Ist-Horizonte) und führt das historische Ultimate-Backtesting mit,
  `sicr_tail_calibration_diagnostic()` liefert Ranking, Themenbelege, Empfehlung und
  Entscheidungsvorlage mit ausdrücklicher Datenherkunft und dokumentierten Grenzen (Skript
  `skripte/methode_m5_kalibrierung.R`, Vorlage
  [`methode/M5_Entscheidung.md`](../methode/M5_Entscheidung.md)), optionale Generationstafel
  `generation_table()` als kohortenspezifische Altersverschiebung über die vorhandene
  `age_shift`-Struktur, Messung in Zeitreihe über mehrere Bewertungsstichtage/Versionssätze mit
  Drift-Hinweis (`sicr_tail_scenario_timeseries()`), Messung in
  [`methode/README.md`](../methode/README.md). Der Owner hat am 2026-12-16 für alle drei Themen
  Option (A) bestätigt (keine Default-Änderung); die Kalibrierung auf Realbeständen ist
  zurückgestellt ([`methode/Realdaten.md`](../methode/Realdaten.md)).
- **M6 (erster Schritt + Varianten + M3-Validierung):** umgesetzt in [`methode/M6.R`](../methode/M6.R):
  Poisson-/Negativ-Binomial-Zählschicht um die additive Erwartungsmatrix mit
  Überdispersionsprüfung (Pearson-Statistik je historischer Zelle), deterministischer Fassung als
  Vergleichsfall, Seed-Kopplung und Wirkung auf Verteilung, VaR/TVaR und RV-Anteil; optional sind
  `alpha`-MLE und Zellbündelung aufeinanderfolgender positiver Anfalljahrszellen (`alpha_method`, `cell_pooling`,
  `cell_pool_width`) mit Vergleich auf Beispieldaten und Vignette; als nichtparametrische
  Alternative zieht `method = "bootstrap"` je Abwicklungsjahr historische Zellen erwartungsgewichtet
  (Gewicht = `Expected = Exposure * Factor`) mit Zurücklegen und multipliziert die Erwartung mit dem
  beobachteten Verhältnis O/E
  (mittelwertstabil, stochastisches Runden); die M3-Verteilungsabdeckung (Intervallüberdeckung,
  PIT, CRPS) der im Ist-Jahr groß werdenden IBNR-Zellen wird über
  `sicr_count_layer_calibration()` und `skripte/methode_m6_backtest.R` im Vignetten-/Beispielszenario
  verglichen (Anzahl und Bruttoschaden, keine Default-Änderung); Messung in
  [`methode/README.md`](../methode/README.md). Der Owner hat am 2026-12-16 für alle vier Themen
  Option (A) bestätigt; die Kalibrierung von Überdispersionsprüfung, Zellbündelung,
  `alpha`-Schätzer, Bootstrap und Validierung auf Realbeständen ist zurückgestellt
  ([`methode/Realdaten.md`](../methode/Realdaten.md)).
- **M7, M8:** zurückgestellt; sie hängen von Materialität (M7) bzw. Residualevidenz nach M1/M3 (M8)
  ab und sollen die Methode nur bei Bedarf erweitern. Für M8 liegt die reproduzierbare
  Evidenzprüfung auf den vorhandenen Beispiel-/synthetischen Daten vor
  ([`methode/M8_Evidenz.md`](../methode/M8_Evidenz.md), `methode/M8.R`,
  `skripte/methode_m8.R`): die M3-Zellresiduen zeigen keine belastbare gemeinsame
  Kalenderjahr-Wirkung (alle p-Werte ≥ 0,34), und die synthetische Kontrolle belegt Niveau und
  Power des Tests. Punkte 9–11 aus Issue #25 bleiben daher ohne Default-Änderung zurückgestellt.

## Übersicht (Best Value zuerst)

| Rang | Stufe | Empfehlung | Wert | Aufwand | Kernbeleg |
|---:|---|---|---|---|---|
| 1 | Sofort | **M1 Verteilung und Risikomaße ausweisen, Unsicherheitsquellen trennen** | hoch | niedrig–mittel | Paper 3.2.2, S. 55; `sicr::sicr()` |
| 2 | Sofort | **M2 Pool- und Parameterdiagnostik als Pflichtausgabe** | hoch | niedrig | Paper 3.2.3–3.2.6, S. 55–57; 2.4.2, S. 14 |
| 3 | Sofort | **M3 Backtesting auf gleicher Preisbasis, Ultimate und Verteilungsabdeckung** | hoch | niedrig–mittel | Paper 3.1, S. 22/43/49; `F-H01`, `F-F01` |
| 4 | Sofort/Kern | **M4 Poolstabilität: späte IBNR-Jahre bündeln, Mindestpoolgröße, gekürzte Historien nutzen** | hoch | niedrig–mittel | Paper 2.4.4, S. 15–16; 2.4.5, S. 16; 3.2.7, S. 57; `C-H03` |
| 5 | Kern | **M5 Nachlauf kalibrieren, Renten-Nachlauf trennen, Langlebigkeit stressen** | hoch | mittel | Paper 2.4.4, S. 14–16; 3.2.3, S. 56; 3.2.7, S. 57; `sicr::sicr()` |
| 6 | Kern | **M6 Spätgroßschadenzahlen stochastisch modellieren** | hoch für Verteilung/RV | mittel | Paper 2.4.5, S. 16; `sicr::round_expected_ibnr_numbers()` |
| 7 | Bedingt | **M7 AAD/AAL und weitere RV-Konstrukte bei Materialität** | hoch, wo relevant | mittel–hoch | Paper 2.6.3, S. 18–19; `C-H05`, `E-F07` |
| 8 | Bedingt/später | **M8 Gemeinsame Kalenderjahr-Schocks und Abhängigkeit zwischen Schäden** | mittel–hoch | mittel–hoch | Paper 3.2.5, S. 56–57; 3.2.9, S. 58; 2.4.5, S. 16 |

## Die Empfehlungen im Einzelnen

### M1 — Verteilung und Risikomaße ausweisen, Unsicherheitsquellen trennen

**Heute.** Der DAV-Bericht stellt die Simulationsverteilung als Grundlage für Konfidenzintervalle und
VaR dar (3.2.2, S. 55). `sicr()` mittelt dagegen alle Realisationen zu Erwartungswerten und gibt
in der Konsolen-Zusammenfassung nur einen Standardfehler des Mittelwerts aus; Quantile, VaR/TVaR
oder eine Verteilungsausgabe fehlen (siehe auch
[`analyse/E_ausgabe_pruefungen.md`](E_ausgabe_pruefungen.md)). Zudem ist die Monte-Carlo-Verteilung
eine **Prozess-/Sampling-Unsicherheit bei festen Pools, Parametern und Modell**. Parameterunsicherheit
(Poolzusammensetzung, G, M, T, Reserveklassen, Indexierung, Historienfenster) und Modellunsicherheit
sind darin nicht enthalten; bei dünnen Pools und im Nachlauf unterschätzt eine reine
Prozessverteilung die Reserveunsicherheit und den Risikomargenbedarf.

**Empfehlung.**
1. Die Simulation Realisation für Realisation auswerten: Summen je Realisation (brutto, netto,
   zediert und nach Schadengruppen/Anfalljahren) sowie Quantile, VaR/TVaR auf festgelegten Niveaus und
   die Wahrscheinlichkeit einer Unterdeckung ausgeben. Den Monte-Carlo-Fehler der Quantile mitberichten.
2. Parameter- und Modellunsicherheit getrennt quantifizieren: äußere Bootstrap-/Resampling-Schleife
   über historische Schäden (Pools und Anzahlen neu schätzen) sowie ein Szenario-Ensemble über G, M, T,
   Reserveklassen, Indexierung und Historienfenster. Die Komponenten getrennt ausweisen, nicht
   stillschweigend zu einer Zahl addieren.

**Erster Schritt.** Einen optionalen Rückgabeweg für die Realisationsvektoren (`gross_results`,
`reinsurance_results`, Summen je Kalenderjahr/Anfalljahr) in `sicr()` oder einer dünnen Hülle
ergänzen, daraus Quantile/VaR/TVaR berechnen und Laufzeit sowie Speicherbedarf auf den Beispieldaten
messen. Die äußere Bootstrap-Schleife folgt als zweiter Schritt, sobald die Verteilungsausgabe
(M1) und M3 stehen.

**Grenzen.** Die äußere Schleife ist teurer und braucht eine klare Resampling-Einheit (Schaden oder
Kalenderjahr); die Ergebnisse sind ohne ausreichende Simulationszahl selbst verrauscht.

**Stand.** Der erste Schritt ist in [`methode/M1.R`](../methode/M1.R) umgesetzt
(`sicr_realisations()`, `risk_measures()`, `sicr_risk_report()`). Der zweite Schritt ist in
[`methode/M1b.R`](../methode/M1b.R) umgesetzt: `bootstrap_claims()` zieht historische Schäden als
Einheiten inklusive ihrer Renten mit Zurücklegen; mit `unit = "calendar_year"` werden stattdessen
ganze Anfalljahreskohorten (`Origin_year`) gezogen und die vollständige Schadenhistorie bleibt
zusammen. `sicr_bootstrap()` schätzt je Replikation Pools und Anzahlen neu und koppelt die
Prozessseeds, `sicr_uncertainty_report()` weist Prozessverteilung, Parameter-Bootstrap und
Szenario-Ensemble über G, M, T, Reserveklassen, Indexierung und Historienfenster getrennt aus, ohne
die Komponenten zu addieren. Die Regeln für eine kombinierte Unsicherheitsaussage
(Default getrennt, keine Additions-/Mischannahmen ohne Begründung, Szenarien nur deterministisch)
und die am 2026-12-16 bestätigten Owner-Entscheidungen E1–E3 (jeweils Option A) stehen in
[`methode/M1_Regeln.md`](../methode/M1_Regeln.md); eine optionale kombinierte Ausgabe ist noch
nicht implementiert. Der gemeinsame Standardlauf mit M2 ist in
[`methode/Standard.R`](../methode/Standard.R) umgesetzt (`sicr_standard_report()`,
`sicr_standard_write()`, `skripte/methode_standard.R`). Laufzeit-, Speicher- und
Komponentenmessung in [`methode/README.md`](../methode/README.md); offen bleiben eine
optionale kombinierte Ausgabe und weitere Resampling-Einheiten.

### M2 — Pool- und Parameterdiagnostik als Pflichtausgabe

**Heute.** Der Bericht nennt die Parameterwahl besonders herausfordernd und verlangt, jeden
Parameter einer Sensitivitätsanalyse zu unterziehen (3.2.6, S. 57); die Einteilung in Reserveklassen
bezeichnet er als größte Herausforderung (2.4.2, S. 14). Außerdem empfiehlt er, die
Zusammensetzung des Bestands und die Repräsentativität der Pools zu prüfen (3.2.3, S. 55–56; 3.2.4,
S. 56). `sicr` prüft Eingaben, liefert aber keine systematische Diagnose von Poolgrößen,
leeren oder aufgefüllten Zellen, Zusammensetzung oder Parameterempfindlichkeit. Leere Pools werden mit
einer Dummy-Nullzeile gefüllt (`sicr::generate_pools()`), was eine Punktmasse bei 0 erzeugt
und in den Diagnosen sichtbar sein sollte.

**Empfehlung.** Ein standardmäßig mitlaufender, maschinenlesbarer Diagnose- und Sensitivitätsbericht:
1. Poolbesetzung je Abwicklungsjahr und Reserveklasse inklusive Nachlauf- und IBNR-Pools, mit
   Kennzeichnung dünn besetzter Zellen, Dummy-Zeilen und effektiver Stichprobengröße.
2. Zusammensetzung der Pools: Zahlungsarten, Rate neuer Renten, Alter/Geschlecht soweit vorhanden,
   Historienfenster, Ausreißergrenzen, Klassengrenzen und Indexjahr.
3. Automatisierte Tornado-/Szenarioanalyse über G, M, T, Reserveklassen, Historienfenster,
   Indexannahmen und Ausreißergrenzen bei gleichem Seed und gekoppelten Zufallszahlen.
4. Versionierte Ablage der gewählten Parameter und der Datengrundlage.

**Erster Schritt.** Die Pooltabelle aus den vorhandenen Poolobjekten und `large_claims_list` ohne
neue Simulation aufbauen, im Beispielbericht ausgeben und gegen die bestehenden Guard-/Testmuster
absichern. Die Szenario-Hülle um `sicr()` kommt danach.

**Stand.** Umgesetzt in [`methode/M2.R`](../methode/M2.R): `pool_diagnostics()` liefert
Besetzung (Pretail, Nachlauf, IBNR) mit Dummy-Zeilen, effektiver Stichprobengröße und dünnen
Zellen, `pool_composition()` die Zusammensetzung und `pool_parameters()` den Parameterstand;
`sicr_scenarios()`, `sicr_tornado()` und `sicr_scenario_grid()` bilden die Szenario-/Tornado-Hülle
um `sicr()` mit gleichen Realisationsseeds (G, M, T, Reserveklassen, Historienfenster,
Indexannahmen, Ausreißergrenzen). Für den gemeinsamen Standardlauf mit M1 stehen
`sicr_standard_report()` und `sicr_standard_write()` in
[`methode/Standard.R`](../methode/Standard.R) bereit. Beispiel, Ablage unter `ergebnisse/` und
Messung stehen in [`methode/README.md`](../methode/README.md).

**Grenzen.** Diagnosen ersetzen keine Modellentscheidung; sie machen dünne Stellen und
Parameterabhängigkeit sichtbar, beseitigen sie aber nicht.

### M3 — Backtesting auf gleicher Preisbasis, Ultimate und Verteilungsabdeckung

**Heute.** Das Cashflow-Backtesting ist vorhanden, vergleicht aber in zwei Funktionen nominale
Erwartung mit indexiertem Ist-Wert (`F-F01`, Korrektur in `verbesserungen/F-F01.R`; das ist
Voraussetzung). Das im Bericht beschriebene Ultimate-Backtesting gegen die Benchmarks 9 % bzw. 10 %
(S. 22, 43, 49; Checkliste D.10.3) fehlt im Paket (`F-H01`). Die Quantilsbänder werden in
`sicr::backtesting_1y_per_reserve_class()` und `sicr::backtesting_1y_per_origin_year()` gezeichnet,
aber nicht formal auf Abdeckung oder Kalibrierung geprüft. Der Bericht nennt
das Backtesting ausdrücklich als wesentlichen Vorteil der Einzelschadensicht (1.4, S. 9).

**Empfehlung.** Ein standardisiertes rollierendes Backtesting mit drei Teilen:
1. Ultimate-Backtesting mit \((Ultimate_t - Ultimate_{t-1})/BE_{t-1}\) gegen Benchmark und eigene
   Historie je Bestand.
2. Verteilungsabdeckung statt nur Punktfehler: empirische Überdeckung der simulierten Intervalle,
   PIT/CRPS je Reserveklasse, Anfalljahr und Abwicklungsjahr.
3. Zeitreihe der Kennzahlen über Bewertungsstichtage und Paketversionen mit Drift-Hinweis.

Alle Vergleiche auf derselben Preisbasis und getrennt für Schadenzahlungen, Renten und RV-Anteile.

**Erster Schritt.** Eine Funktion für die Ultimate-Kennzahl aus vorhandenen Dreiecken sowie eine
Abdeckungsauswertung aus `sicr_series()`-Ergebnissen ergänzen; im Vignettenbeispiel testen und die
Benchmark-Herkunft dokumentieren.

**Grenzen.** Backtesting validiert die Vergangenheit, nicht die Zukunft, und braucht ausreichende
Historie. Parameter dürfen nicht so lange an das Backtesting angepasst werden, bis es gut aussieht.

**Stand.** Der erste Schritt und die Benchmark-Kalibrierung sind in
[`methode/M3.R`](../methode/M3.R) umgesetzt:
`ultimate_backtest()` berechnet die Ultimate-Kennzahl aus vorhandenen Kalenderjahr-Dreiecken
gegen Benchmark und eigene Historie je Bestand; `ultimate_history_benchmark()` kalibriert je
Bestand eine Benchmark aus der eigenen Ultimate-Historie (Mittel oder Median der endlichen
Kennzahlen, optionales Fenster `from`..`to`, `min_years`) und dokumentiert Fenster, Statistik
und externe Herkunft; die retrospektive Kalibrierung ist von der rollierenden Bewertung ohne
Look-ahead (`own_history_mean`) getrennt. `distribution_coverage()` wertet
Intervallüberdeckung, PIT und CRPS aus `sicr_series()` je Reserveklasse, Anfalljahr und
Abwicklungsjahr aus, `actual_payments_matrix()` baut die Ist-Zahlungen auf derselben nominalen
Preisbasis. Beispiel- und Messlauf: `skripte/methode_m3.R`; Messung und Benchmark-Herkunft
(9 % KH bzw. 10 % Feuer/Sach, S. 22, 43, 49; eigene Historie je Bestand in
`ergebnisse/methode_m3_benchmark_calibration.csv`) stehen in
[`methode/README.md`](../methode/README.md).
Die Zeitreihe der Kennzahlen über Bewertungsstichtage und Versionssätze mit Drift-Hinweis
ist mit `sicr_tail_scenario_timeseries()` in [`methode/M5.R`](../methode/M5.R) umgesetzt,
in [`methode/README.md`](../methode/README.md) gemessen und über den optionalen
`backtest`-Block im Standardlauf (`sicr_standard_report()`/`skripte/methode_standard.R`)
maschinenlesbar ausgewiesen; der Drift-Hinweis ist eine Schwellenmarkierung, keine
Signifikanzaussage. Die Kalibrierung auf reale Bestände ist zurückgestellt
([`methode/Realdaten.md`](../methode/Realdaten.md)), offen bleibt die Festlegung von
Statistik/Fenster.

### M4 — Poolstabilität: späte IBNR-Jahre bündeln, Mindestpoolgröße, gekürzte Historien nutzen

**Heute.** Der Bericht erlaubt ausdrücklich, bei wenigen bekannten Spätgroßschäden spätere
Abwicklungsjahre zusammenzufassen (2.4.5, S. 16); `sicr` baut dagegen je Abwicklungsjahr einen eigenen
IBNR-Pool (`sicr::generate_ibnr_pools()`) und `C-H03` hält fest, dass die optionale Bündelung fehlt. Dünne
Pools erhöhen die Sampling-Varianz; leere Pools werden nur mit einer Nullzeile aufgefüllt
(`sicr::generate_pools()`). Der Bericht warnt vor zu kleinen Pools und zu wenig Daten im
Nachlauf (2.4.4, S. 15–16; 3.2.4, S. 56) und schlägt vor, Schadenjahre mit gekürzter Historie
einzubeziehen und das Jahr des Großwerdens aus den vollständigen Jahrgängen zu schätzen (3.2.7,
S. 57).

**Empfehlung.**
1. Späte IBNR-Abwicklungsjahre und optional dünne Pretail-/Nachlaufklassen unterhalb einer
   dokumentierten Mindestbesetzung bündeln.
2. Eine Mindestpoolgröße mit Pooling oder Shrinkage zu benachbarten Abwicklungsjahren/Klassen
   einführen, statt sich allein auf Dummy-Nullzeilen zu verlassen; die Nullmasse bei leeren Pools
   explizit ausweisen oder modellieren.
3. Schäden mit gekürzter Historie gemäß 3.2.7 einbeziehen, wenn das Jahr des Großwerdens über das
   Modell der vollständigen Jahrgänge schätzbar ist.

Die Schwellen und Bündelungen sind Parameter, die in M2 sichtbar und in M3 validiert werden.

**Erster Schritt.** Optionale Schwellen `min_pool_size`/Gruppierung später Abwicklungsjahre in der
IBNR-Poolbildung testen und die Wirkung auf Poolgrößen, Best Estimate und Verteilung im Beispiel
zeigen; danach die Historien-Erweiterung nach 3.2.7 prüfen.

**Grenzen.** Bündeln und Shrinkage verändern die Homogenität der Pools; der Gewinn muss gegen
mögliche Verzerrung durch Backtesting und Sensitivität abgewogen werden.

**Stand.** Die ersten beiden Schritte, die adaptiven Schwellen mit M3-Validierung und die
3.2.7-Schätzung des Jahres des Großwerdens sind in
[`methode/M4.R`](../methode/M4.R) umgesetzt:
`ibnr_pool_groups()` bündelt IBNR-Pools optional über `group_from` (späte Abwicklungsjahre),
`min_pool_size` (dünne Gruppen mit Nachbarn) oder die adaptive Schwelle
`adaptive_target_rel_se`/`adaptive_max_pool_size` aus `adaptive_pool_threshold()` und
berücksichtigt dabei die Anfalljahresgrenze von
`sample_ibnr()`; `pretail_tail_pool_groups()` bündelt dünne Pretail-Zellen innerhalb der
Reserveklasse entlang Abwicklungsjahren und dünne Nachlaufklassen entlang benachbarter
Reserveklassen (fest oder adaptiv), entfernt Dummy-Nullzeilen aus Gruppen mit echten Zeilen und
behält nur für ganz leere Gruppen eine Dummy-Zeile; `sicr_pool_stability()` ist die dünne Hülle
um `sicr()` (mit festen oder adaptiven IBNR-/Seitenoptionen). `sicr_pool_threshold_calibration()`
validiert feste und adaptive Varianten mit der M3-Verteilungsabdeckung (bekannte Schäden und im
Ist-Jahr groß werdende IBNR-Zellen) im Vignettenbeispiel; die gemessenen Rangfolgen sind
illustrativ und Defaults bleiben paperkonform. Die hierarchische/empirische-Bayes-Variante mit
ausgewiesener Pooling-Unsicherheit (Punkt 8) ist als optionaler Prototyp über
`eb_pool_shrinkage()` und `eb_pooling` in `sicr_pool_stability()` bzw. der Kalibrierung
umgesetzt (DerSimonian-Laird-Schrumpfung über Abwicklungsjahre/Reserveklassen, Posterior-SD/CI
getrennt und optional je Realisation in die Verteilung), in `skripte/methode_m4_eb.R` gegen die
harte Bündelung gemessen und ohne Default-Wirkung.
`estimate_year_of_growing_large()` schätzt das Jahr des Großwerdens (Default Median, alternativ
Mittel oder Modus) aus den Großschäden mit voller Historie, und `prepare_data_growing_large()` ist
die optionale Hülle um `sicr::prepare_data()`, die diese Schätzung für die gekürzte Historie
einspeist, ohne volle Jahrgänge oder `sicr` zu verändern. Beispiel- und Messläufe stehen in
[`methode/README.md`](../methode/README.md). Die Kalibrierung/Validierung der Schwellen und des
Schätzers auf Realbeständen (inklusive rechtszensierter junger Jahrgänge) ist zurückgestellt
([`methode/Realdaten.md`](../methode/Realdaten.md)); der Owner hat den Ausschluss der
Alt-Schäden aus `large_claims_list`/IBNR-Pools am 2026-12-16 als Option (A) bestätigt (keine
stille Änderung; Optionen und Messbelege in
[`methode/M4_AltSchaeden.md`](../methode/M4_AltSchaeden.md)).

### M5 — Nachlauf kalibrieren, Renten-Nachlauf trennen, Langlebigkeit stressen

**Heute.** Der Nachlauf ist im langabwickelnden Personengeschäft die größte Unbekannte (3.2.7,
S. 57). Die Methode nimmt einen linearen Abfall zum festen T für alle Schäden und Klassen an
(2.4.4, S. 14–16). Bei neuen Renten wird der gesamte 130-jährige Renten-Cashflow mit dem einen
`tail_factor` des Entstehungsjahres multipliziert (`sicr::sicr()`); die Analyse
[`A_kernsimulation.md`](A_kernsimulation.md) hält als Verdacht fest, dass länger laufende vereinbarte
Renten damit zu stark gekürzt werden, obwohl der Bericht sie länger berücksichtigen will (S. 20, 29,
37). Außerdem weist der Bericht darauf hin, dass die historisch steigende Lebenserwartung zu einer
Unterschätzung führen kann und Sensitivitäten bzw. Anpassungen von Sterbetafel/Alter nötig sein
können (3.2.3, S. 56).

**Empfehlung.**
1. M, T, Nachlaufkrümmung und Tail-Faktoren je Klasse explizit anhand von Nachlaufdiagnosen und
   externen Benchmarks kalibrieren; eine nichtlineare oder datenangepasste Nachlaufform als Option
   anbieten, aber nicht als Default ohne Validierung. Eine Standard-Tail-Sensitivität ist Pflicht.
2. Vereinbarte Renten nach Anerkennung mit ihrer eigenen Sterblichkeit und ihrem eigenen
   Auszahlungsverlauf führen, statt den gesamten Rentenstrom mit einem einzigen Tail-Faktor des
   Anerkennungsjahres zu skalieren; getrennte Tail-Behandlung für Schadenzahlungen und Renten prüfen.
3. Langlebigkeitsstress ermöglichen: Generationstafel oder Altersverschiebung/Sterbetafel-Szenario
   über die vorhandenen `mortality`-/`age_shift`-Strukturen, mit ausgewiesener Wirkung auf Best
   Estimate und RV-Anteil.

**Erster Schritt.** Den Verdacht zum Renten-Nachlauf mit einem vollständigen Rentenbeispiel in einem
Test prüfen (bisher unbelegt) und parallel eine Szenario-Hülle für M/T/Tail-Form und
Sterblichkeitstrend bauen; die Wirkung im Vignettenbeispiel berichten.

**Grenzen.** Zusätzliche Tail-Parameter erhöhen die Modellwahl; Defaults sollten paperkonform bleiben;
Abweichungen nur dokumentiert und sensitivitätsgeprüft.

**Stand.** Der erste Schritt ist in [`methode/M5.R`](../methode/M5.R) umgesetzt:
`tail_factor_form()` hält die lineare Paper-Form als Default und bietet Power-/Exponential-Formen
optional an; `stress_mortality()` erzeugt Age-Shift-/Mortalitätsszenarien;
`sicr_tail_scenario_run()`, `sicr_tail_scenarios()` und `sicr_tail_scenario_grid()` bilden die
Szenario-Hülle um `sicr()` für M/T, Tail-Form und Sterblichkeitstrend mit gekoppelten Seeds und
weisen Best Estimate, RV-Anteil und Netto aus. Der Verdacht zum Renten-Nachlauf ist in
[`tests/methode/test-M5.R`](../tests/methode/test-M5.R) mit einem vollständigen Rentenbeispiel
belegt (gesamter 130-Jahres-Cashflow einer im Nachlauf entstehenden Rente wird mit dem einen
`tail_factor` des Ziehjahres skaliert). Die getrennte Behandlung ist als optionale
Sensitivitätsvariante `annuity_tail = "none"` umgesetzt: künftige Rentenzahlungen laufen mit
ihrer eigenen Sterblichkeit und ihrem Auszahlungsverlauf, ohne mit dem Schadentail-Faktor des
Entstehungsjahres skaliert zu werden; die Renten-Komponente wird getrennt von den
Schadenzahlungen ausgewiesen und im vollständigen Rentenbeispiel gemessen. Der Default
`annuity_tail = "shared"` bleibt unverändert paperkonform.
`sicr_tail_scenario_calibration()` ergänzt die Kalibrierungs-/Diagnoseauswertung: Es kürzt die
Basiskonfiguration auf ein Bewertungsjahr, simuliert die M5-Szenarien mit gekoppelten Seeds im
Vignettenbeispiel und wertet die Intervallüberdeckung/PIT/CRPS je Sicht über einen oder mehrere
Ist-Horizonte mit `distribution_coverage()` (M3) aus; das historische Ultimate-Backtesting aus
`ultimate_backtest()` (M3) wird für die Beispiel-Dreiecke mitgeführt.
`sicr_tail_calibration_diagnostic()` baut darauf einen maschinenlesbaren
Kalibrierungs-/Diagnosebericht mit Ranking, Themenbelegen je M/T/Tail-Form, Renten-Nachlauf
und Sterblichkeit/Generationstafel, Empfehlung, Entscheidungsvorlage (Optionen A/B/C) und
Grenzen; `data_origin` (`"synthetic"`, `"example"`, `"real"`) muss ausdrücklich genannt werden,
damit Beispieldaten nicht als Realbestand gelten. Auf den Beispieldaten (Bewertung 2020, drei
Horizonte, `n = 5`/`2`) sind die Score-Unterschiede klein und verrauscht; die Messung ist als
illustrativ dokumentiert und ändert keinen Default. Der Owner hat am 2026-12-16 für alle drei
Themen Option (A) bestätigt: paperkonforme Defaults beibehalten und erst nach
Realbestand-Validierung und neuer Owner-Freigabe ändern
([`methode/M5_Entscheidung.md`](../methode/M5_Entscheidung.md)). `generation_table()` ergänzt die optionale Generationstafel als
kohortenspezifische Altersverschiebung über die vorhandene `age_shift`-Struktur (lineare Neigung
je Geburtsjahr, Default 0 = unverändert); das Szenario-Raster enthält dafür
`generation_longevity`/`generation_adverse`. Die Abweichungen gegen die paperkonforme Baseline
werden nur dokumentiert; keine Default-Änderung ohne Evidenz. Die Zeitreihe über
Bewertungsstichtage/Versionssätze mit Drift-Hinweis ist über das optionale `backtest`-Argument
auch Teil des Standardberichts (`methode/Standard.R`); Messung und offene Teile stehen in
[`methode/README.md`](../methode/README.md). Die Kalibrierung von M/T/Tail-Form, Renten-Nachlauf
und Sterblichkeitstrend auf Realbeständen (mehrere Horizonte, Nachlaufdiagnosen) ist
zurückgestellt ([`methode/Realdaten.md`](../methode/Realdaten.md)).

### M6 — Spätgroßschadenzahlen stochastisch modellieren

**Heute.** Der Bericht bezeichnet eine stochastische Erweiterung der deterministischen
Erwartungswerte für Spätgroßschäden als möglich (2.4.5, S. 16). `sicr` rundet die erwartete Anzahl
deterministisch (`sicr::round_expected_ibnr_numbers()`) und sampelt nur die Schadenhöhe; Anzahlunsicherheit, Null- oder
Mehrfachschäden je Jahr fehlen in der Verteilung. Das verengt Quantile und RV-Spitzen, besonders wenn
der IBNR-Anteil materiell oder die späten Pools klein sind.

**Empfehlung.** Eine Zählschicht um die additiven Erwartungswerte legen, zum Beispiel Poisson- oder
Negativ-Binomial-Modell mit Exposure-Offset und Abwicklungsjahreffekten oder ein nichtparametrischer
Bootstrap der additiven Faktoren/Residuen. Überdispersion prüfen; Erwartungswert und Streuung getrennt
ausweisen und die deterministische Fassung als Vergleichsfall behalten. Anschließend je Realisation
Anzahl ziehen und die Höhe wie bisher aus den IBNR-Pools sampeln.

**Erster Schritt.** Einen Prototyp um die vorhandene Erwartungsmatrix bauen, der den Mittelwert nahe
der deterministischen Anzahl hält und die Verteilung verbreitert; Wirkung auf Quantile und
RV-Anteil im Beispiel mit gesetzter Priorität (z. B. 500 Tsd.) messen.

**Grenzen.** Bei kleinen Anzahlen sind Trend- und Überdispersionsschätzung instabil; ohne
ausreichende Daten sollte die Zählschicht auf die deterministische Anzahl schrumpfen oder optional
bleiben. Der Mittelwert darf sich nicht unbemerkt verschieben.

**Stand.** Der erste Schritt und die optionalen Varianten sind in
[`methode/M6.R`](../methode/M6.R) umgesetzt: `ibnr_count_model()` legt die Zählschicht um die
unveränderte Erwartungsmatrix aus `sicr` 1.1.1 (Exposure nach Anfalljahr sortiert), prüft die
Überdispersion je historischer Zelle über die Pearson-Statistik und wählt automatisch Poisson,
NB2 (`alpha > 0`) oder bei zu wenigen Zellen die deterministische Fassung;
`round_expected_ibnr_numbers()` bleibt als Vergleichsfall erhalten. Optional lassen sich der
`alpha`-Schätzer (Momentenschätzer als Default oder Maximum-Likelihood, `alpha_method`) und die
Zellbündelung aufeinanderfolgender positiver Anfalljahrszellen je Abwicklungsjahr (`cell_pooling = "origin_cohort"`,
`cell_pool_width`) wählen. `draw_ibnr_counts()` zieht die Anzahlen reproduzierbar, und
`sicr_count_layer_run()` speist sie je Realisation in unverändertes `sicr()` ein (gekoppelte
Seeds, Höhen weiter aus den IBNR-Pools). Der nichtparametrische multiplikative O/E-Bootstrap
(`method = "bootstrap"`) bleibt eine explizite Alternative ohne Änderung der `"auto"`-Wahl. Auf
den Beispieldaten und im Vignettenbeispiel
(Reservierung 2022) ist keine signifikante Überdispersion nachweisbar (`minimal`: Dispersion
1,03, p = 0,42; `full`: 1,04, p = 0,37; `vignette`: 1,02, p = 0,42), daher wählt `"auto"` in
allen Varianten Poisson; die Verteilung verbreitert sich dennoch deutlich (Brutto-TVaR 95 % in
`minimal` +127 %, Brutto-SD in `full` +26 %), während der Mittelwert innerhalb der
Monte-Carlo-Streuung nahe bleibt. In `minimal` verliert die deterministische Rundung 3,7 der
4,7 erwarteten Schäden. Die M3-Verteilungsabdeckung (Intervallüberdeckung, PIT, CRPS) der im
Ist-Jahr groß werdenden IBNR-Zellen wird über `sicr_count_layer_calibration()` und
`skripte/methode_m6_backtest.R` im Vignetten-/Beispielszenario für Anzahl und Bruttoschaden
verglichen (keine Default-Änderung). `sicr_count_calibration_diagnostic()` in
[`methode/M6.R`](../methode/M6.R) vergleicht Varianten von Überdispersionsschwelle,
Zellbündelung, `alpha`-Schätzer und Zählmethoden (inklusive Bootstrap) mit der M3-Abdeckung,
erzeugt Ranking, Themenbelege, Empfehlung und Entscheidungsvorlage
([`methode/M6_Kalibrierung.md`](../methode/M6_Kalibrierung.md)); `sicr_m6_synthetic_calibration()`
kalibriert Größe/Power der Überdispersionsprüfung und Bias/RMSE der `alpha`-Schätzer auf
synthetischen NB2-/Poisson-Daten mit bekanntem `alpha` und validiert die prädiktive
M3-Abdeckung gegen die bekannte Wahrheit (`skripte/methode_m6_kalibrierung.R`, Messung in
[`methode/README.md`](../methode/README.md)). Auf den Beispieldaten ist keine Überdispersion
signifikant; die synthetische Kalibrierung zeigt Niveau nahe `dispersion_level`, hohe Power
und eine systematische `alpha`-Dämpfung durch Zellbündelung. Der Owner hat am 2026-12-16 für
alle vier Themen Option (A) bestätigt; Defaults bleiben unverändert, die Kalibrierung auf
Realbeständen ist zurückgestellt ([`methode/Realdaten.md`](../methode/Realdaten.md)).

### M7 — AAD/AAL und weitere RV-Konstrukte bei Materialität

**Heute.** Der Bericht hält fest, dass AAD/AAL grundsätzlich berücksichtigt werden können (2.6.3,
S. 18–19); `sicr` implementiert sie nicht (dokumentiert, `C-H05`), und die Korrektur zu `E-F07`
weist RV-Datensätze mit AAD/AAL-Spalten ausdrücklich ab. Für Bestände mit solchen Verträgen sind
Netto- und RV-Sicht systematisch falsch. Ereignis-XLs sind ebenfalls möglich und können in der
Bruttosicht zusammengefasst werden; (proportionale) fakultative Abgaben und Summenexzedenten sind
ebenfalls möglich, aber deutlich komplexer (2.6.3, S. 19).

**Empfehlung.** Zuerst den Vertragsbestand inventarisieren und die Materialität je Konstrukt
bestimmen. Nur bei Materialität implementieren: AAD/AAL und Ereignis-XL als **simulationsweite
Aggregat-Schicht** je Kalenderjahr/Vertrag über die Pfade (weil sie schadenübergreifend wirken),
während der Kern je Schaden unverändert bleibt. Fakultative Abgaben/Summenexzedenten nur mit der im
Bericht beschriebenen Vereinfachung und ausdrücklicher Anwendbarkeitsprüfung oder außerhalb des Modells
führen. Sonst die klare Abgrenzung/Fehlermeldung beibehalten.

**Erster Schritt.** Vertragsarten und Materialität erfassen, das Datenmodell für eine Aggregat-Schicht
(z. B. Kalenderjahr, Wiederauffüllungen) festlegen und einen AAD/AAL-Fall gegen eine Handrechnung
testen.

**Grenzen.** Pfadabhängige Aggregateigenschaften brechen die bisherige Unabhängigkeit je Schaden und
erhöhen die Komplexität deutlich; ohne wesentliche Verträge ist der Nutzen gering.

**Stand.** Keine Materialitäts- oder Bedarfs-Evidenz auf den vorhandenen Beispiel-/synthetischen
Daten und kein konkreter Owner-Bedarf; Punkt 10 aus Issue #25 bleibt daher zurückgestellt, ohne
Default- oder Methodenänderung.

### M8 — Gemeinsame Kalenderjahr-Schocks und Abhängigkeit zwischen Schäden

**Heute.** Das Sampling zieht jeden Schadenpfad unabhängig; innerhalb eines Schadens bleiben Zahlung,
Klassenwechsel und Rente korrekt gekoppelt (Paper 3.2.9, S. 58). Gemeinsame Schocks über Schäden
hinweg – Rechtsänderungen, Inflation, Gerichts- oder Bearbeitungstrends – sind nicht modelliert; der
Bericht nennt außerdem Restabhängigkeit zwischen Zahlungsstand und Folgejahreszahlung (3.2.5,
S. 56–57) und „events not in data“ (2.4.5, S. 16). Für aggregierte Quantile, VaR und Risikomargen
verengt Unabhängigkeit die Verteilung.

**Empfehlung.** Nach M1/M3 prüfen, ob Backtesting-Residuen gemeinsame Kalenderjahr-Effekte zeigen.
Falls ja, einen sparsamen gemeinsamen Faktor ergänzen, etwa einen Kalenderjahr-Inflations-/Trendschock
aus historischen Residuen oder einen Block-Bootstrap nach Kalender-/Anfalljahr; zusätzlich explizite
Stressszenarien/ENID-Overlay für Rechtsänderungen. Für den Zahlungsstand zuerst eine diagnostische
Prüfung machen, bevor feinere Pools gebildet werden.

**Erster Schritt.** Residualkorrelation über Schäden und Kalenderjahre auf den verfügbaren Daten
messen und einen gemeinsamen Inflations-/Trendschock prototypisch auf die Beispielpfade legen; die
Wirkung auf Quantile und RV-Spitze berichten.

**Grenzen.** Die Identifikation braucht viele Schäden und Jahre; als optionale Sensitivität führen,
nicht als Default, und nicht an einzelnen Kalenderjahren überanpassen.

**Stand (Evidenzprüfung, Punkt 9).** Die reproduzierbare Prüfung auf den vorhandenen
Beispiel-/synthetischen Daten ist in [`methode/M8_Evidenz.md`](../methode/M8_Evidenz.md)
dokumentiert (`sicr_m3_cell_residuals()`, `sicr_calendar_year_test()` in
[`methode/M8.R`](../methode/M8.R), Messlauf `skripte/methode_m8.R`, Tabellen
`ergebnisse/methode_m8_*.csv`). Im M3-Zellresidualpanel (Bewertung 2018, Ist 2019–2023, 644
Schäden × 5 Jahre, `n = 100`) findet der Permutationstest keine gemeinsame
Kalenderjahr-Wirkung (p = 0,34–0,72 je Residuum und Schadenauswahl); die synthetische
Kontrolle hält das Niveau (0,04 bei 0,05) und hat bei gemeinsamer Jahresstreuung 0,1 Power
0,83. Die Ultimate-Backtest-Sicht der Beispieldreiecke ist mit zwei Beständen und
Frühjahres-Verlauf nur deskriptiv. Ohne belastbare Evidenz bleiben Punkt 9 (M8) sowie die
Punkte 10–11 aus [Issue #25](https://github.com/56eli/aktuar2/issues/25) zurückgestellt bzw.
geschlossen; keine gemeinsamen Schocks, kein Block-Bootstrap und keine Default-Änderung. Eine
Wiederaufnahme braucht reale Mehrjahres-/Mehrstichtagsdaten
([`methode/Realdaten_Anforderung.md`](../methode/Realdaten_Anforderung.md)) oder einen
konkreten Owner-Auftrag.

## Bewusst zurückgestellt (nicht zuerst)

- **Multivariate Verteilungen statt Sampling:** Der Bericht sieht die Parametrisierung als in der
  Praxis nicht realisierbar an, weil die Abhängigkeiten zwischen Zahlung, Klassenwechsel und Rente
  sonst verloren gehen (3.2.9, S. 58). Kein Ersatz für das Sampling.
- **Volle biometrische oder Zahlungsstands-Schichtung:** Der Bericht hält beides für datenhungrig;
  feinere Pools senken die statistische Belastbarkeit (3.2.3, S. 56; 3.2.5, S. 56–57). Zuerst
  Diagnose (M2), Schichtung nur bei ausreichend großen Pools.
- **Aufteilung der Zahlung im Jahr des Großwerdens:** Der Bericht nennt die feinere Aufteilung als
  mögliche Verbesserung, hat sie aber nicht getestet und im langabwickelnden Bereich als wenig
  wirksam eingeordnet (2.2, S. 12). Nachrangig.
- **Aufwendige fakultative/Summenexzedenten-Modelle** ohne nachgewiesene Materialität (2.6.3,
  S. 19; siehe M7).
- **Neue Nachlauf-Extrapolation ohne Validierung:** erst Kalibrierung, Sensitivität und Backtesting
  (M3/M5), dann eine datenangepasste Form.
- **Getrennte Renten-Nachlauf-Behandlung als Default:** der belegte Verdacht ist als optionale
  Sensitivitätsvariante `annuity_tail = "none"` verfügbar; ohne Kalibrierung/Validierung bleibt
  der gemeinsame Tail-Faktor (`annuity_tail = "shared"`) paperkonformer Default.

## Offene methodische Fragen vor dem Ausbau

- **M5-Kalibrierung (zurückgestellt):** Das Kalibrierungs-/Diagnosewerkzeug ist umgesetzt und
  auf Beispieldaten illustrativ gemessen; reale Bestände/Dreiecke und Vorgaben für
  Statistik/Fenster fehlen. Der Owner hat am 2026-12-16 für M/T/Tail-Form, `annuity_tail` und
  Sterblichkeit/Generationstafel jeweils Option (A) bestätigt
  ([`methode/M5_Entscheidung.md`](../methode/M5_Entscheidung.md)); bis zur Validierung auf
  Realbeständen bleiben die paperkonformen Defaults unverändert. Die Realdaten-Kalibrierung
  ist zurückgestellt ([`methode/Realdaten.md`](../methode/Realdaten.md)).
- **C-H01 (Verdacht, unbelegt):** Der Cashflow der Sonderschäden wird in `compute_special_claims()`
  nicht auf die Auszahlungsjahre indexiert, obwohl 2.1 (S. 10) die Hochrechnung aller Zahlungen auf
  das Auszahlungsjahr verlangt. Vor einer methodischen Erweiterung klären, ob die Doku
  („The sum is the desired best estimate“) die Gegenlesart stützt oder ob eine Lücke besteht.
- **Nachlauf auf indexiertem vs. nominalem Niveau:** Die Analyse
  [`A_kernsimulation.md`](A_kernsimulation.md) merkt an, dass die lineare Nachlaufskalierung auf
  indexierten Beträgen erfolgt, die Paperformel aber auf Zahlungsbeträgen formuliert ist. Klären, ob
  die Abweichung bei Inflation gewollt und zu dokumentieren ist.

## Grenzen dieser Liste

Die Priorisierung ist eine qualitative Einschätzung aus Paper, Code und Prüfbericht; sie ist nicht
an einem Realbestand gemessen und ersetzt keine Machbarkeits- oder Nutzenmessung. Die Zahlen zu
Befunden und Wirkungen stehen im [`bericht/bericht.md`](../bericht/bericht.md); die Umsetzung der
vorhandenen Korrekturen in [`verbesserungen/README.md`](../verbesserungen/README.md), die bisherige
methodische Umsetzung in [`methode/README.md`](../methode/README.md).
