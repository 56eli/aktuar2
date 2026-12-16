# Evidenzprüfung M8: Gemeinsame Kalenderjahr-Effekte in M1-/M3-Residuen

Diese Notiz dokumentiert die reproduzierbare Prüfung, ob die vorhandenen
Beispiel-/synthetischen Residuen aus M1/M3 eine gemeinsame Kalenderjahr-Wirkung
über Schäden zeigen (Empfehlung M8 in
[`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md) und
Punkt 9 in [Issue #25](https://github.com/56eli/aktuar2/issues/25)). Es werden
keine gemeinsamen Schocks, Block-Bootstraps oder neuen Defaults implementiert;
die Prüfung dient ausschließlich der Evidenzabwägung.

## Frage

Zeigen die Residuen der M1-/M3-Verteilungs- und Backtesting-Auswertung je
Kalenderjahr systematische Abweichungen, die über Schäden hinweg gemeinsam
auftreten? Nur bei belastbarer Evidenz soll ein sparsamer gemeinsamer
Kalenderjahr-Faktor oder ein Block-Bootstrap nach Kalender-/Anfalljahr als
optionale Sensitivität geprüft werden; ohne Evidenz bleiben die Punkte 9–11 aus
Issue #25 zurückgestellt und alle paperkonformen Defaults unverändert.

## Methode

Umgesetzt in [`M8.R`](M8.R), Messlauf in
[`skripte/methode_m8.R`](../skripte/methode_m8.R):

1. **M3-Zellresiduen (`sicr_m3_cell_residuals()`).** Für einen
   Bewertungsstichtag `valuation_year` wird `sicr_series()` mit
   `Claim_payments` auf den bis `valuation_year` gekürzten Beispieldaten
   ausgeführt (Standard: `valuation_year = 2018`, `n = 100`,
   Seed `12345`, `index_year = 2018`, Historienfenster `2009:2018`,
   `M = 16`, `T = 50`, `threshold = 400000`, `reserve_classes` wie in M3). Die
   Ist-Matrix enthält die tatsächlichen Schadenzahlungen der Jahre
   `2019:2023` auf derselben nominalen Preisbasis. Je Schaden `i` und
   Kalenderjahr `t` wird der Mid-Rank-PIT der Ist-Zahlung innerhalb der
   `n` Simulationswerte gebildet (wie in `distribution_coverage()`); daraus
   entstehen das primäre Residuum `pit_residual = PIT - 0.5` und als
   Sensitivität der gekappte Normal-Score `normal_score = qnorm(PIT)`. Die
   Matrix ist vollständig balanciert (jeder Schaden × jedes Ist-Jahr); als
   informativ gilt eine Zelle, wenn der Ist-Wert oder mindestens eine
   Simulationszahl ungleich null ist.
2. **Permutationstest (`sicr_calendar_year_test()`).** Für ein balanciertes
   Panel `r_it` (Einheiten `i`, Kalenderjahre `t`) werden zuerst die
   Schadenmittel über die Jahre entfernt: `e_it = r_it - mean_t r_it`; die
   Kalenderjahr-Mittel `m_t = mean_i e_it` und die Prüfstatistik
   `T = n * sum_t m_t^2` gebildet. Unter der Nullhypothese „keine gemeinsame
   Kalenderjahr-Wirkung“ sind die Residuen innerhalb jedes Schadens über die
   Kalenderjahre austauschbar; die Nullverteilung von `T` entsteht durch
   `n_perm = 999` Permutationen der Kalenderjahre innerhalb jedes Schadens
   (fester Seed `12345`, Sitzungs-Zufallsseed wird wiederhergestellt),
   `p = (1 + #{T_perm >= T}) / (n_perm + 1)`. Getestet werden primär
   `pit_residual` und als Sensitivität `normal_score`, jeweils auf allen
   Schäden und auf den Schäden mit mindestens einer informativen Zelle.
3. **Deskriptive Ultimate-Backtest-Sicht (`sicr_m8_backtest_panel()`).** Aus
   `ultimate_backtest()` auf den Beispieldreiecken `all_claims_*_xmpl` und
   `all_annuities_*_xmpl` (Benchmark 10 % illustrativ) werden die Residuen
   `metric - benchmark` und `metric - own_history_mean` über die gemeinsamen
   Bewertungsjahre 1995/1996–2023 gebildet. Wegen nur zwei verbundener
   Bestände und des ausgeprägten Frühjahres-Verlaufs ist der Permutationstest
   dort **nicht** als Inferenz gültig; die Werte werden nur deskriptiv
   ausgewiesen (`permutation_valid = FALSE`, `use_as_evidence = FALSE`).
4. **Synthetische Größen-/Power-Kontrolle (`sicr_m8_synthetic_panel()`).**
   Unabhängige Panels `r_it = a_i + b_t + e_it` mit 100 Schäden, 4 Jahren,
   `claim_sd = 0.2`, `noise_sd = 0.3`, `year_sd` in `{0; 0.1; 0.2; 0.4}`
   und je 100 Wiederholungen (`n_perm = 199`) prüfen, ob der Test unter der
   Nullhypothese das Niveau hält und eine gemeinsame Kalenderjahr-Streuung
   mit vertretbarer Power erkennt. Damit ist „keine Evidenz“ nicht bloß ein
   schwach kalibrierter Test.

## Ergebnisse

Alle Tabellen stehen versioniert unter `ergebnisse/`:

- [`methode_m8_tests_full.csv`](../ergebnisse/methode_m8_tests_full.csv) und
  [`methode_m8_tests_minimal.csv`](../ergebnisse/methode_m8_tests_minimal.csv)
- [`methode_m8_year_summary_full.csv`](../ergebnisse/methode_m8_year_summary_full.csv),
  [`methode_m8_cells_full.csv`](../ergebnisse/methode_m8_cells_full.csv)
- [`methode_m8_ultimate_residuals.csv`](../ergebnisse/methode_m8_ultimate_residuals.csv),
  [`methode_m8_ultimate_summary.csv`](../ergebnisse/methode_m8_ultimate_summary.csv)
- [`methode_m8_synthetic.csv`](../ergebnisse/methode_m8_synthetic.csv)
- [`methode_m8_metadata_full.csv`](../ergebnisse/methode_m8_metadata_full.csv)

**M3-Zellresiduen (Beispielbestand, Bewertung 2018, Ist 2019–2023,
n = 100).** Der vollständige Bestand umfasst 644 Schäden × 5 Jahre (3.220
Zellen, davon 2.492 informativ, 559 Schäden mit mindestens einer informativen
Zelle); `minimal` umfasst 12 Schäden × 5 Jahre:

| Datensatz | Residuum | Schäden | T | p (999 Perm.) | 95 %-Nullquantil von T |
|---|---|---|---:|---:|---:|
| `full` | `pit_residual` alle | 644 | 0,0443 | 0,671 | 0,187 |
| `full` | `pit_residual` informativ | 559 | 0,0510 | 0,715 | 0,231 |
| `full` | `normal_score` alle | 644 | 0,8606 | 0,513 | 2,599 |
| `full` | `normal_score` informativ | 559 | 0,9915 | 0,563 | 3,222 |
| `minimal` | `pit_residual` alle | 12 | 0,1208 | 0,540 | 0,308 |
| `minimal` | `pit_residual` informativ | 9 | 0,1611 | 0,471 | 0,378 |
| `minimal` | `normal_score` alle | 12 | 3,1928 | 0,359 | 6,334 |
| `minimal` | `normal_score` informativ | 9 | 4,2571 | 0,340 | 8,080 |

Die Kalenderjahr-Mittel der `pit_residual` im `full`-Panel liegen zwischen
−0,0081 und +0,0038 (maximaler Betrag 0,0081 auf den informativen Schäden,
Jahresstreuung 0,0048); kein Test erreicht die 5-%-Schwelle, alle p-Werte
liegen bei 0,34–0,72. Auch auf dem kleinen `minimal`-Beispiel gibt es keinen
Hinweis; die Power dort ist wegen nur 12 Schäden sehr gering.

**Synthetische Kontrolle (100 Wiederholungen, 100 Schäden × 4 Jahre):**

| `year_sd` | Ablehnungsrate bei 0,05 | mittlerer p-Wert | Median p-Wert |
|---:|---:|---:|---:|
| 0 | 0,04 | 0,489 | 0,453 |
| 0,1 | 0,83 | 0,062 | 0,005 |
| 0,2 | 0,96 | 0,014 | 0,005 |
| 0,4 | 1,00 | 0,005 | 0,005 |

Der Test hält das Niveau unter der Nullhypothese nahe 0,05 und erkennt eine
gemeinsame Kalenderjahr-Streuung von 0,1 (bei Rauschen 0,3 je Zelle) mit
83 % Wahrscheinlichkeit; die im Beispielpanel beobachtete Jahresabweichung
ist deutlich kleiner.

**Deskriptive Ultimate-Backtest-Sicht (nur 2 Bestände, nicht als Evidenz):**
Die Residuen `metric - benchmark` (29 gemeinsame Jahre) und
`metric - own_history_mean` (28 Jahre) der Beispieldreiecke zeigen im selben
Permutationstest p = 0,007 bzw. 0,009; beide Reihen fallen jedoch über die
frühen Bewertungsjahre gemeinsam und monoton ab, die beiden Bestände sind
Beispielkonstruktionen desselben Bestands und die Austauschbarkeit über Jahre
ist verletzt. Die Sicht bestätigt lediglich den bekannten Frühjahres-Verlauf
der Beispieldreiecke und wird nicht als Evidenz für einen stationären
gemeinsamen Kalenderjahr-Schock gewertet.

## Grenzen

- **Keine Realbestände:** Beide Datensätze sind Beispiel-/synthetische Daten
  (`data_origin = "example"`); die Prüfung ersetzt keine Kalibrierung auf
  realen Beständen ([`Realdaten.md`](Realdaten.md),
  [`Realdaten_Anforderung.md`](Realdaten_Anforderung.md)).
- **Ein Bewertungsstichtag, fünf Ist-Jahre:** Das Panel entsteht aus einem
  einzigen Stichtag 2018 und fünf Folgejahren; neuere Stichtage (M3-Vignette
  2022) haben nur ein Ist-Folgejahr. Die Trennschärfe für kleine gemeinsame
  Effekte und für Effekte, die erst in späteren Jahren auftreten, ist begrenzt.
- **Getestete Alternative:** Der Test prüft additive gemeinsame
  Lageeffekte je Kalenderjahr (Mittelwertverschiebung) im balancierten
  Schaden-Kalenderjahr-Panel, keine allgemeine Rangkorrelation oder
  Heteroskedastizität zwischen Schäden und keine serielle Abhängigkeit. Die
  PIT-Residuen sind diskret (Ties, viele Nullzahlungen); die Normal-Score-
  Sensitivität mildert das, beseitigt es aber nicht.
- **Ultimate-Backtest:** Nur zwei Bestände, ausgeprägter Frühjahres-Verlauf;
  der Permutationstest ist dort nicht inferenzfähig und bleibt deskriptiv.
- **Keine Abwesenheitsbeweise:** Ein nicht signifikanter Test auf
  Beispiel-/synthetischen Daten zeigt nur, dass die vorhandene Evidenz für
  eine Implementierung gemeinsamer Schocks nicht ausreicht; er beweist nicht,
  dass reale Bestände keine gemeinsamen Kalenderjahr-Effekte haben.

## Schlussfolgerung zu Issue #25 Punkten 9–11

Auf den vorhandenen Beispiel-/synthetischen Daten gibt es **keine belastbare
Evidenz** für gemeinsame Kalenderjahr-Effekte in M1-/M3-Residuen. Daher
bleiben die Punkte 9–11 gemäß [`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md)
und [Issue #25](https://github.com/56eli/aktuar2/issues/25) zurückgestellt
bzw. geschlossen, und es wird **kein Default und keine Methode geändert**:

- **Punkt 9 (M8 gemeinsame Kalenderjahr-Schocks / Block-Bootstrap /
  Inflationspfad-Schock):** keine Implementierung; nur bei neuer Evidenz aus
  realen Mehrjahres-/Mehrstichtagsdaten (oder konkretem Owner-Bedarf) als
  optionale Sensitivität erneut prüfen. Die paperkonformen Defaults bleiben
  unverändert.
- **Punkt 10 (M7 AAD/AAL/Event-XL/aggregate RV):** nur bei nachgewiesener
  Materialität; die vorhandenen Beispieldaten und die Evidenzprüfung liefern
  dafür keinen Beleg und es gibt keinen neuen Owner-Bedarf. Bleibt
  zurückgestellt.
- **Punkt 11 (unterjährige Cashflow-Timing-/Diskontierungs-/Kapitalsichten):**
  nur bei konkretem Berichts-/Reportingbedarf des Owners; ein solcher liegt
  nicht vor. Bleibt zurückgestellt.

Wiederaufnahme nur mit realen Beständen gemäß
[`Realdaten_Anforderung.md`](Realdaten_Anforderung.md) oder ausdrücklichem
Owner-Auftrag; die Übersicht steht in [`README.md`](README.md).
