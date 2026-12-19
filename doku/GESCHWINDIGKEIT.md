[← README](../README.md)

# Geschwindigkeit: Verlauf der Speed-up-PRs

Übernommen aus Issue [#58](https://github.com/56eli/aktuar2/issues/58) (Text und alle 22 Kommentare, Zeiten UTC); das Issue ist damit geschlossen.

## Auftrag (Issue-Text, 2026-12-17 12:13:36 UTC)

Dieses Issue sammelt für den Methoden-Owner je Geschwindigkeits-PR eine kurze deutsche Zusammenfassung: was umgesetzt wurde, wo es wirkt, wie es sich gegenüber dem ursprünglichen PR-1-Stand verhält und ob Funktionalität erhalten bleibt. Weitere Speed-up-PRs folgen als Kommentare zu diesem Issue.

#### PR #56 — reproduzierbare Ausgangsmessung (Issue #55, Schritt 1)

Der erste Schritt war die Messgrundlage, nicht die eigentliche Laufzeitoptimierung. Auf dem ursprünglichen PR-1-Stand gab es keine reproduzierbare Aufteilung der Laufzeit in die Komponenten und keine belastbare Funktionsprofilierung; damit wäre nicht messbar gewesen, ob spätere Änderungen wirklich etwas bringen.

Mit PR #56 haben wir `skripte/methode_geschwindigkeit.R` und `methode/Geschwindigkeit.R` ergänzt. Das Skript misst den Standardlauf auf `minimal` (n=5, B=5×5, Szenarien=2) und `full` (n=2, B=3×2, Szenarien=2) mit festen Seeds (`seed = process_seed = scenario_seed = backtest_seed = 12345`), Aufwärmlauf gegen JIT-Kaltstart, Komponentenzeiten (`process`, `bootstrap`, `scenarios`, `diagnostics`, `backtest`) und ein `Rprof()`-Funktionsprofil. Die Ergebnis-CSVs `ergebnisse/methode_geschwindigkeit_{komponenten,profil}_{minimal,full}.csv` und die Vorher-Werte in `methode/README.md` sind eingecheckt.

Gemessene Ausgangswerte (R 4.6.2, `sicr` 1.1.1, 2026-12-17 UTC):

- `minimal`: 13,70 s gesamt (Prozess 0,46 / Bootstrap 1,99 / Szenarien 3,51 / Diagnose 0,47 / Backtest 7,22).
- `full`: 52,83 s gesamt (Prozess 1,23 / Bootstrap 4,08 / Szenarien 19,77 / Diagnose 0,86 / Backtest 26,70).

**Laufzeitgewinn:** PR #56 selbst ändert die Laufzeit nicht; er legt die Vergleichsbasis für die folgenden Speed-up-PRs fest.

**Funktionalität:** Keine Änderung an paperkonformen Defaults, Methodenregeln, `sicr` 1.1.1 oder den Ergebnis-CSVs des Standardlaufs. 172/172 Tests grün; Reviewer-Verdikt ready nach zwei behobenen Nits; Can-fail-Prüfung und Guards bestätigt. `Rscript skripte/render.R` war lokal nicht ausführbar, weil `knitr`/`rmarkdown` fehlten.

## Update 2026-12-17 13:17:09 UTC

#### PR #57 — Setup nur noch einmal pro Aufruf (`sicr_batch()`)

Auf dem ursprünglichen PR-1-Stand riefen die Methoden-Hüllen in M1/M2/M4-EB/M5/M6 für jede Realisation `sicr(n = 1, seed = ...)` auf. Dadurch wurden Validierung, `pools2matrix()`, `prepare_ibnr()`, Rentenzahlungs-/Sterblichkeitsmatrizen und XL-Indizes pro Realisation neu aufgebaut.

Mit PR #57 haben wir `methode/Simulation.R` mit `sicr_batch()` ergänzt: Das Setup läuft einmal pro Aufruf, vor jeder Realisation wird exakt der bisherige gekoppelte Seed (`seed - 1 + i`) gesetzt. Realisationsspezifische Pools (M4-EB) und vorbereitete IBNR-Listen (M6) werden je Realisation übergeben; M1/M2/M4-EB/M5/M6 sind umgestellt, M1b/E2E laufen über diese Hüllen mit. Das Paket `sicr` 1.1.1 bleibt unverändert.

**Messung** (Standardlauf, feste Seeds, R 4.6.2, 2026-12-17 UTC): `minimal` 13,70 s → 10,74 s (**−22 %, ca. 1,28×**); `full` 52,83 s → 49,55 s (**−6 %, ca. 1,07×**). Beim `minimal`-Lauf sanken besonders Bootstrap (1,99 → 1,28 s) und Backtest (7,22 → 5,40 s), beim `full`-Lauf die Szenarien (19,77 → 17,07 s). Der `full`-Gewinn ist kleiner, weil dort n=2 ist und wiederholter Daten-/Poolaufbau sowie die Coverage-Auswertung dominieren.

**Funktionalität:** kein Verlust. `sicr_batch()` liefert je Realisation bitgleiche Ergebnisse wie `sicr(n = 1, seed = seed_i)`, inklusive `detailed_export`, RNG-Zustand und gekoppelter Seeds über Bootstrap/Szenarien/Backtest. 175/175 Tests grün; Reviewer hat unabhängig reproduziert und per Can-fail-Mutation abgesichert. Paperkonforme Defaults, Methodenregeln und Standard-Ergebnis-CSVs bleiben unverändert. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-17 13:17:10 UTC

#### PR #59 — Case-Caching im Szenario-/Backtest-Aufbau

`prepare_data()` und `generate_pools()` sind deterministisch, wurden aber bisher für jedes Szenario und jeden Bewertungsstichtag neu gebaut. Besonders im Backtest und im Szenario-Ensemble summierte sich das zu erheblicher Laufzeit, obwohl viele Szenarien dieselben Vorbereitungs- oder Pool-Eingaben teilen.

Mit PR #59 gibt es in `M2.R`/`M5.R` einen Cache je wirksamer Eingabekonfiguration. Die Schlüssel werden aus allen wirksamen Eingaben als `serialize()`-Bytes gebildet und per `identical()` verglichen (kein Hash-Kollisionsrisiko). Vorbereitung (`indices`, `extended`, `large_claims_list`, `history`) und Pools werden zwischen Diagnose, Prozess, Szenario-Ensemble und Backtest wiederverwendet; die zusammengesetzten Wrapper legen ohne übergebenen Cache einen frischen an und reichen ihn weiter, Basis-Funktionen bauen ohne Cache frisch. Nicht wirksame Felder wie `mortality`, `age_shift`, `exposure` oder `annuity_tail` treffen den Cache.

**Messung** (R 4.6.2, 2026-12-17 UTC, direkt hintereinander auf `origin/main` `97d41b7` und dem PR-Branch, Seed 12345):

- Gesamt: `minimal` 14,66 s → 9,21 s (**−37 %**), `full` 56,99 s → 37,74 s (**−34 %**).
- Backtest allein: `minimal` 7,09 s → 3,68 s (**−48 %**), `full` 27,44 s → 18,59 s (**−32 %**).

Absolute Zeiten sind maschinen- und laufzeitabhängig.

**Funktionalität:** kein Verlust. Neue Equality-Tests prüfen gecachte gegen frisch gebaute Fälle und die Schlüsselabdeckung; der Reviewer hat unabhängig reproduziert und Can-fail-Mutationen ausgeführt (z. B. fehlendes `threshold` im Cache-Schlüssel → 16 Fehlschläge). 180/180 Tests grün, Guards und Node-Tests grün. Paperkonforme Defaults, Methodenregeln, `sicr` 1.1.1 und Standard-Ergebnis-CSVs bleiben unverändert. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-17 13:57:52 UTC

#### PR #60 — `distribution_coverage()` vektorisiert

`distribution_coverage()` in `methode/M3.R` lief bisher in einer skalaren Schleife über alle Schadens-/Jahreszellen: pro Zelle wurden die Simulationen sortiert und PIT, CRPS und Intervallabdeckung einzeln berechnet. Im Standard-Backtest war das mit 6,52 s ein wesentlicher Anteil.

Mit PR #60 werden die Zellwerte matrixweise sortiert und Quantile, inklusive Intervallgrenzen, Mid-Rank-PIT, CRPS-Gewichte sowie die Gruppenaggregation ohne Zell-/Level-Schleifen berechnet. Die bestehende Mid-Rank- und Intervall-Semantik bleibt unverändert; ein `expect_identical`-Test vergleicht die neue Fassung direkt mit der alten skalaren Referenzimplementierung.

**Messung** (R 4.6.2, 2026-12-17 UTC, Median aus drei Läufen je Datensatz auf `origin/main` `c36a290` und dem PR-Branch, Seed 12345):

- Gesamt: `minimal` 8,44 s → 7,87 s (**−7 %**), `full` 39,07 s → 32,40 s (**−17 %**).
- Backtest: `minimal` 3,64 s → 2,95 s (**−19 %**), `full` 19,61 s → 12,72 s (**−35 %**).
- Direkt je `distribution_coverage()`-Aufruf: `minimal` 26 ms → 7 ms (ca. **3,7×**), `full` 79 ms → 11 ms (ca. **7,2×**), jeweils `identical = TRUE`.

Absolute Zeiten sind maschinen- und laufzeitabhängig.

**Funktionalität:** kein Verlust. 181/181 Tests grün, Guards und Node-Tests grün; der Reviewer hat Can-fail-Mutationen ausgeführt (z. B. PIT-Formel, CRPS-Gewichte, Intervallgrenze, Sortierrichtung), die alle im neuen Gleichheitstest fehlschlagen. Paperkonforme Defaults, Methodenregeln, `sicr` 1.1.1 und Standard-Ergebnis-CSVs bleiben unverändert. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-17 15:01:28 UTC

#### PR #61 — Kernschleife in `sicr_batch()` optimiert

Nach den vorherigen Schritten lag der verbleibende Hebel in der eigentlichen Simulationsschleife. Das `Rprof()`-Profil aus Schritt 1 zeigte in `sicr(n = 20)` auf `full`: `xl_cashflow()` 36 %, `sample_next_year()` 13 %, `sample_ibnr()` 7,5 % und `get_matrix_info()` 4,2 % — zusammen über 60 % der Kernschleife.

Mit PR #61 optimieren wir die lokale `sicr()`-Kopie in `sicr_batch()` genau an diesen Stellen: `xl_cashflow()` verarbeitet nur noch Zeilen mit nichtverschwindenden Zukunftszahlungen und schneidet leere Spalten ab; `get_matrix_info()`/`sample_next_year()` nutzen einmal vorberechnete Lookup-Tabellen statt `ifelse()`-Abfragen (M5-Overrides über `tail_factor()` bleiben erhalten); `sample_ibnr()` ersetzt `Vectorize(non_vec_history)` durch direkte Matrixzuweisung und Indexzugriffe. Die Zufallsziehungen (`sample_1()`), ihre Anzahl und Reihenfolge sowie die `cumsum()`-Reihenfolge aktiver Zeilen bleiben exakt gleich. Das Paket `sicr` 1.1.1 und direkte `sicr::sicr()`-Aufrufe bleiben unangetastet.

**Messung** (R 4.6.2, 2026-12-17 UTC, maschinen-/laufzeitabhängig):

- Direkte Kernschleife `sicr_batch(full, n = 20, seeds 12345..12364)`, Median aus fünf Läufen gegen `origin/main` `d8c989a`: **4,373 s → 3,427 s (−21,6 %)**. Im Profil sank `xl_cashflow()` von 1,21 s auf 0,38 s, `sample_next_year()` inkl. `get_matrix_info()` von 0,38 s auf 0,25 s, `sample_ibnr()` von 0,23 s auf 0,20 s.
- Standardlauf `sicr_benchmark_lauf()` (Seed 12345, Median aus drei Läufen): gegenüber dem direkten Vorgängerstand `minimal` 6,52 s → 6,38 s, `full` 29,08 s → 29,33 s — hier ist der Setup-/übrige Anteil nach den Schritten 2–4 so dominant, dass der Kernschleifen-Gewinn in der Laufzeitschwankung untergeht (die Prozess-Komponente `full` sank 0,66 s → 0,57 s).
- **Gegenüber der ursprünglichen Schritt-1-Basismessung (PR-1-Stand)** liegt der Standardlauf nach den Schritten 2–5 jetzt bei `minimal` **6,38 s statt 13,70 s (−53 %)** und `full` **29,33 s statt 52,83 s (−44 %)**.

**Funktionalität:** kein Verlust. Neue `expect_identical`- und RNG-Tests prüfen `xl_cashflow()`, Lookup-Tabellen gegen `sicr:::get_matrix_info()`, `sample_next_year()` (inklusive `NA`-Slow-Pfad) und `sicr_batch()` gegen `sicr(n = 1)` auf `minimal`/`full`; 185/185 Tests grün, Guards und Node-Tests grün. Der Reviewer hat die Tests und drei Can-fail-Mutationen unabhängig reproduziert; ein Nit zum `NA`-Slow-Pfad wurde in Runde 2 behoben. Paperkonforme Defaults, Methodenregeln und Standard-Ergebnis-CSVs bleiben unverändert. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

Damit sind die Schritte 1–5 der Issue-#55-Roadmap umgesetzt; Schritt 6 (`C-V02`/`D-V01`) ist optional und wird nur noch auf Profilrelevanz geprüft.

## Update 2026-12-17 15:48:31 UTC

#### PR #62 — Abschluss der Roadmap: `C-V02`/`D-V01` (optionaler Schritt 6)

Zum Abschluss der Issue-#55-Roadmap haben wir geprüft, ob die beiden noch offenen Effizienzvorschläge aus `verbesserungen/` nach den Schritten 1–5 überhaupt noch ins Gewicht fallen. Die Profilprüfung auf `origin/main` (`022fd91`, Seed 12345) zeigte: `ibnr_transform2dataframe()` (`C-V02`) ist weiterhin relevant — `minimal` 0,70 s / 10,6 % und `full` 0,65 s / 2,3 % des Profils, 43 bzw. 39 `prepare_ibnr()`-Aufrufe je Standardlauf. `generate_annuity_payments()` (`D-V01`) ist klein (0,15 % / 0,40 %), liegt aber auf demselben Setup-Pfad und wurde deshalb mitgenommen.

Mit PR #62 gibt es in `methode/Simulation.R` lokale Methoden-Layer-Nachbauten `sicr_ibnr_transform2dataframe()`, `sicr_prepare_ibnr()` und `sicr_generate_annuity_payments()`, die von M1b/M2/M4/M6 bzw. der `sicr_batch()`-Kopie genutzt werden. Bei ungewöhnlichen/ungültigen Eingaben (fehlende Spalten, `NA`/`Inf`, negative Werte) fällt der Wrapper auf die jeweilige `sicr`-Paketfunktion zurück; Custom-Hooks wie M4-EB-Pools oder M6-`prepare_ibnr` bleiben erhalten. `sicr` 1.1.1 selbst bleibt unverändert.

**Messung** (R 4.6.2, 2026-12-17 UTC, Median aus drei Standardläufen, Seed 12345, gegen `origin/main` `022fd91`):

- Standardlauf gesamt: `minimal` 6,97 s → 6,12 s; `full` 28,12 s → 28,05 s (`full`-Differenz im Laufrauschen).
- `ibnr_transform2dataframe()` direkt: 9,83 → 0,29 ms (`minimal`) bzw. 9,59 → 0,28 ms (`full`), jeweils `identical = TRUE`; `prepare_ibnr()` 15,50 → 5,57 ms bzw. 16,63 → 6,81 ms; `generate_annuity_payments()` im `full`-Fall 2,28 → 0,80 ms (bekannte Renten) bzw. 1,74 → 1,21 ms (künftige Renten).
- **Gesamtbilanz gegenüber dem ursprünglichen Schritt-1-/PR-1-Stand:** Standardlauf `minimal` **13,70 s → 6,12 s (−55 %, ca. 2,2× schneller)**, `full` **52,83 s → 28,05 s (−47 %, ca. 1,9× schneller)**. Die Prognose im Issue lag bei ca. 35–50 %; die gemessene Einsparung liegt am oberen Rand. Einzelwerte sind maschinen- und laufzeitabhängig.

**Funktionalität:** kein Verlust. `expect_identical`-Tests gegen die Paketfunktionen auf Doku-/Randfällen und `minimal`/`full` (inkl. `NA`/`Inf`-Rückfall, indexierte/künftige Renten, `sicr_batch()`-Integration mit RNG-Zustand und Custom-Hook-Erhalt); 189/189 Tests grün, Guards und Node-Tests grün, Can-fail-Mutationen bestätigt. Ein blocking Review-Befund zum `NA`/`Inf`-Rückfall der Rentenfunktion wurde in Runde 2 behoben. Paperkonforme Defaults, Methodenregeln und Standard-Ergebnis-CSVs bleiben unverändert. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

Damit sind alle Schritte 1–6 der Issue-#55-Roadmap abgeschlossen (PRs #56, #57, #59, #60, #61, #62).

## Update 2026-12-17 17:15:11 UTC

#### PR #64 — Leichte Optimierungen (Cache-Schlüssel, Validierung, Setup-Helfer)

Issue #63, Milestone 1: die drei leichten Punkte sind gemeinsam umgesetzt, ohne `sicr` 1.1.1, paperkonforme Defaults oder Methodenregeln zu ändern.

- **Case-Cache-Schlüssel ohne gzip:** `.m2_case_key()` nutzt unkomprimierte `serialize()`-Bytes statt `memCompress(..., "gzip")`; Vergleiche bleiben exakt per `identical()`.
- **Validierung memoisiert:** wiederholte `claims_data_ok()`/`indices_ok()`/`pool_of_annuities_ok()` und die Basisvalidierung in `sicr_validate()`/der lokalen `sicr()`-Kopie werden je exakter Eingabe wiederverwendet. Warnende Ergebnisse werden nicht gespeichert, Fehler nie gecacht; ungültige Eingaben verhalten sich identisch.
- **Reine Setup-Helfer memoisiert:** `prepare_ibnr()`, `pools2matrix()` und `generate_annuity_probabilities()` werden in der lokalen `sicr_batch()`-Kopie bei unveränderten Paketfunktionen durch memoisierte Wrapper ersetzt; Custom-Hooks bleiben erhalten.

**Messung** (R 4.6.2, 2026-12-17 UTC, Median aus drei Standardläufen, Seed 12345, gegen `origin/main` `66c84d3`): Standardlauf `minimal` **5,911 s → 5,673 s (−4,0 %)**, `full` **27,957 s → 22,456 s (−19,7 %)**. Isolierte Beiträge (nicht addierbar): Case-Key `full` ca. −7,9 %, Validierungs-Memo ca. −6,0 %, Setup-Memo ca. −13,3 %; auf `minimal` liegt der Case-Key im Laufrauschen, die anderen Punkte bleiben positiv. **Gegenüber der ursprünglichen Schritt-1-Basismessung** (13,70 s / 52,83 s) liegt der Standardlauf jetzt bei **5,673 s (−59 % / ca. 2,4×)** bzw. **22,456 s (−58 % / ca. 2,4×)**.

**Funktionalität:** kein Verlust. Standardbericht und RNG-Zustand sind auf `minimal`/`full` bitgleich (`identical = TRUE`) gegen `origin/main`; 194/194 Tests, Guards und Node-Tests grün; der Reviewer hat fünf Can-fail-Mutationen unabhängig bestätigt. Ein blocking Finding gab es nicht. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-17 17:59:26 UTC

#### PR #65 — Bootstrap-Vorbereitung optimiert

Issue #63, mittlerer Punkt „Bootstrap-Vorbereitung optimieren": Im Standardlauf war der Bootstrap weiterhin ein relevanter Anteil; je Replikat wurden `prepare_data()`/Validierung und die Zerlegung der Basis erneut ausgeführt.

Mit PR #65 wird die invariante Bootstrap-Basis einmal vorbereitet (`m1b_bootstrap_plan()`), die Zerlegung je Seed getrennt von der Ziehung, und der Fast-Pfad in `.m1b_bootstrap_config()` baut jede Replikation aus den vorbereiteten Claim-Blöcken in Base R zusammen (gleiche `Claim_id`-Zuordnung und `radix`-Sortierung). Bei Warnungen, leerem `extended` oder fehlendem Basiskalenderjahr greift je Replikat der bisherige Pfad. `sicr_uncertainty_report()` reicht den bereits gebauten Basisfall durch; `sicr_bootstrap()` bleibt in Signatur/Rückgabe/RNG unverändert, `sicr` 1.1.1 bleibt unangetastet.

**Messung** (R 4.6.2, 2026-12-17 UTC, Median aus drei Standardläufen, Seed 12345, gegen `origin/main` `d1a9603`): Standardlauf `minimal` **5,519 s → 5,017 s (−9,1 %)**, `full` **23,301 s → 21,980 s (−5,7 %)**; die Bootstrap-Komponente sank um **37,6 %** (`minimal`) bzw. **31,3 %** (`full`). Gegenüber der ursprünglichen Schritt-1-Basismessung (13,70 s / 52,83 s) liegt der Standardlauf jetzt bei **5,017 s (−63 % / ca. 2,7×)** bzw. **21,980 s (−58 % / ca. 2,4×)**. Absolute Zeiten sind host- und laufzeitabhängig.

**Funktionalität:** kein Verlust. Berichte und RNG-Zustand sind auf `minimal`/`full` bitgleich gegen `origin/main`; 198/198 Tests, Guards und Node-Tests grün; der Reviewer hat sechs Can-fail-Mutationen unabhängig bestätigt. Keine blockierenden Findings. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-17 18:45:11 UTC

#### PR #66 — Gezielte `prepare_data()`/`generate_pools()`-Hotspots optimiert

Issue #63, mittlerer Punkt „Gezielte Hotspots in `prepare_data()`/`generate_pools()`": Die aktuelle Profilprüfung auf `origin/main` (`6f00737`) zeigte `generate_pools()` mit 8,3 %, `%in%`-Operationen mit 7,9 % und `add_missing_years()` mit 2,3 % der Laufzeit; `duplicated.data.frame()` lag nach den vorherigen PRs nur noch bei 0,7 % in der Abschlussvalidierung und wurde deshalb bewusst nicht angefasst.

Mit PR #66 werden `add_missing_years()` über exakte Integer-Schlüssel `(Claim_id, Origin_year, Calendar_year)` mit vektorisiertem `sequence()` und `generate_pools()` ohne wiederholte `%in%`-/Data-Frame-Masken berechnet; ungewöhnliche Eingaben/Attribute fallen auf die Paketfunktionen zurück, nichtlineare M5-Nachlaufformen bleiben unverändert auf dem Paketpfad. `sicr` 1.1.1, paperkonforme Defaults und Methodenregeln bleiben unangetastet.

**Messung** (R 4.6.2, 2026-12-17 UTC, Median aus drei Standardläufen, Seed 12345, gegen `origin/main` `6f00737`): Standardlauf `full` **21,518 s → 18,973 s (−11,8 %)**; `minimal` lag im Laufrauschen (Standardmessung 5,166 → 5,217 s; abwechselnde Paar-Messung mit je fünf Läufen 5,253 → 5,153 s, ca. −1,9 %). Mikro-Messung auf `full`: `add_missing_years()` −65 % je Aufruf, `generate_pools()` −87 % je Aufruf. **Gegenüber der ursprünglichen Schritt-1-Basismessung** (13,70 s / 52,83 s) liegt der Standardlauf jetzt bei **ca. 5,15–5,22 s (−62 % / ca. 2,7×)** bzw. **18,973 s (−64 % / ca. 2,8×)**. Absolute Zeiten sind host- und laufzeitabhängig.

**Funktionalität:** kein Verlust. Standardbericht und RNG-Zustand sind auf `minimal`/`full` bitgleich gegen `origin/main`; 201/201 Tests, Guards und Node-Tests grün; der Reviewer hat fünf Can-fail-Mutationen und 800 Zufallsfälle mit mehreren `Origin_year`-Werten unabhängig geprüft. Ein blockierendes Finding zum `Origin_year` im Join-Schlüssel von `add_missing_years()` sowie zwei Doku-/Test-Nits wurden in Runde 2 behoben. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-17 21:02:02 UTC

#### PR #67 — Kernschleife weiter geschärft (inkl. aktuar3-Audit-Ergänzungen)

Issue #63, mittlerer Punkt „Kernschleife weiter schärfen": In der lokalen `sicr_batch()`-Kopie wurden die verbleibenden Kernschleifen-Hotspots und die übertragbaren Ergänzungen aus dem aktuar3-Audit umgesetzt, ohne `sicr` 1.1.1, paperkonforme Defaults oder Methodenregeln zu ändern:

- **`xl_cashflow()`/`inc2cum()`/`cum2inc()`:** Nichtnull-Zeilen und relevante Zukunftsspalten in einem Durchgang, Kumulation ohne Kopier-Alias, XL-Zukunftswerte als Spaltendifferenz; eigene `inc2cum`/`cum2inc`-Hooks im Elternscope bleiben wirksam (Schnellpfad nur bei unveränderten Paketfunktionen), Sonderformen fallen auf `sicr::xl_cashflow()` zurück.
- **`sample_next_year()`:** schnellere Bereichsprüfungen, gecachter Standard-Tail-Faktor mit Invalidierung, dynamischer Pfad für `tail_factor`-Overrides, konservativer Slow-Pfad; `runif()`-Anzahl/-Reihenfolge unverändert.
- **`sample_ibnr()`:** gecachte Metadaten/Faktortabelle, vektorisierte Leading-Zero-Maske, Cache-Invalidierung und Paket-Fallback.
- **Audit-Ergänzungen:** Future-Renten-Scan auf `seq_len(end_of_tail)` begrenzt, tote Kopie entfernt, Index-Faktor-Ratio je Spalte vorab berechnet, Tailfaktor je Ereignis aus gecachtem Nenner; `roll_out_annuity()`-Ziehungen bleiben einzeln in exakt derselben RNG-Reihenfolge. Ausgabe allokiert nur die tatsächlich zurückgegebenen Ebenen (7 bei `detailed_export = FALSE`, 15 bei `TRUE`).

**Messung** (R 4.6.2, 2026-12-17 UTC): Direkte Kernschleife `sicr_batch(full, n = 20)` Median aus drei abwechselnden Paar-Runden **4,220 s → 3,819 s (−9,5 %)**. Isolierte Mikromessung: `xl_cashflow()` −36,0 %, `sample_next_year()` −8,9 %, `sample_ibnr()` −3,7 %. Die Wanduhrzeiten des vollen Standardlaufs streuten auf dem geteilten Host stark (Basis `full` 19,7–28,5 s, Branch 17,7–43,9 s), daher sind hier die belastbaren Kernschleifen-/Mikrowerte maßgeblich; die kumulierte Einordnung gegenüber der Schritt-1-Basismessung (13,70 s / 52,83 s) bleibt bei ca. 5,15 s `minimal` bzw. ca. 19 s `full` (rund −60 % / ca. 2,7×, hostabhängig).

**Funktionalität:** kein Verlust. `sicr_batch()` ist auf `minimal`/`full` mit mehreren Seeds, `detailed_export = TRUE/FALSE`, ohne aktive Renten, ohne Renten und ohne IBNR bit- und RNG-identisch zu `sicr::sicr(n = 1)`; Standardbericht und RNG-Zustand sind gegen `origin/main` bitgleich. 205/205 Tests, Guards und Node-Tests grün; der Reviewer hat die Can-fail-Mutationen unabhängig bestätigt. Ein blockierendes Finding zu benutzerdefinierten `inc2cum`/`cum2inc`-Hooks sowie zwei Test-/Doku-Nits wurden in Runde 2 behoben. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-17 22:01:29 UTC

#### PR #68 — Setup-Sharing über Szenario-/Backtest-Aufrufe

Issue #63, mittlerer Punkt „Vorbereiteten Simulationskontext über Szenario-/Backtest-Aufrufe teilen" samt den zugehörigen Ergänzungen aus dem aktuar3-Audit. `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln und Ergebnis-CSVs bleiben unverändert.

- **`generate_annuity_probabilities()` tiefer vektorisiert:** `f_age_shift()` per `match()` auf `(Gender, Birth_year)`, Überlebensreihen je Geschlecht/Startalter einmal aus der Mortalitätstabelle statt Filter/`cumprod()` je Annuität; Grenzwarnungen/Texte, `min_age`-Erweiterung und Rückfallfälle bleiben exakt.
- **`generate_history_per_claim()` über Integer-Codes:** lineare Indizes für `Claim_id`/`Calendar_year` und `rowsum()` statt `xtabs()`-Formelaufbau je Aufruf; `dim`/`dimnames`/Attribute und die versionsabhängige Tabellenklasse (`"table"` in R 4.4, `c("xtabs", "table")` in R 4.6) bleiben identisch, Paket-Fallback für Randfälle. Eingebunden in M1b/M2/M5.
- **Annuitäten-/XL-Setup über wirksame Felder geteilt:** Memo-Wrapper für `generate_annuity_payments()` und `generate_xl_indices_per_claim()` in der lokalen `sicr_batch()`-Kopie, Schlüssel nur aus wirksamen Argumenten (`age_shift`/`mortality` invalidieren nur die Wahrscheinlichkeiten, `exposure` nur `prepare_ibnr()`, `active_annuities`/`reinsurance` nur ihre Leser), Custom-Hooks bleiben erhalten. `prepare_ibnr()`-Innenschleifen wurden nach Profil (nur noch ~0,37 % im `full`-Lauf) bewusst nicht angefasst.
- **Standard-`sicr_batch()`-Hülle einmal gebaut und über Szenario-/Backtest-Aufrufe wiederverwendet;** eigene `sim_fun`/Hooks bauen weiterhin eine eigene Hülle.

**Messung** (R 4.6.2, 2026-12-17 UTC, Median aus drei Standardläufen, Seed 12345, gegen `origin/main` `892220d`; der geteilte Host streute stark): Standardlauf `minimal` **5,458 s → 4,956 s (−9,2 %)**, `full` **22,512 s → 16,889 s (−25,0 %)**. Belastbarere Einzelbelege: `Rprof` `full` 24,52 → 23,88 s (−2,6 %); `generate_history_per_claim()` 41,55 → 8,25 ms (−80,1 %), `generate_annuity_probabilities()` `full` 11,47 → 3,18 ms (−72,3 %) bzw. `minimal` 0,730 → 0,493 ms (−32,5 %); Szenario-Mikromessung −1,8 %. **Gegenüber der ursprünglichen Schritt-1-Basismessung** (13,70 s / 52,83 s) liegt der Standardlauf jetzt bei ca. **4,96 s (−64 % / ca. 2,8×)** bzw. ca. **17–19 s (−64 bis −68 % / ca. 2,8–3,1×)**; absolute Zeiten sind host- und laufzeitabhängig.

**Funktionalität:** kein Verlust. Standardbericht und RNG-Zustand sind auf `minimal`/`full` bitgleich gegen `origin/main`; 210/210 Tests, Guards und Node-Tests grün; der Reviewer hat sieben Can-fail-Mutationen und 550 Zufalls-/Randfälle unabhängig geprüft. Runde 1 war `ready` mit einem Doku-Nit zu Zusatzspalten (in Runde 2 behoben), Runde 2 `ready` mit 0 Findings; ein CI-Fehler durch die R-4.4.2-Klassenbehandlung von `[.table` wurde in `dedec9f` behoben und in Runde 3 mit `ready` bestätigt. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-17 23:09:06 UTC

#### PR #69 — 2D-Matrizen in der Kernschleife und `sample_ibnr()`-Scan optimiert

Issue #63, Schritt 6 (verbleibende Kernschleifen-Auditpunkte): Die lokale `sicr_batch()`-Kopie arbeitet nicht mehr mit dem 12-Ebenen-Zustandsarray `known_claims_realisation` und der 15-Ebenen-Ausgabe, sondern mit 2D-Arbeitsmatrizen für Schadenzahlungen, aktive/zukünftige Renten und Brutto. Die Bruttosumme wird direkt als lokale 2D-Matrix gebildet und für XL/IBNR/Summe/Ausgabe wiederverwendet; Metadaten-Ebenen werden nur bei `detailed_export = TRUE` mitakkumuliert, die Ausgabe allokiert weiterhin nur die tatsächlich zurückgegebenen 7 bzw. 15 Ebenen. Zusätzlich werden die Future-Renten-Indizes in 2D geblockt (gleiche lineare Scan-Reihenfolge, gleiche RNG-Ziehungen), der Transition-Faktor einmal je Seed vorbereitet und `sample_ibnr()` auf lineare Nichtnull-Indizes plus gecachte Leading-Zero-Masken umgestellt. `sicr` 1.1.1, paperkonforme Defaults und Methodenregeln bleiben unverändert.

**Messung** (R 4.6.2, 2026-12-17 UTC, gegen `origin/main` `3c71c03`; Aufwärmlauf, hostabhängig):

- Standardlauf `full`: **16,769 s → 12,661 s (−24,5 %)**; `minimal` 4,742 s → 4,881 s im Laufrauschen (Prozess/Bootstrap/Szenarien einzelne Komponenten schneller).
- Direkte Kernschleife `sicr_batch(full, n = 20)`: **3,425 s → 2,343 s (−31,6 %)**.
- `Rprof` `full`: 23,56 s → 19,52 s (−17,1 %); Future-Renten-Scan 1,86 s → 0,36 s; `sample_ibnr()` 0,67 s → 0,45 s.
- **Gegenüber der ursprünglichen Schritt-1-Basismessung** (13,70 s / 52,83 s) liegt der Standardlauf jetzt bei ca. **4,8 s (−65 % / ca. 2,8×)** bzw. **12,66 s (−76 % / ca. 4,2×)**; absolute Zeiten sind host- und laufzeitabhängig.

**Funktionalität:** kein Verlust. Golden-Tests prüfen `identical()` inklusive Dimnames/Attribute/`ibnr_list` und exaktem `.Random.seed` auf `minimal`/`full` für `detailed_export = TRUE/FALSE`, mit/ohne IBNR und mit/ohne Renten; Standardbericht und RNG-Zustand sind bitgleich. 212/212 Tests, Guards und Node-Tests grün; der Reviewer hat Can-fail-Mutationen unabhängig bestätigt. Zwei Nits (PR-Body-Wortlaut zu Arbeitsmatrizen, redundante RNG-Zeile im Test) wurden in Runde 2 behoben; Review-Verdikt `ready` mit 0 Findings. `skripte/render.R` war lokal wegen fehlendem `knitr`/`rmarkdown` nicht ausführbar; CI-Prüfungen waren grün.

## Update 2026-12-18 00:29:17 UTC

#### PR #70 — XL-Umbau mit geteiltem Zustand und Referenz-Fallback

Issue #63, Schritt 7 (größerer XL-Umbau aus aktuar3 PR #6, P1.3/P1.6) als lokale Methoden-Layer-Implementierung in `methode/Simulation.R`: `.xl_prepare_state()` bereitet konstante Historie, Indexierung, Priorität, Limit und Quote einmal je `sicr_batch()`-Aufruf vor; die Realisationen teilen diesen Zustand als `.xl_state`. `.xl_cashflow_internal()` verwendet getrennte `future`/`history`/`total`-Pfade mit Trim inaktiver Zeilen und trailing-zero-Zukunftsspalten sowie exakten Dimnames inklusive NULL-Spaltennamen-Fix und einzeiligem `cum2inc()`-Zeilennamen. `.xl_cashflow_reference()` bleibt als unveränderte Referenz-/Paket-Fallback-Logik für Randfälle und eigene `inc2cum`/`cum2inc`-Hooks erhalten; der `xl_indices_per_claim`-Cache aus Schritt 5 bleibt bestehen. `sicr` 1.1.1, Namespace, paperkonforme Defaults, Methodenregeln und versionierte Ergebnis-CSVs bleiben unverändert.

**Messung** (R 4.6.2, 2026-12-17 UTC, `origin/main` `c86f32c` gegen Branch; maschinen- und laufzeitabhängig):

- **Direkter XL-Aufruf** auf `full` (`n = 788`, `h = 35`, `f = 250`, Median über fünf alternierende Paar-Runden): `future` 15,600 ms → 15,633 ms (+0,2 %, im Rauschen; die Trim-Arbeit aus Schritt 4 wirkt hier bereits); `history` 51,800 ms → 10,800 ms (**−79,2 %**); `total` 50,733 ms → 28,200 ms (**−44,4 %**). Mit geteiltem Zustand sinkt die `future`-Rechnung von 13,700 ms auf 13,033 ms (**−4,9 %**).
- **Direkte Kernschleife** `sicr_batch()` mit festen Seeds: `full` (`n = 40`) Median 2,6125 s → 2,4815 s (**−5,0 %**); `minimal` (`n = 200`) Median 1,5340 s → 1,5095 s (−1,6 %, im Laufzeittrauschen des geteilten Hosts).

**Funktionalität:** kein Verlust. Neue fokussierte Tests `test-XL-Umbau.R` prüfen `identical()` inklusive Dimnames/Attributen für `future`/`history`/`total` auf synthetischen Randformen (NULL-Spaltennamen, Zeilen nur, `n = 1`, `h = 1`, `f = 1`, Nullzahlungen, trailing-zero-Spalten), `minimal`/`full` samt geteiltem Zustand und RNG-Zustand zu `sicr(n = 1)`, Zustandsvorbereitung/Injektion sowie Referenz-Fallbacks, Sonderwerte und eigene Hooks. Vollständige Suite 215/215, Guards und Node-Tests grün; Can-fail-Mutationen belegt. Review-Runde 1 fand einen blockierenden Randfall (`h = 1, n > 1`: `sicr::cum2inc()` auf `n x 1`-History verlor/rezylierte Zeilen); in `cba9ea2` behoben (`ncol(history) == 1L` nutzt `y_history` direkt). Review-Runde 2: `ready`, 0 Findings. CI (`tests`, `seite`) grün auf dem finalen Head.

## Update 2026-12-18 02:54:31 UTC

#### PR #71 — Base-R-Neufassung der `prepare_data()`-Schritte

Issue #63, Schritt 8: Die verbleibenden dplyr-lastigen `prepare_data()`-Schritte sind als lokale Base-R-Wrapper in `methode/Simulation.R` umgesetzt: `reduce_data()`, `add_columns()`, `add_indexed_columns()`, `filter_large_claims()`, `add_classes()` und `attach_future_annuities()` (radix-Sortierung, exakte Integer-Schlüssel, Gruppen-Cumsummen, kompakte Zeilennamen, Attributreihenfolge je tatsächlicher Paketverb-Probe, Paket-Fallback für Randfälle/fehlgeschlagene Proben). `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln und Ergebnis-CSVs bleiben unverändert.

**Messung** (2026-12-18 UTC, R 4.6.2/vctrs 0.7.3 bzw. R 4.3.3/vctrs 0.7.4, `origin/main` `0ba74e9` gegen Branch `ac2cedd`; host-/laufzeitabhängig):

- `prepare_data()` direkt: `minimal` **119,85 → 6,65 ms (−94,5 %)**, `full` **367,8 → 127,3 ms (−65,4 %)** (R 4.6.2); R 4.3.3/vctrs 0.7.4: `minimal` −93,1 %, `full` −64,3 %.
- Standardlauf `sicr_benchmark_lauf()` (drei alternierende Paar-Runden): `minimal` **4,981 → 4,075 s (−18,2 %)**, `full` **15,987 → 13,083 s (−18,2 %)**; der dritte Branch-Lauf lag im Hostrauschen.
- Neue leichte/mittlere Punkte aus der Roadmap-Ergänzung vom 2026-12-18 (aktuar3-Helfer, `sicr_batch`-Hüllen-Cache, `sicr_series`-Setup-Sharing, `sample_next_year`, Szenario-/Backtest-Kontext-Architektur) folgen als nächste PRs.

**Funktionalität:** Volle Suite 220/220, Guards und Node-Tests grün in drei vctrs-/dplyr-Umgebungen (0.7.3, 0.7.4, 0.6.5); Can-fail-Mutationen erkannt; Standardbericht, RNG-Zustand und alle Wrapper auf `minimal`/`full` bitgleich (`identical`/`serialize`) zu `origin/main` `0ba74e9`. Review-Runde 3 `ready` (0 Findings), CI grün (`50211390007`), gemergt als `0c59f28`.

## Update 2026-12-18 04:44:23 UTC

#### PR #72 — Leichte Paket-Helfer und `pools2matrix()`-Restposten

Issue #63, Schritt 9: Die aus aktuar3 übertragbaren leichten Paket-Helfer sind als lokale Base-R-Schnellpfade mit Paket-Fallback in `methode/Simulation.R` umgesetzt und eingebunden: IBNR-Helfer `get_additive_ibnr_model()`, `round_expected_ibnr_numbers()`, `generate_ibnr_pools()`, `ibnr_transform2dataframe()` (inklusive Laufzeit-Attributreihenfolge und R-4.3/4.4-sicherer Listenserialisierung), vektorisierte `generate_xl_indices_per_claim()` (exakte `%a`-Schlüssel, stabile Schlüssel-ID auch bei nicht zusammenhängenden Kombinationen) sowie `pools2matrix()` ohne `as.matrix()` je Block mit wirksamem Memo-Schlüssel über `pools[[1..3]]`. `pools2dataframe()` bleibt beim Paket, da im Standardlauf nicht aufgerufen. `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln und Ergebnis-CSVs bleiben unverändert.

**Messung** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1; host-/laufzeitabhängig):

- Isolierte Helfer (`minimal` / `full`): `get_additive_ibnr_model()` 5,07 → 1,75 ms / 9,13 → 0,59 ms; `round_expected_ibnr_numbers()` 1,28 → 0,25 / 1,88 → 0,84 ms; `generate_ibnr_pools()` 0,28 → 0,08 / 1,65 → 0,20 ms; `generate_xl_indices_per_claim()` 2,58 → 0,82 / 8,17 → 3,45 ms; `pools2matrix()` 11,23 → 2,68 / 25,26 → 7,49 ms.
- `Rprof()` 10-ms: `pools2matrix()` `minimal` 0,45 s (10,71 %) → 0,14 s (3,67 %), `full` 0,38 s (2,09 %) → 0,33 s (1,78 %).
- Standardlauf drei alternierende Paar-Runden: `minimal` 3,943 → 3,547 s (Median −10,0 %, alle Paare schneller), `full` 10,957 → 11,142 s (+1,7 %, im Hostrauschen). `pools2matrix`-Memo: `minimal` 36 Aufrufe/9 Treffer/27 Misses, `full` 34/9/25; ein unnötiger Attribut-Miss ist behoben.

**Funktionalität:** Volle Suite 226/226, Guards und Node-Tests grün (inklusive R 4.3.3/vctrs 0.7.4 und dplyr 1.1.4/vctrs 0.6.5); Can-fail-Mutationen erkannt; Standardbericht/RNG und alle Helfer bitgleich (`identical`/`serialize`) zu `origin/main` `0c59f28`. Review-Runde 2 `ready` (0 Findings), CI grün, gemergt als `e298028`.

## Update 2026-12-18 05:39:37 UTC

#### PR #73 — `sicr_batch()`-Custom-Hüllen per Body/Formals cachen

Issue #63, Schritt 10: `.sicr_batch_template()` cached die gepatchte Body-/Formals-Hülle für Custom-`sim_fun`-Varianten (z. B. aus `.m5_make_sicr()` für Szenario-/Backtest-Tail-Optionen) nach exaktem `identical()` über `body(sim_fun)` und `formals(sim_fun)`; die Umgebung bleibt bewusst außerhalb des Schlüssels, und `.sicr_batch_function()` baut je Aufruf ein frisches Funktionsobjekt mit `environment(fun) <- .sicr_kern_env(environment(sim_fun))`. Damit vermischen sich unterschiedliche Tail-/Hook-Umgebungen nicht, während die teure Body-Patch-/Deparse-Arbeit nur einmal läuft. Cache maximal 32 Einträge (älteste Verdrängung), Stats/Reset-Helfer, keine Speicherung fehlerhafter Builds. `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln, Seeds/RNG und Ergebnis-CSVs bleiben unverändert.

**Messung** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1; hostabhängig):

- `Rprof()` 10-ms: `full` `.sicr_batch_build()` **0,510 s (4,67 %) → 0 s** (0 Builds), `.sicr_batch_function()` 0,530 s → 0,010 s (0,10 %); `minimal` `.sicr_batch_build()` 0,400 s (10,90 %) → 0 s, `.sicr_batch_function()` 0,400 s → 0,020 s (0,60 %). Ursache: dieselbe gepatchte `annuity_tail = "none"`-Hülle wurde dreimal je Standardlauf neu gebaut; jetzt 6 Treffer/2 Einträge.
- Standardlauf drei alternierende Paar-Runden: `minimal` Basis-Median 3,619 s → Branch 3,441 s (Median −4,9 %, Paar-Median −10,5 %). `full` über sechs Paare 11,001 → 11,251 s (+2,3 % im starken Hostrauschen; der entfernte 0,51-s-Build-Anteil ist per Rprof/Aufrufzahlen belegt, die Gesamtzeit auf `full` dort nicht belastbar).

**Funktionalität:** Neue `tests/methode/test-Batch-Cache.R` (6 Blöcke, PASS 90) grün in R 4.6.2/vctrs 0.7.3, R 4.3.3/vctrs 0.7.4 und R 4.3.3/dplyr 1.1.4/vctrs 0.6.5; volle Suite 232/232, Guards, Node 11/11; 6 Can-fail-Mutanten erkannt; Standardbericht/Serialisierung/RNG bitgleich zu `origin/main` `e298028`. Review-Runde 1 `ready` (0 Findings), CI grün, gemergt als `41dfef1`.

## Update 2026-12-18 06:57:38 UTC

#### PR #74 — `sicr_series()`-Setup-Sharing für Skriptpfade

Issue #63, Schritt 11: Ein lokaler `sicr_series()`-Wrapper in `methode/Simulation.R` nutzt die vorhandene AST-gepatchte `sicr()`-Hülle aus `.sicr_batch_template()`/`.sicr_batch_build()`: Das Setup läuft einmal je Serienaufruf, je Realisation wird exakt `set.seed(seed - 1 + i)` gesetzt. Rückgabe, `columns`/`drop_ibnr_claims`-Reduktion, `rowSums(..., dims = 2)`, `simplify2array()`, Attribute, Dimnames, Warnungs-Replay und `conditionCall`-Parität entsprechen `sicr::sicr_series()`. `progress = TRUE`/Default und ungewöhnliche/ungültige Fälle fallen auf die Paketfunktion zurück; JIT wird nur während des Wrappers auf 0 gesetzt und per `on.exit()` wiederhergestellt (sonst einmalig ~1,5 s Byte-Kompilierung). Erreichbar über `methode/M3.R` in `skripte/methode_m3.R`, `methode_m8.R` und `methode_kalibrierung_casdatasets.R`. `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln und Ergebnis-CSVs bleiben unverändert.

**Messung** (R 4.6.2, `sicr` 1.1.1, Linux aarch64; hostabhängig):

- `skripte/methode_m3.R minimal 10` (3 Paare): Gesamtmedian **3,996 → 2,880 s (−27,9 %)**, Serienblock **1,48 → 0,44 s (−70,3 %)**; `full 2`: **5,424 → 4,314 s (−20,5 %)**, Serienblock −44,7 %.
- `skripte/methode_m8.R minimal 20`: −3,9 % gesamt, Serie −48,6 %; `full 2`: −2,4 % gesamt, Serie −19,1 %.
- Isoliert warm (`minimal` / `full`): n=2 0,089 → 0,020 s / 0,701 → 0,165 s; n=5 0,242 → 0,043 s / 1,499 → 0,495 s; n=10 0,490 → 0,085 s / 2,970 → 0,873 s. Der erste kalte `minimal`-Aufruf liegt wegen des einmaligen ~0,14-s-Template-Builds noch knapp über dem Paket; ab weiteren Aufrufen amortisiert sich das.
- Rprof frischer 3-Aufruf-Block (10 ms): `minimal` n=10 1,451 → 0,488 s; `full` n=5 5,116 → 2,623 s.

**Funktionalität:** Volle Suite **239/239**, Guards und Node 11/11 grün; 9 Can-fail-Mutanten erkannt (Setup-Sharing-Bypass, Seed-Verschiebung, Attributverlust, Warnungs-Replay, `conditionCall`, JIT, Cache-Reset, Progress-Guard, `M3.R`-Source-Guard); fokussierte Tests in drei R-/vctrs-/dplyr-Umgebungen grün; Standardbericht/RNG bitgleich zu `41dfef1`, `ergebnisse/`-Bäume bytegleich. Review-Runde 2 `ready` (0 Findings), CI grün, gemergt als `1be36a0`.

## Update 2026-12-18 08:45:31 UTC

#### PR #75 — Kernschleife `sample_next_year()`/Profilrest schärfen

Issue #63, Schritt 12: Die Kernschleife der lokalen `sicr_batch()`-Kopie in `methode/Simulation.R` wurde weiter geschärft. `.sicr_kern_sny_prepare()`/`.sicr_kern_sny_prepare_frame()` bereiten Lookup-Tabellen und die Standard-Tailfaktortabelle nur bei exakter Änderung der wirksamen Eingaben vor und lassen Randfälle (nicht-ganzzahlige/NA/Inf/außerhalb der Reserveklassen, unbrauchbare `lengths_vector`, eigene `tail_factor`-Hooks) auf dem Paketpfad. `.sicr_batch_patch_suffix()` ersetzt die `for (year in seq(end_of_tail))`-Schleife durch die inline geführte Jahresschleife `.sicr_batch_year_loop_code()`: Cache-Vorbereitung einmal je Realisation, direkte Writes in die 2D-Matrizen statt jährlicher 8-Spalten-Matrixallokation, exakt unveränderte `runif()`-Reihenfolge. `known_claims_reserve`/`known_claims_dev` werden nur bei `detailed_export = TRUE` allokiert; die XL-/IBNR-Arrays für `n = 1` direkt aus der Realisation gebunden. `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln und Ergebnis-CSVs bleiben unverändert.

**Messung** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64; host-/laufzeitabhängig; `origin/main` `1be36a0` gegen Branch):

- Standardlauf `sicr_benchmark_lauf()`: `minimal` (5 alternierende Paare) Median **3,676 → 3,187 s (−13,3 %)** (Paare −7,9/−19,9/−9,5/−1,3/−17,3 %, Paar-Median −9,5 %); `full` (3 Paare) Median **10,692 → 10,193 s (−4,7 %)** (Paare −3,3/−4,7/−4,7 %).
- Direkte Kernschleife `sicr_batch()` (Aufwärmlauf, Median aus 5 Wiederholungen, 3 Runden): `minimal` n = 200 **1,450 → 0,739 s (−49,0 %)**; `full` n = 20 **1,263 → 1,218 s (−3,6 %**; Hostrauschen beachten).
- Isolierte `sample_next_year()`-Closure: 34,2 → 36,0 µs/Aufruf (+5,3 %); kein eigenständiger Speed-up-Anspruch, die inline Jahresschleife umgeht sie.
- `Rprof()` (10-ms): `minimal` 3,694 → 3,332 s (−9,8 %), `full` 11,123 → 10,557 s (−5,1 %); `sample_next_year()` sinkt auf keine Messpunkte mehr, die Arbeit liegt in der inline erzeugten `sicr_batch()`-Hülle.

**Funktionalität:** Neue `tests/methode/test-Kernschleife-Feinschliff.R` (3 Blöcke, 41 Erwartungen im Quelltext) grün in R 4.6.2/vctrs 0.7.3, R 4.3.3/vctrs 0.7.4 und R 4.3.3/dplyr 1.1.4/vctrs 0.6.5; volle Suite **242/242**, Guards und Node 11/11 grün; 5 Can-fail-Mutanten erkannt; Standardbericht/Serialisierung/RNG bitgleich zu `origin/main` `1be36a0`; Ergebnis-CSVs unverändert, `ergebnisse/testergebnisse.csv` um 3 Zeilen ergänzt. Review-Runde 1 `ready` mit einem Nit (`methode/README.md`-Übersicht auf Schritte 1–12), in `c5e8b83` behoben; Runde 2 `ready` (0 Findings), CI grün, gemergt als `cb2c5c1` am 2026-12-18T08:43:46Z.

## Update 2026-12-18 10:17:21 UTC

#### PR #76 — Szenario-/Backtest-Kontext-Architektur

Issue #63, Schritt 13: Der erste kohärente Slice des hohen Roadmap-Punkts **Szenario-/Backtest-Kontext-Architektur** ist umgesetzt. In `methode/M5.R` akzeptiert `.m5_variant_series()` optional `years`, prüft vor der Simulation auf ganze, endliche, eindeutige Kalenderjahre (keine `NA`-/leeren Werte) und beschränkt die Kalenderjahrdimension (2. Array-Dimension) der Ansichten über `col_keep` direkt auf die Ist-Jahre; nicht enthaltene Jahre fallen auf die volle Ansicht zurück. `sicr_tail_scenario_calibration()` übergibt `backtest_years`; die Sichten lesen nur Ebenen aus 1:5, und `detailed_export = FALSE` lässt die ungenutzten Metadatenebenen 8:15 weg (7 statt 15 Ebenen). In `methode/M3.R` baut `distribution_coverage()` die Gruppenspalten als Vektoren und aggregiert die 0/1-Abdeckung je Gruppe exakt per `rowsum()` statt über einen Zell-`data.frame`; PIT/CRPS und `n_claims` behalten ihre gruppenweisen Aufrufe. In `methode/Simulation.R` prüft `sicr_generate_pools()` im Fast-Pfad zusätzlich atomare, dimlose, attributfreie Spalten (sonst Paket-Fallback), extrahiert Spalten einmal, konstruiert Zellen mit exakten Zeilennamen und teilt leere Vorlagen je Reserveklasse; `.sicr_batch_function()` erkennt Batch-Hüllenmuster per AST-Vergleich/`ast_has_name()` statt wiederholtem `deparse()`/`gsub()` (je ein `norm()`-Textvergleich bleibt für Jahresschleife und `<-`-Zuweisungsmuster). `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln, Seeds/RNG/Attribute/Dimnames und Ergebnis-CSVs bleiben unverändert.

**Messung** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64; host-/laufzeitabhängig; `origin/main` `cb2c5c1` gegen Branch; Aufwärmlauf und geleerte Memo-/Template-Caches):

- Standardlauf `sicr_benchmark_lauf()` (3 alternierende Paar-Runden): `minimal` Basis-Median 3,455 s → Branch 2,440 s (**−29,4 %**, Paar-Median −28,2 %); `full` 10,302 s → 9,294 s (**−9,8 %**, Paar-Median −9,3 %). Der Backtest-Anteil sinkt im Median `full` von 5,405 → 4,202 s (−22,3 %), `minimal` von 1,612 → 1,110 s (−31,1 %); andere Komponenten teils im Hostrauschen.
- Direkte `sicr_batch()`-Messung zu `detailed_export` (Median aus 5 Wiederholungen, Cache-Reset): Branch `full` n=2 `TRUE` 197 → `FALSE` 178 ms (−9,6 %); `minimal` n=5 61 → 59 ms (−3,3 %). Einzelmessung `sicr_generate_pools()` (`minimal`) 16 → 5 ms (−68,8 %); `distribution_coverage()` (`claims`, 2023:2024) 7 → 4 ms (−42,9 %, 1-ms-Auflösung).
- `Rprof()` (10-ms, Aufwärmlauf): gesamt `minimal` **3,814 → 2,423 s (−36,5 %)**, `full` **10,945 → 8,903 s (−18,7 %)**; `distribution_coverage()` `full` 1,03 → 0,40 s / `minimal` 0,45 → 0,30 s, `sicr_generate_pools()` 0,47 → 0,24 / 0,52 → 0,09 s, `.m5_variant_series()` 2,85 → 2,01 / 0,75 → 0,49 s, `.sicr_batch_build` 0,35 → 0,05 / 0,35 → 0,06 s.

**Funktionalität:** Neue `tests/methode/test-Kontext-Architektur.R` (4 Blöcke, 28 Erwartungen im Quelltext, 129 Laufprüfungen); volle Suite **246 Tests: 246 bestanden, 0 fehlgeschlagen, 0 Abbruch, 0 übersprungen** auf dem finalen Head, Guards und Node 11/11 grün; 8 Can-fail-Mutanten erkannt (inkl. neuer numerischer Jahresprüfung); Standardbericht (`ohne Zeiten`, `serialize(..., version = 2L)`) und `.Random.seed` bitgleich zu `cb2c5c1`; alte/neue `distribution_coverage()` für vier Ansichten und Jahre 2023/2023:2024 identisch. Review-Runde 1 `ready` mit 3 Nits (Doku-Wortlaut Ebenen/Kalenderjahr, numerische Jahresprüfung, `norm()`-Wortlaut), alle in `2d2a9e3` behoben; Runde 2 `ready` (0 Findings), CI `tests`/`seite` grün; gemergt als `a5caad3` am **2026-12-18T10:16:01Z**. `README.md` 246 Blöcke/3299 Erwartungen, `methode/README.md` Schritte 1–13 mit Schritt-13-Abschnitt, `ergebnisse/testergebnisse.csv` um 4 Zeilen ergänzt.

## Update 2026-12-18 12:06:47 UTC

#### PR #77 — Profilgetriebene Setup- und `prepare_data()`-Restpfade

Issue #63, Schritt 14: Die verbleibenden Setup- und `prepare_data()`-Restpfade aus der Roadmap-Ergänzung vom 2026-12-18 sind umgesetzt. In `methode/M2.R` hält `.m2_case_key()` die unkomprimierten `serialize(..., version = 2L)`-Bytes für bis zu acht exakt per `identical()` verglichene Eingaben und liefert bei Treffer dieselben Bytes ohne erneute Serialisierung des großen `claims_data`-Blocks (`.m2_case_key_reset()` leert den Cache). In `methode/Simulation.R` beschleunigt `.sicr_claims_data_ok_fast()` den `claims_data_ok()`-Pfad exakt (Struktur, Typen, Jahresbedingungen, Dubletten über präzisen Double-Schlüssel bis 2^52; jede Abweichung und jeder Sonderfall läuft durch `sicr::claims_data_ok()`, Rückgaben/Konsolenmeldungen bitgleich) und ist in `sicr_memo_claims_data_ok()` eingebunden. Die `prepare_data()`-Schnellpfade nutzen `match(x, x)` in `add_missing_years()`, `.sicr_grouped_cumsum2()`, vektorisierte Null-/`Entry_*`-Masken mit erhaltenem `ifelse()`-Zweig für nicht endliche Werte/Null-Faktoren, quelltyperhaltende Entry-Lags, übersprungene Identitäts-Sortierungen und `anyDuplicated(ids[starts])` in `reduce_data()`. Ein `pools2matrix()`-Allokationsversuch wurde mangels Gewinn zurückgenommen. `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln, Seeds/RNG/Attribute/Dimnames und Ergebnis-CSVs bleiben unverändert.

**Messung** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64; host-/laufzeitabhängig; `origin/main` `a5caad3` gegen Branch; Aufwärmlauf und geleerte Memo-/Template-/Case-Key-Caches; paralleler `cl1`-Legacy-Lauf, Hostlast ca. 2,1–3,5):

- Standardlauf `sicr_benchmark_lauf()` (3 ABBA-Paar-Runden): `full` Basis-Median 9,126 s → Branch 8,622 s (**−5,5 %**; Paare −7,4/−5,5/−9,4 %), Benutzer-CPU-Zeit 8,657 → 8,102 s (−6,4 %). Erste 3-Paar-Runde (Basis zuerst): 11,074 → 9,238 s (−8,6 %). `minimal` (5 ABBA-Paar-Runden): Benutzer-CPU-Zeit 2,371 → 2,325 s (−1,9 %); Wanduhr unter Hostlast stark schwankend (2,623 → 2,695 s Median).
- Direkte Mikromessungen (`full`): `sicr_prepare_data()` 129,8 → 100,8 ms/Aufruf (−22,3 %), `.m2_case_key()` 8,2 → unter 0,1 ms (Cache-Treffer), `claims_data_ok()` 71,6 → 6,85 ms (−90,4 %); `minimal`: `prepare_data()` 7,1 → 7,1 ms, Case-Key 0,14 → unter 0,1 ms, `claims_data_ok()` 1,55 → 0,20 ms.
- `Rprof()` (10-ms, `full` ca. 9,3 s): `sicr_prepare_data()` 1,03 s (10 Aufrufe), `.m2_case_key`/Serialisierung ca. 0,25–0,28 s (70 Aufrufe), Memo-Top-Ebene 0,65 s inkl. `claims_data_ok()` ca. 0,15 s.

**Funktionalität:** Neue `tests/methode/test-M14-Restpfade.R` (3 Blöcke, 30 Erwartungen im Quelltext, 64 Laufprüfungen); volle Suite **249 Tests: 249 bestanden, 0 fehlgeschlagen, 0 Abbruch, 0 übersprungen** auf dem finalen Head, Guards und Node 11/11 grün; **7/7 Can-fail-Mutanten** erkannt (u. a. Dublettenprüfung, Nichtzusammenhang-Erkennung, `-0`-Reset, Cumsumme, Case-Key-Cache, Entry-Lag-Typ). Standardbericht (`ohne Zeiten`, `serialize(..., version = 2L)`) und `.Random.seed` bitgleich zu `a5caad3`; Ergebnis-CSVs unverändert. Review-Runde 1 `changes_needed` mit 1 blockierenden Paritäts-Findung (logisches `NA` in `Ind_entry_*_reserve` bei ausschließlich `NA`-Reserven wurde zu numerischem `NA_real_`), behoben in `0d4e002`; Runde 2 `ready` (0 Findings), CI grün; gemergt als `1279bfa` am **2026-12-18T12:04:59Z**. `README.md` 249 Blöcke/3329 Erwartungen, `methode/README.md` Schritte 1–14 mit Schritt-14-Abschnitt, `ergebnisse/testergebnisse.csv` um 3 Zeilen ergänzt.

## Update 2026-12-18 14:36:57 UTC

#### Issue #63, Schritt 15 — Gemeinsamer `sicr()`-Setup-Kontext (PR #78)

- **Umgesetzt:** gemeinsamer Setup-Kontext für Szenario-/Stichtags-/Backtest-Schleifen (`validation`, `pools_info`, `history_matrix`, `prepare_ibnr`, `annuities`, `xl` je exaktem wirksamem Feld-Schlüssel; nur geänderte Bausteine werden neu gebaut; Warnungen/Fehler laufen unverändert über den Paketpfad, `conditionCall`/RNG/Attribute/Dimnames bitgleich; Paket-Namespace von `sicr` 1.1.1 unverändert). Dazu strikte effektive Case-Cache-Schlüssel ohne erneute Serialisierung und der lokale `sicr_generate_pools()`-Fast-Path für nichtlineare Tail-Formen per `tail_factor`.
- **Tests/Belege:** neue `tests/methode/test-Setup-Kontext.R` (6 Blöcke, 86 Erwartungen im Quelltext, 166 Laufprüfungen); fokussierte Tests grün; volle Suite 255/255 Tests bestanden (0 fehlgeschlagen, 0 Abbruch, 0 übersprungen); Guards „Wächterprüfungen ok“ (Exit 0); Node-Test 11/11 Tests bestanden (Exit 0); Can-fail 9/9 Mutanten in Scratch-Kopien erkannt; Standardlauf (`sicr_benchmark_lauf()` `minimal`/`full`) und `.Random.seed` bitgleich (`identical`/`serialize`) zu `1279bfa`.
- **Messung vorher/nachher:** `full` Benutzer-CPU-Median 7,941 → 7,572 s (−4,6 %, Paar-Median −4,3 %), Wanduhr-Paar-Median −5,9 % unter Hostlast; `minimal` Benutzer-CPU 2,400 → 2,334 s (−2,7 %), Wanduhr-Paar-Median −5,7 %; nichtlineare Pool-Tails per `tail_factor` 18,1× (power 2, `full`) bzw. 24,4× (exponential 0,1, `full`) schneller (`minimal` 4,8×/3,4×), jeweils bitgleich. (Rohwerte/Details im PR #78 und Run-Verzeichnis).
- **Offen:** Abschluss-Simulationen inklusive Legacy-`sicr`-1.1.1-Vergleich, deutsche Gesamtzusammenfassung aller PRs und `README.md`-Gesamtbilanz stehen noch aus; Issue #63 bleibt offen.

## Update 2026-12-18 15:11:30 UTC

#### PR #78 — Vollständiger gemeinsamer `sicr()`-Setup-Kontext und schnelle nichtlineare Pool-Tails

Issue #63, Schritt 15: Der verbleibende hohe Roadmap-Punkt **gemeinsamer `sicr()`-Setup-Kontext** für Szenario-, Stichtags- und Backtest-Schleifen ist umgesetzt. `.sicr_setup_context_new()` hält sechs deterministische Setup-Bausteine des `sicr()`-Prefix (`validation`, `pools_info`, `history_matrix`, `prepare_ibnr`, `annuities`, `xl`) in einem begrenzten Kontextobjekt (je Baustein höchstens 8 Einträge, `pools_info` einen) und schlüsselt jeden Baustein über seine wirksamen Felder mit striktem `identical(..., num.eq = FALSE, single.NA = FALSE, attrib.as.set = FALSE)`. Treffer liefern die gespeicherten Bindings ohne erneute Validierungs-/Memo-Aufrufe; geänderte Felder bauen nur die betroffenen Bausteine neu. `sicr_batch()` und die M2-/M5-Hüllen reichen den optionalen Kontext durch; Warnungen/Fehler, `pools_list`/`ibnr_prepared_list`, nicht explizites `summary`/`progress = FALSE` und eigene Hooks mit abweichendem Prefix fallen unverändert auf den bisherigen `sicr_batch()`-Pfad zurück (Warnungs-/Fehler-`conditionCall`, RNG, Attribute, Dimnames bitgleich). Review-Runde 1 fand einen blockierenden Prefix-Fall bei eigenen `sim_fun`-Hooks mit leerer Umgebung; `.sicr_context_supported_sim()` prüft seit dem Fix `.sicr_context_sim_prefix()` exakt gegen den `sicr::sicr`-Prefix, Regressionstest und Can-fail-Mutation `prefix_hook_context` ergänzt. Zusätzlich: strikte effektive Case-Cache-Schlüssel ohne erneute Serialisierung des großen `claims_data`-Blocks sowie `sicr_generate_pools(..., tail_factor = NULL)` als lokaler Fast-Path für nichtlineare Tails (16/16 Fälle `identical` + `serialize` TRUE). `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln und versionierte Ergebnis-CSVs bleiben unverändert.

**Tests/Belege auf dem finalen Head `1371fc7`:** Neue `tests/methode/test-Setup-Kontext.R` (6 Blöcke, 91 Erwartungen im Quelltext, 171 Laufprüfungen); gezielte 11 Testdateien grün; volle Suite **255/255 bestanden** (0 fehlgeschlagen/Abbruch/übersprungen), Guards „Wächterprüfungen ok“, Node 11/11, **Can-fail 10/10** Mutanten erkannt. Standardbericht (`minimal`/`full`, ohne Zeiten) und `.Random.seed` `identical`/`serialize(..., version = 2L)`-bitgleich zu `1279bfa`. Review-Runde 1 `changes_needed` (1 blockierender Prefix-Befund), behoben in `1371fc7`; Runde 2 `ready` (0 Findings), CI grün. `README.md` 255 Blöcke/3420 Erwartungen, `methode/README.md` Schritte 1–15, `ergebnisse/testergebnisse.csv` aktualisiert.

**Messung** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64; host-/laufzeitabhängig; `1279bfa` gegen Branch; getrennte R-Prozesse, Aufwärmlauf, geleerte Memo-/Template-/Case-Key-Caches; Hostlast ca. 2,4–3,6):

- Standardlauf `sicr_benchmark_lauf()`: `full` Benutzer-CPU-Median **7,941 → 7,572 s (−4,6 %**; Paare −2,8/−4,9/−4,4/−4,2/−3,8/−8,9 %, Paar-Median −4,3 %), Wanduhr-Paar-Median −5,9 % bei starkem Rauschen (Rohmedian 8,407 → 8,218 s, −2,2 %). `minimal` (3 Paare): Benutzer-CPU 2,400 → 2,334 s (−2,7 %), Wanduhr-Paar-Median −5,7 % (Rohmedian 2,619 → 2,421 s, −7,6 %).
- Mikromessung nichtlineare Pool-Tails (Median/Aufruf, 5 Wiederholungen): `full` `power 2` 0,4340 → 0,0240 s (**18,1×**), `exponential 0,1` 0,3900 → 0,0160 s (**24,4×**); `minimal` 4,8×/3,4×, jeweils bitgleich. **Einordnung:** Der `full`-Benutzer-CPU-Gewinn liegt mit −4,6 % knapp unter dem 5-%-Ziel; Rohbenchmark-Artefakte liegen außerhalb des Repos im Run-Verzeichnis.

Gemergt als `8e503929aa190243eab19bd0db8229d81ec2b643` am **2026-12-18T15:08:33Z**; alle Implementierungs-Slices sind damit gemergt. Offen bleibt das Abschluss-Deliverable (Endsimulation, Legacy-`sicr`-1.1.1-Vergleich, deutsche Gesamtbilanz, `README.md`-Update).

## Update 2026-12-18 16:01:36 UTC

#### Abschlusszusammenfassung Issue #55/#63 — Geschwindigkeits-PRs #56–#78

Diese Zusammenfassung dokumentiert den gesamten Lauf der Geschwindigkeits-PRs (#56, #57, #59–#62, #64–#78) auf dem Endstand `8e50392` (nach PR #78) für `minimal` und `full`. Alle Änderungen sind regressionslos: Berichte, Attribute/Dimnames, RNG-Zustand und versionierte Ergebnis-CSVs bleiben bitgleich, ebenso `sicr` 1.1.1, der Paket-Namespace und die paperkonformen Defaults/Methodenregeln.

##### Messaufbau und Vergleichsbasen

- R 4.6.2, `sicr` 1.1.1, Linux aarch64, Seed 12345, Standardbericht `sicr_benchmark_lauf()` für `minimal` (n = 5, B = 5×5, Szenarien = 2, Backtest = TRUE) und `full` (n = 2, B = 3×2, Szenarien = 2).
- Getrennte R-Prozesse je Messung, Aufwärmlauf, vor jedem gemessenen Lauf geleerte Memo-, Template- und Case-Key-Caches; alternierende Paar-Runden (ABBA).
- Basen: `a6908f6` (Merge PR #56, Ausgangsbasis vor den Speed-up-PRs; 3 Paare à 1 Messlauf je Seite) und `66c84d3` (Merge PR #62, Ausgangspunkt Issue #63; 5 Paare à 2 Messläufe je Seite).
- Absolute Zeiten sind host- und laufzeitabhängig; maßgeblich sind die paarweisen Prozente innerhalb derselben Messreihe. Die ursprüngliche PR-#56-Messung nannte `minimal` 13,70 s / `full` 52,83 s; die tagesaktuelle Neumessung derselben Basis auf diesem Host ergab 15,76 s / 58,20 s.

##### Gesamtgewinn (gepaarte Standardläufe)

| Vergleich | Datensatz | Basis-Median | Endstand-Median | Änderung Median | Paar-Median | Faktor | Paare |
|---|---|---:|---:|---:|---:|---:|---|
| gegen PR #56 (`a6908f6`) | `minimal` | 15,7597 s | 2,2296 s | **−85,9 %** | −85,9 % | **7,1×** | −85,4 / −86,5 / −85,9 % |
| gegen PR #56 (`a6908f6`) | `full` | 58,2039 s | 8,5252 s | **−85,4 %** | −85,4 % | **6,8×** | −85,7 / −85,0 / −85,4 % |
| gegen Issue #63 (`66c84d3`) | `minimal` | 6,4371 s | 2,0527 s | **−68,1 %** | −68,3 % | **3,1×** | −68,3 / −66,5 / −72,6 / −71,1 / −65,6 % |
| gegen Issue #63 (`66c84d3`) | `full` | 30,8902 s | 7,9424 s | **−74,3 %** | −73,7 % | **3,9×** | −74,7 / −73,8 / −73,7 / −72,9 / −74,2 % |

##### Komponenten-Median (Sekunden)

| Komponente | `minimal` PR #56 → Endstand | Δ | `full` PR #56 → Endstand | Δ |
|---|---:|---:|---:|---:|
| Prozess | 0,4894 → 0,1323 s | −73,0 % | 1,1665 → 0,2339 s | −80,0 % |
| Bootstrap | 2,1895 → 0,2708 s | −87,6 % | 4,9847 → 0,9038 s | −81,9 % |
| Szenarien | 4,2500 → 0,4515 s | −89,4 % | 23,6282 → 3,2103 s | −86,4 % |
| Diagnose | 0,5139 → 0,3855 s | −25,0 % | 1,0250 → 0,4133 s | −59,7 % |
| Backtest | 8,0688 → 0,9360 s | −88,4 % | 28,4603 → 3,7463 s | −86,8 % |

Gegen `66c84d3`: Prozess −33,3 % (`minimal`) / −55,1 % (`full`), Bootstrap −78,2 % / −78,3 %, Szenarien −80,4 % / −76,3 %, Diagnose −26,2 % / −64,9 %, Backtest −62,6 % / −71,5 %.

##### Vergleich mit Legacy-`sicr` 1.1.1

Direkte Gegenüberstellung der unveränderten Paketfunktionen (`sicr::…`) mit den lokalen Endstand-Funktionen bei gleichen Eingaben und Seeds; alle Vergleiche `identical = TRUE` und `serialize(..., version = 2L)` TRUE:

| Funktion | `minimal` Legacy → Endstand | Δ | `full` Legacy → Endstand | Δ |
|---|---:|---:|---:|---:|
| `prepare_data()` | 0,1312 → 0,0060 s | −95,4 % | 0,4248 → 0,0888 s | −79,1 % |
| `generate_pools()` | 0,0243 → 0,0053 s | −78,2 % | 0,1434 → 0,0110 s | −92,3 % |
| `sicr()` n = 5/2 | 0,1530 → 0,0400 s | −73,9 % | 0,4610 → 0,1190 s | −74,2 % |
| `sicr_series()` n = 5/2 | 0,2500 → 0,0320 s | −87,2 % | 0,6580 → 0,3500 s | −46,8 % |

##### Regressionsfreiheit und Tests

- Standardbericht `minimal`/`full` ohne Zeiten: `identical()` TRUE, `serialize(..., version = 2L)` TRUE und `.Random.seed` identisch gegen beide Basen (`66c84d3`, `a6908f6`).
- Zusätzliche Mehrseed-Prüfung: 24/24 Fälle (`minimal`/`full` × Seeds 12345, 5151, 20261223 × voll / `detailed_export = FALSE` / ohne Renten / ohne IBNR) `identical=TRUE`, `serialize=TRUE`, RNG `TRUE` gegen `sicr::sicr(n = 1)`.
- Volle Suite `skripte/tests_ausfuehren.R`: **255/255 Tests bestanden** (0 fehlgeschlagen, 0 Abbruch, 0 übersprungen); `skripte/pruefe_guards.R`: „Wächterprüfungen ok“; `node --test tests/site/methode.test.cjs`: **11/11** bestanden.
- `Rprof()` (10 ms, Aufwärmlauf, geleerte Caches) gegenüber `66c84d3`: `full` 33,00 → 8,38 s (−74,6 %), `minimal` 7,29 → 2,59 s (−64,5 %).
- `sicr` 1.1.1/Namespace, paperkonforme Defaults/Methodenregeln und versionierte Ergebnis-CSVs bleiben unverändert.

##### Wirkung je Speed-up-PR

Wo der Standardlauf im Hostrauschen lag, sind die belastbareren direkten Kernschleifen-, `Rprof()`- oder Mikromessungen genannt.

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

##### Ehrliche Einordnung

Der Gesamtgewinn ist die Summe vieler kleiner, bitgleicher Schritte: Die größten Anteile kommen aus Case-Caching und Setup-Sharing, den Kernschleifen- und Base-R-`prepare_data()`-Umbauten sowie der Szenario-/Backtest-Kontext-Architektur. Mehrere Standardlauf-Messungen lagen im Hostrauschen; die Tabelle nennt deshalb jeweils die belastbareren direkten oder Profil-Belege. PR #78 verfehlte sein eigenes 5-%-Ziel auf `full` mit −4,6 % Benutzer-CPU knapp, lieferte aber den gemeinsamen `sicr()`-Setup-Kontext und 18,1×/24,4× schnellere nichtlineare Pool-Tails.

Die Dokumentation ist im Abschluss-PR #79 zu Issue #63 aktualisiert (`README.md`-Gesamtbilanz, `methode/README.md`-Abschlussbilanz); Rohwerte, Messskripte und Logs liegen im Run-Verzeichnis bzw. den jeweiligen PRs und auf Issue #63.
