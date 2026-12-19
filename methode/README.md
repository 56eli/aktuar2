# Methodische Weiterentwicklung: Umsetzungen

Dieses Verzeichnis enthält lauffähige Umsetzungen und Prototypen zu den Empfehlungen in
[`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md). Wie die Korrekturen in
[`verbesserungen/`](../verbesserungen/) sind sie kein gepflegter Fork von `sicr`, sondern
bauen auf unverändertem `sicr` 1.1.1 auf. Für inhaltliche Aussagen zu Beständen gilt weiterhin
die Voraussetzung, dass die hohen Befunde behoben oder durch die Korrekturen abgefangen sind.

Für eine vereinfachte, rein clientseitige Erkundung mit eigenen Eingabewerten gibt es die
statische, selbstenthaltene Seite für GitHub Pages
[`docs/index.html`](../docs/index.html), erreichbar unter
[https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/). Sie greift die Ideen
von M1, M5 und M6 illustrativ auf und ist **kein Ersatz für `sicr` 1.1.1 oder die R-Hülle**;
Annahmen, Formeln, Abgrenzung und Rechenbeispiele stehen in
[`docs/README.md`](../docs/README.md). Einen vollständigen `sicr`-1.1.1-Lauf im Browser
(webR/R) mit Parametern, CSV-Uploads und -Exporten, optionaler browser-adaptierter
Methodendiagnose (M1/M1b) und Backtest/Zählschicht (M3/M5/M6; illustrativ, nicht kalibriert,
keine Default-Änderung) sowie optionalem Realdaten-Empfänger hinter HTTP Basic Auth
(1 GiB Gesamtvolumen, Aufbewahrung bis zur Löschung durch den Betreiber) bietet der
geschützte Dienst [https://tanjaki.duckdns.org/sicr/](https://tanjaki.duckdns.org/sicr/)
(Zugang beim Betreiber); er ist getrennt von dieser Seite und der R-Hülle.

## Stand

Die Tabelle gibt einen kurzen Überblick. Die Abschnitte weiter unten beschreiben zuerst den
Standardlauf und die Validierung, danach die Bausteine M1–M6 und M8 im Detail mit Messungen
und Grenzen.

| Baustein | Status | Datei / Doku |
|---|---|---|
| M1 Verteilung und Risikomaße | **umgesetzt:** Realisationssummen, Quantile/VaR/TVaR, Unterdeckung, Monte-Carlo-Fehler; äußerer Bootstrap (optional nach Kalenderjahr-Kohorten) und Szenario-Ensemble, Komponenten getrennt; Regeln E1–E3 mit Owner-Entscheidung A (getrennte Ausweisung bleibt Default) | `M1.R`, `M1b.R`, `M1_Regeln.md` |
| M2 Pool- und Parameterdiagnostik | **umgesetzt:** Poolbesetzung und -zusammensetzung, Parameterstand, Szenario-/Tornado-Hülle mit gekoppelten Seeds | `M2.R` |
| Standardausgabe (Punkt 1) | **umgesetzt:** `sicr_standard_report()` führt Verteilung/Risikomaße, getrennte Unsicherheitskomponenten und Pool-/Parameterdiagnostik maschinenlesbar zusammen; optionaler `backtest`-Block für M3/M5; `sicr_standard_write()` schreibt CSVs; Defaults unverändert, keine Gesamtzahl | `Standard.R` |
| Geschwindigkeitsmessung (Issue #55) | **Schritte 1–6 umgesetzt:** reproduzierbare Komponentenzeiten und Rprof-Profil (Vorher-Werte), gebatchte `sicr_batch()`-Simulation (Setup einmal, gekoppelte Seeds `seed - 1 + i` exakt) in M1/M1b/M2/M4-EB/M5/M6/E2E, Case-Caching für `prepare_data()`/`generate_pools()` in M2/M5/M1b/Standard, vektorisierte `distribution_coverage()` in M3 mit Gleichheitstest gegen die skalare Schleife, profilgesteuerte Kernschleifen in der lokalen `sicr_batch()`-Kopie (`xl_cashflow()`, `sample_next_year()`/`get_matrix_info()`, `sample_ibnr()`) und Effizienzpfade `C-V02`/`D-V01` als Methoden-Layer-Nachbauten für `ibnr_transform2dataframe()`/`prepare_ibnr()`/`generate_annuity_payments()`; Nachher-Werte dokumentiert | `Geschwindigkeit.R`, `Simulation.R`, `M2.R`, `M5.R`, `M1b.R`, `Standard.R`, `M3.R`, `M4.R`, `M6.R` |
| Geschwindigkeitsmessung (Issue #63) | **Schritte 1–15 umgesetzt:** unkomprimierte `serialize()`-Case-Cache-Schlüssel, exakte Memoisierung erfolgreicher Validierungen und reiner Setup-Helfer (`prepare_ibnr()`, `pools2matrix()`, `generate_annuity_probabilities()`), optimierte Bootstrap-Vorbereitung (invariante Basis einmal, Replikat-Setup aus wiederverwendeten Claim-Blöcken, konservativer Fallback), gezielte `prepare_data()`/`generate_pools()`-Hotspots (`add_missing_years()` und `generate_pools()` über Integer-Schlüssel/vektorierte Masken mit Paket-Fallback), weiter geschärfte Kernschleifen (`xl_cashflow()`, `sample_next_year()`, `sample_ibnr()` mit Nichtnull-Indexzugriff, gecachtem Tailfaktor und direkter Faktortabelle ohne RNG-/Rechenreihenfolge-Änderung), Setup-Sharing über Szenario-/Backtest-Aufrufe (`generate_annuity_probabilities()` und `generate_history_per_claim()` lokal nachgebaut, Annuitätenzahlungs-/XL-Indizes-Memo über wirksame Felder, wiederverwendete Standard-`sicr_batch()`-Hülle), 2D-Matrizen statt 12-/15-Ebenen-Arrays in der lokalen `sicr_batch()`-Kopie (Metadaten nur bei `detailed_export`, geblockte Future-Renten-Indizes, linearer `sample_ibnr()`-Scan mit gecachter Leading-Maske), der größere XL-Umbau (`.xl_prepare_state()` einmal je `sicr_batch()`-Aufruf, getrennte `.xl_cashflow_internal()`-Pfade für `future`/`history`/`total` mit Trim der trailing-zero-Zukunftsspalten, exakten Dimnames inklusive NULL-Spaltennamen und einzeiligem `cum2inc()`-Zeilennamen, Referenz-/Paket-Fallback für Randfälle und eigene Hooks) sowie die vollständige Base-R-Neufassung der übrigen `prepare_data()`-Schritte (`reduce_data()`, `add_columns()`, `add_indexed_columns()`, `filter_large_claims()`, `add_classes()`, `attach_future_annuities()` mit radix-Sortierung, exakten Integer-Schlüsseln, Attribut-/Warnungs-/RNG-Erhalt und Paket-Fallback), den leichten Paket-Helfern samt `pools2matrix()`-Restposten (lokale IBNR-/XL-Schnellpfade mit Paket-Fallback), dem Template-Cache für eigene `sicr_batch()`-Hüllen (exakter Body-/Formals-Schlüssel, Limit 32, Statistik/Reset, frische Kern-Umgebung je Aufruf) sowie dem lokalen `sicr_series()`-Wrapper mit Setup-Sharing über Realisationen (einmaliges `sicr()`-Setup, exakte Seeds `seed - 1 + i`, RNG-/Ausgabe-/Warnungs-/Fehler-/`conditionCall`-Parität, Paket-Fallback, JIT nur während des lokalen Laufs kurz aus und per `on.exit()` wiederhergestellt, Erreichbarkeit über `M3.R`/`Simulation.R` in den Skriptpfaden) und der Kernschleifen-/Profilrest-Schärfung (gemeinsame Cache-Vorbereitung, inline geführte Jahresschleife der lokalen `sicr_batch()`-Kopie ohne jährliche 8-Spalten-Matrixallokation, `known_claims_reserve`/`known_claims_dev` und XL-/IBNR-Arrays nur bei Bedarf, unveränderte `runif()`-Reihenfolge) sowie der Szenario-/Backtest-Kontext-Architektur (im Backtest nur die benötigten Ausgabefelder `detailed_export = FALSE` und direkt auf die Ist-Jahre beschränkte Ansichten, Gruppenaggregation in `distribution_coverage()` ohne Zell-data.frame, Poolzellen ohne je Zelle neu zugeschnittenen data.frame mit exakter Zeilennamen-/Attributgleichheit, AST-basierte Batch-Hüllenmuster statt wiederholtem `deparse()`/`gsub()`) sowie den profilgetriebenen Setup- und `prepare_data()`-Restpfaden (identitätsbasierter Case-Key-Cache, schneller exakter `claims_data_ok()`-Pfad, gruppierte Cumsummen/Zerobehandlung/Identitäts-Sortierung in `prepare_data()`) und dem vollständigen gemeinsamen `sicr()`-Setup-Kontext in den Szenario-/Stichtags-/Backtest-Schleifen (Validierung, Pools, IBNR, Annuitäten, XL und wirksame Flags je exaktem Feld-Schlüssel geteilt, unveränderte Warnungs-/Fehler-/`conditionCall`-/RNG-Parität, Paket-Fallback, strikte effektive Case-Cache-Schlüssel ohne erneute Serialisierung, schneller `sicr_generate_pools()`-Pfad für nichtlineare Tails per `tail_factor`) ohne Änderung an `sicr` 1.1.1, Defaults oder Ergebnis-CSVs; Nachher-Werte sowie Abschluss-Simulation, Legacy-`sicr`-1.1.1-Vergleich und Gesamtbilanz dokumentiert | `Simulation.R`, `Validierung.R`, `M2.R`, `M4.R`, `M5.R`, `M1b.R` |
| Eingabe- und Annahme-Prüfung (Punkt 4) | **umgesetzt:** `sicr_validate()` prüft Jahreszuordnung, Exposure, G gegen RV-Priorität, M/T-Konsistenz und bestehende Eingabeprüfungen; Reconciliation Brutto = Zediert + Netto; keine stillen Korrekturen oder Default-Änderungen | `Validierung.R` |
| End-to-End-Validierung (Punkt 2) | **umgesetzt:** synthetischer DGP mit bekannter Wahrheit, kanonische Normalisierung, Permutations- und Failure-Injection-Prüfung, Kalibrierungslauf (Bias, Intervallüberdeckung, SBC-Mittelrang); Grenzen dokumentiert | `E2E.R` |
| M3 Backtesting, Ultimate, Verteilungsabdeckung | **umgesetzt:** Ultimate-Kennzahl, Benchmark aus eigener Historie (`ultimate_history_benchmark()`), Intervallüberdeckung/PIT/CRPS (`sicr_series()`), Zeitreihe mit Drift-Hinweis (`sicr_tail_scenario_timeseries()`); **FR/Proxy-only-Kalibrierung** auf CASdatasets ([`Realdaten.md`](Realdaten.md)); deutsche Realdaten zurückgestellt; offen: Festlegung von Statistik/Fenster | `M3.R` |
| M4 Poolstabilität | **umgesetzt:** feste/adaptive IBNR-, Pretail- und Nachlaufbündelung, 3.2.7-Schätzung des Jahres des Großwerdens, EB-Pooling mit ausgewiesener Pooling-Unsicherheit; Alt-Schäden-Ausschluss mit Owner-Entscheidung A (`M4_AltSchaeden.md`); **FR/Proxy-only-Kalibrierung** auf CASdatasets inklusive fester/adaptiver Schwellen und EB ([`Realdaten.md`](Realdaten.md)); deutsche Realdaten zurückgestellt | `M4.R`, `M4_AltSchaeden.md` |
| M5 Nachlauf, Renten-Nachlauf, Langlebigkeit | **umgesetzt:** lineare Paper-Form als Default plus optionale Tail-Formen, Szenario-Hülle, belegter Renten-Nachlauf-Verdacht mit optionaler Sensitivitätsvariante `annuity_tail = "none"`, Generationstafel, Kalibrierungsdiagnose und M3-Zeitreihe; Owner-Entscheidung Option A für alle drei Themen; **FR/Proxy-only-Diagnose** auf CASdatasets ohne Renten/Sterblichkeit ([`Realdaten.md`](Realdaten.md)); deutsche Realdaten zurückgestellt | `M5.R`, `M5_Entscheidung.md` |
| M6 Spätgroßschadenzahlen stochastisch | **umgesetzt:** Poisson-/Negativ-Binomial-Zählschicht mit Überdispersionsprüfung, optionale `alpha`-MLE, Zellbündelung, multiplikativer O/E-Bootstrap, deterministischer Vergleichsfall, M3-Validierung, Kalibrierungsdiagnose und synthetische NB2-/Poisson-Kalibrierung; Defaults unverändert; Owner-Entscheidung Option A für alle vier Themen; **FR/Proxy-only-Kalibrierung** auf CASdatasets ([`Realdaten.md`](Realdaten.md)); deutsche Realdaten zurückgestellt | `M6.R`, `M6_Kalibrierung.md` |
| M7 AAD/AAL und weitere RV-Konstrukte | zurückgestellt: nur bei Materialität, sonst Komplexität ohne Nutzen | – |
| M8 Gemeinsame Kalenderjahr-Schocks | **Evidenzprüfung umgesetzt, keine belastbare Evidenz:** Permutationstest auf gemeinsame Kalenderjahr-Effekte in M3-Zellresiduen und synthetische Größen-/Power-Kontrolle; keine gemeinsamen Schocks, Punkte 9–11 aus Issue #25 zurückgestellt, Defaults unverändert | `M8.R`, `M8_Evidenz.md` |

## Owner-Entscheidungen und Realdaten (2026-12-16)

Der Owner hat am 2026-12-16 die empfohlenen Optionen bestätigt („1-4 sounds good“):
Alt-Schäden-Ausschluss Option A ([`M4_AltSchaeden.md`](M4_AltSchaeden.md)),
M1 E1–E3 jeweils Option A ([`M1_Regeln.md`](M1_Regeln.md)),
M5 Option A für alle drei Themen ([`M5_Entscheidung.md`](M5_Entscheidung.md)) und
M6 Option A für alle vier Themen ([`M6_Kalibrierung.md`](M6_Kalibrierung.md)).
Damit bleiben die paperkonformen Defaults unverändert; kombinierte Unsicherheitsausgaben,
optionale Default-Varianten und der Alt-Schäden-Einschluss sind nicht aktiviert.
Reale **deutsche** Bestände für die Kalibrierung sind weiterhin zurückgestellt. Die Prüfung
frei verfügbarer aggregierter Abwicklungsdreiecks-Datensätze ergab kein passendes
`sicr`-fähiges Schema; ein öffentlicher schadenebener CASdatasets-Feuerbestand
(`freclaimset3fire9207`) wurde dagegen im geschützten `/sicr`-Dienst konvertiert und mit
Proxy-Indizes/-Exposure sowie deaktivierten Renten/RV getestet. Auf diesem Bestand liegt
jetzt ein reproduzierbarer **FR/Proxy-only-Kalibrierungslauf** für M3–M6 vor
([`Realdaten.md`](Realdaten.md)): französische kommerzielle Feuerdaten, deutsche CPI-/GDV-Reihen
als Proxys, keine Renten/Sterblichkeit/Age-Shift- und keine echten RV-Daten; alle Ergebnis-CSVs
tragen `portfolio_label`/`proxy_only = TRUE`. Die paperkonformen Defaults bleiben unverändert,
und die deutschen Einzelschäden, individuellen Renten und echte Rückversicherung fehlen weiter.
Welche Felder und Schemata ein realer deutscher Bestand für `data_origin = "real"` mitbringen muss,
steht in der [`Datenanforderungs-Checkliste`](Realdaten_Anforderung.md).

### Kalibrierung auf dem öffentlichen CASdatasets-Bestand (FR/Proxy-only)

Der Lauf ist mit `skripte/methode_kalibrierung_casdatasets.R` reproduzierbar:

```sh
Rscript skripte/methode_kalibrierung_casdatasets.R \
  <sicr-claims-fire.csv> <historic_indices_1992_2007.csv> \
  <exposure_1992_2007.csv> ergebnisse 2 42
```

Eingaben (nicht im Repository): konvertierte CASdatasets-`freclaimset3fire9207`-Schäden,
105.579 Zeilen / 58.056 Schäden, SHA-256
`46356aa465bbc54b3c712ee8c97e77f5d74b121546407a73f628a5b8519884df`; Proxy-Indizes
`7127796f8517862dfc341c9bb2aa9e94a68398be0f1f789ee73a1e0955621ea0` und
Proxy-Exposure `766c7b20c547ea183db8a2addbad0d9c16688d7f1a8188c0f530bcdcf081cf0c`.
Parameter: 1992–2007, Bewertung 2006, Backtest 2007, `index_year = 2006`,
`threshold = 400000`, `reserve_classes` wie in den Beispielen, `start_of_tail = 17`,
`end_of_tail = 50`, `n = 2`, `seed = 42..43`; Renten/Sterblichkeit/RV alle `NULL`.
Die Tabellen stehen unter `ergebnisse/methode_kalibrierung_casdatasets_fire_*.csv`
(u. a. `m3_coverage.csv`, `m3_ultimate_summary.csv`, `m4_ranking.csv`,
`m5_ranking.csv`, `m6_ranking.csv`, `m6_models.csv`, `metadata.csv`); Befunde und
Grenzen (u. a. M4-IBNR nur 4 Zellen, M5 ohne Mehrjahres-Horizont und ohne Renten/
Sterblichkeit, M6 nur 7 aktive Zellen, `n = 2`) stehen in
[`Realdaten.md`](Realdaten.md).

## Standardlauf: M1 + M2 (und optionaler M3/M5-Backtest) in einem Aufruf

`source("methode/Standard.R")` lädt die dünne Orchestrierungsfunktion
**`sicr_standard_report(base, ...)`** und den CSV-Writer
**`sicr_standard_write(report, output_dir, prefix, suffix)`**. Der Standardlauf
ruft unverändert `sicr_uncertainty_report()` (M1/M1b) und `pool_diagnostics()`
(M2) auf; mit dem optionalen Argument `backtest` bindet er zusätzlich
`sicr_tail_scenario_timeseries()` (M5/M3: Coverage-Auswertung über mehrere
Bewertungsstichtage/Versionssätze mit Drift-Hinweis) und bei übergebenen
Dreiecken `ultimate_backtest()` (M3: rollierende Ultimate-Historie samt
Zusammenfassung) ein. `sicr`, die Defaults der Einzelfunktionen und die
getrennte Ausweisung bleiben unverändert. Es gibt weiterhin keine Gesamtzahl und
keine Spalte `total` oder `combined`.

- **Rückgabe von `sicr_standard_report()`** ist eine Liste mit Klasse
  `sicr_standard_report`:
  - `risk_measures` (und gleichbedeutend `process`): lange Tabelle der
    Prozessverteilung je Sicht (`gross`, `ceded`, `net`) mit `measure`
    (`mean`, `VaR`, `TVaR`, `underfunding_probability`), `level`, `value` und
    `mc_se`;
  - `process_realisations`, `parameter_bootstrap`, `parameter_summary`,
    `parameter_realisations`, `scenario_ensemble`, `scenario_tornado`:
    dieselben getrennten Komponenten wie in `sicr_uncertainty_report()`;
  - `diagnostics`: `occupancy`, `composition`, `parameters` und `thin_below`
    aus `pool_diagnostics()` auf denselben aus `base` gebauten Pools, ohne
    neue Simulation;
  - `validation`: maschinenlesbarer Bericht aus `sicr_validate()` mit
    `checks` (Spalten `check`, `area`, `severity`, `passed`, `observed`,
    `expected`, `message`), `valid`/`ok`, `all_passed`, `n_checks`,
    `n_errors`, `n_warnings` und `metadata`; Fehler mit `severity = "error"`
    brechen den Standardlauf vor dem Aufbau der Pools/Simulation ab,
    Warnungen bleiben sichtbar und ändern `valid`/`ok` nicht; die
    Reconciliation (`area = "reconciliation"`) prüft Brutto = Zediert + Netto
    auf Realisationen und Mittelwerten;
  - `backtest`: `NULL` ohne Backtest-Konfiguration, sonst die Auswertung aus
    `sicr_tail_scenario_timeseries()` und optional `ultimate_backtest()`:
    `coverage` (je Versionssatz/Szenario/Sicht mit `prev_version_set`,
    `drift_*`, `drift_hint` und `drift_detail`), `ultimate` (Ultimate-Kennzahl
    je Stichtag/Portfolio mit Drift), bei gesetzten Dreiecken zusätzlich
    `ultimate_series` und `ultimate_summary` (vollständige rollierende
    Ultimate-Historie und Zusammenfassung) sowie `ultimate_formula` und
    `ultimate_benchmark_origin`, `runs` (ohne Laufzeit), `coverage_detail`,
    `specs`, `n`, `seed`, `seed_range`, `levels`, `views`, `groups`,
    `drift_tolerance`, `note` (Abgrenzung zur Signifikanz) und
    `elapsed_seconds`; ohne Konfiguration bleibt `backtest` `NULL`, die
    bestehenden Rückgabefelder und Tabellen bleiben unverändert;
  - `metadata`: Einstellungen (`n`, `n_boot`, `n_scenario`, Seeds, `level`,
    `probs`, `unit`, `components_separate = TRUE`, Hinweis) sowie `thin_below`,
    `diagnostics_separate = TRUE` und `diagnostics_note`; mit Backtest
    zusätzlich `backtest_present`, `backtest_n`, Seeds, `backtest_seed_start/end`,
    `backtest_drift_tolerance`, `backtest_levels/views/groups`,
    `backtest_version_sets`, `backtest_has_ultimate` und `backtest_note`
    (Abgrenzung: Drift-Hinweis ist keine Signifikanzaussage); stets
    `validation_valid`, `validation_all_passed`, `validation_n_checks`,
    `validation_n_errors`, `validation_n_warnings` und `validation_note`;
  - `elapsed_seconds` und `elapsed_components` (Prozess, Bootstrap,
    Szenarien, Diagnose; mit Backtest zusätzlich `backtest`);
  - mit gesetztem `output_dir` zusätzlich `written_files`: die vom Writer
    zurückgegebenen CSV-Pfade.
- **`sicr_standard_write()`** schreibt die Tabellen als CSV nach `output_dir`
  (Standard `ergebnisse`) mit Dateinamen `<prefix>_<tabelle>[_<suffix>].csv`
  und gibt die Pfade unsichtbar zurück. Der Standardlauf kann mit
  `output_dir`/`prefix`/`suffix` direkt schreiben und legt die Pfade dann in
  `written_files` ab. Stets kommt die Tabelle `validation` mit den
  Prüfzeilen aus `report$validation$checks` hinzu; mit Backtest kommen die Tabellen `backtest_coverage`,
  `backtest_ultimate`, `backtest_ultimate_series`, `backtest_ultimate_summary`
  (die letzten drei nur bei gesetzten Dreiecken) und `backtest_runs` hinzu; die
  Backtest-Laufzeit steht nur im R-Objekt, nicht in der versionierten `backtest_runs`-CSV.
- Alle Argumente von `sicr_uncertainty_report()` (`n`, `n_boot`,
  `n_scenario`, `seed`, `process_seed`, `scenario_seed`, `level`, `probs`,
  `scenarios`, `n_boot_mc`, `progress`, `unit`) werden durchgereicht; zusätzlich
  `thin_below` (Standard 5) für die Pool-Diagnose. Der optionale Parameter
  `backtest = NULL` erwartet eine benannte Liste mit `specs` (an
  `sicr_tail_scenario_timeseries()` durchgereicht) und optional `scenarios`,
  `n` (Standard `n_scenario`), `seed` (Standard `seed`), `levels`, `views`,
  `groups`, `paid`, `reserved` (nur gemeinsam), `benchmarks`,
  `include_baseline` und `drift_tolerance` (Standard 0,05); unbekannte Felder
  werden abgelehnt. Der optionale Parameter `cache = NULL` nimmt einen Cache aus
  `sicr_case_cache_new()` entgegen (Standard: je Aufruf frisch), sodass
  `prepare_data()`/`generate_pools()` zwischen Diagnose, Prozess, Szenarien und
  Backtest nur bei geänderten wirksamen Eingaben neu laufen. Die Defaults der
  Simulation und von `sicr()` bleiben paperkonform unverändert.

Beispiel aus der Repo-Wurzel:

```r
source("methode/Standard.R")
bericht <- sicr_standard_report(
   base,
   n = 5, n_boot = 5, n_scenario = 2,
   seed = 12345, process_seed = 12345, scenario_seed = 12345,
   unit = "claim",
   output_dir = "ergebnisse", prefix = "methode_standard", suffix = "minimal"
)
bericht$risk_measures
bericht$diagnostics$occupancy
bericht$parameter_summary
bericht$scenario_tornado
```

`base` hat dieselben Felder wie in `skripte/methode_m1b.R` und
`skripte/methode_m2.R`. Auf der Kommandozeile:

```sh
Rscript skripte/methode_standard.R minimal 5 5 2
Rscript skripte/methode_standard.R full 2 3 2
```

### Messung Standardlauf

Aufruf wie oben (Seed 12345, gekoppelte Seeds, `thin_below = 5`, R 4.3.3,
`sicr` 1.1.1, 2026-12-15 UTC); die Werte sind Illustration mit kleinem
`n`/`B` und Monte-Carlo-verrauscht:

| Datensatz | n / B / Szenarien | Laufzeit gesamt | Prozess | Bootstrap | Szenarien | Diagnose | Backtest | Zellen (Pretail/Nachlauf/IBNR) | Dummy / leer / dünn |
|---|---|---:|---:|---:|---:|---:|---:|---|---|
| `minimal` | 5 / 5 × 5 / 2 | 19,72 s | 0,75 s | 2,72 s | 4,72 s | 1,28 s | 10,16 s | 130 (90/6/34) | 46 / 77 / 50 |
| `full` | 2 / 3 × 2 / 2 | 53,90 s | 2,27 s | 4,81 s | 18,42 s | 1,34 s | 26,93 s | 130 (90/6/34) | 1 / 20 / 15 |

Prozessverteilung (feste Pools/Parameter):

| Datensatz | Sicht | Mittel | VaR 95 % | TVaR 95 % |
|---|---|---:|---:|---:|
| `minimal` | brutto | 3.255.043 | 3.833.239 | 3.946.974 |
| `minimal` | zediert | 911.516 | 1.057.990 | 1.090.157 |
| `minimal` | netto | 2.343.527 | 2.775.470 | 2.856.818 |
| `full` | brutto | 123.934.642 | 124.194.580 | 124.223.462 |
| `full` | zediert | 47.794.663 | 48.362.449 | 48.425.537 |
| `full` | netto | 76.139.979 | 76.967.703 | 77.059.672 |

Der Parameter-Bootstrap liegt bei `minimal` mit dem Brutto-Mittel je Replikation
zwischen 151.522 und 5.455.784 (Mittel 2.907.717, SD 2.137.291), bei `full`
zwischen 112.215.208 und 163.550.933 (Mittel 139.592.570, SD 25.838.079); die
stärksten Tornado-Ausschläge (Brutto-Mittel) sind bei `minimal` `G_high`
(−77,1 %), `index_high` (+66,5 %) und `history_low` (−66,0 %), bei `full`
`index_high` (+26,9 %), `index_low` (−18,2 %) und `T_low` (+12,3 %). Die
Szenarien bleiben Sensitivität/Stressband, keine Wahrscheinlichkeitsverteilung,
und die drei Unsicherheitsquellen werden nicht addiert oder gemischt (Regeln
und bestätigte Owner-Entscheidungen E1–E3 (Option A) siehe `M1_Regeln.md`).

Der Standardlauf führt zusätzlich die M3/M5-Zeitreihe mit drei Stichtagen
2020–2022 (Basisdaten und Seed 12345 wie im M5-Messlauf, Szenarien `tail_fast`,
`M_high`, `annuity_tail_separate`, `generation_longevity` plus Baseline,
Benchmark 10 %, Toleranz 0,05) aus. Die Coverage-Baseline `claims` (50/90/95 %
sind in diesem Beispiel gleich) beträgt bei `minimal` 0,769 / 0,692 / 0,733 mit
PIT 0,400 / 0,508 / 0,533 und 35 von 40 Drift-Hinweisen, bei `full`
0,497 / 0,496 / 0,550 mit PIT 0,492 / 0,510 / 0,501 und 40 von 40
Drift-Hinweisen. Die Ultimate-Kennzahl `claims` steigt über die Stichtage
0,052 / 0,104 / 0,117 (Drift +0,052 / +0,013; nur der erste Sprung überschreitet
die Schwelle), `annuities` fällt 0,069 / 0,044 / 0,016 (Drift −0,025 / −0,028,
unterhalb der Schwelle); die vollständige rollierende Ultimate-Historie hat
`claims` 34 Kennzahljahre (Mittel 0,363, Median 0,197, 33 über Benchmark 10 %,
0 über eigener Historie) und `annuities` 29 Kennzahljahre (Mittel 0,101, Median
0,072, 8 über Benchmark, 3 über eigener Historie). Die Werte entsprechen der
M5-Messung; der Drift-Hinweis ist eine Schwellenmarkierung, keine
Signifikanzaussage, und die Defaults bleiben paperkonform.

Die maschinenlesbaren Tabellen stehen versioniert unter
`ergebnisse/methode_standard_<tabelle>_<datensatz>.csv` mit den Tabellen
`risk_measures`, `process_realisations`, `parameter_bootstrap`,
`parameter_summary`, `parameter_realisations`, `scenario_ensemble`,
`scenario_tornado`, `pool_occupancy`, `pool_composition`, `pool_parameters`,
`validation`, `backtest_coverage`, `backtest_ultimate`, `backtest_ultimate_series`,
`backtest_ultimate_summary`, `backtest_runs` und `metadata`.

### Geschwindigkeitsmessung (Issue #55, Schritt 1)

`skripte/methode_geschwindigkeit.R` misst denselben Standardlauf reproduzierbar auf
`minimal`/`full` mit festen Seeds (`seed = process_seed = scenario_seed = 12345`,
Backtest-Seed `12345`), Komponentenzeiten aus `sicr_standard_report()` und einem
Funktionsprofil über `Rprof()` (Intervall 0,01 s). Die Standardwerte sind
`minimal` mit `n = 5`, `n_boot = 5`, `n_scenario = 2` und `full` mit `n = 2`,
`n_boot = 3`, `n_scenario = 2`; der Backtest nutzt wie im Standardlauf drei
Stichtage (`vy2020`–`vy2022`), vier Szenarien plus Baseline, `backtest n = n` und
Benchmark 10 %. Vor der ersten Messung je Datensatz läuft ein Aufwärmlauf mit
derselben Konfiguration (nicht gemessen), damit die JIT-Kompilierung die Zeiten
nicht verfälscht; `AKTUAR_BENCHMARK_WARMUP=nein` überspringt ihn. Das Skript
schreibt keine Standardlauf-Ergebnis-CSVs und lässt Defaults sowie Ergebnisse
unverändert.

```sh
Rscript skripte/methode_geschwindigkeit.R minimal 5 5 2
Rscript skripte/methode_geschwindigkeit.R full 2 3 2
Rscript skripte/methode_geschwindigkeit.R  # beide Datensätze mit Standardwerten
```

Je Datensatz entstehen
`ergebnisse/methode_geschwindigkeit_komponenten_<datensatz>.csv` (Spalten u. a.
`total_seconds`, `process_seconds`, `bootstrap_seconds`, `scenarios_seconds`,
`diagnostics_seconds`, `backtest_seconds`) und
`ergebnisse/methode_geschwindigkeit_profil_<datensatz>.csv` (Funktionszeiten und
-prozente aus `Rprof`). Optional folgen `wiederholungen`, `ausgabe` und
`profil = ja|nein` als Argumente 5–7.

**Vorher-Werte** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64; eine
Wiederholung, Aufwärmlauf eingerechnet, Werte maschinen- und laufzeitabhängig):

| Datensatz | n / B / Szenarien | Laufzeit gesamt | Prozess | Bootstrap | Szenarien | Diagnose | Backtest |
|---|---|---:|---:|---:|---:|---:|---:|
| `minimal` | 5 / 5 × 5 / 2 | 13,70 s | 0,46 s | 1,99 s | 3,51 s | 0,47 s | 7,22 s |
| `full` | 2 / 3 × 2 / 2 | 52,83 s | 1,23 s | 4,08 s | 19,77 s | 0,86 s | 26,70 s |

Funktionsprofil (Ausschnitt, Gesamtzeitanteile; Elternfunktionen überlappen sich,
vollständige Profile in den CSVs):

| Funktion | `minimal` | Anteil | `full` | Anteil |
|---|---:|---:|---:|---:|
| `sicr::sicr` | 2,85 s | 20,1 % | 12,62 s | 24,4 % |
| `sicr_scenarios` | 3,68 s | 25,9 % | 18,03 s | 34,9 % |
| `sicr_scenario_build` | 3,17 s | 22,3 % | 10,95 s | 21,2 % |
| `.m5_variant_series` | 3,37 s | 23,7 % | 10,65 s | 20,6 % |
| `.m5_build_case` | 2,50 s | 17,6 % | 8,67 s | 16,8 % |
| `distribution_coverage` | 1,42 s | 10,0 % | 6,63 s | 12,8 % |
| `xl_cashflow` | 0,34 s | 2,4 % | 4,57 s | 8,8 % |
| `sicr_bootstrap` | 2,07 s | 14,6 % | 4,32 s | 8,4 % |
| `sample_next_year` | 0,44 s | 3,1 % | 1,32 s | 2,6 % |
| `sample_ibnr` | 0,20 s | 1,4 % | 0,89 s | 1,7 % |
| `get_matrix_info` | 0,28 s | 2,0 % | 0,74 s | 1,4 % |

Damit sind die Vorher-Werte für die folgenden Schritte aus Issue #55
(Batched-Seed/Prepared-Simulation, Case-Caching, vektorisierte
`distribution_coverage()`, profilgesteuerte Kernschleifen) festgehalten; die
Methode, paperkonformen Defaults und Ergebnis-CSVs bleiben unverändert.

### Gebatchte Simulation (Issue #55, Schritt 2)

`methode/Simulation.R` lädt **`sicr_batch(seeds, ..., sim_fun = NULL,
pools_list = NULL, ibnr_prepared_list = NULL)`**. Die Funktion erzeugt aus der
installierten `sicr::sicr()`-Funktion eine lokale Kopie mit unverändertem
Paket-Namespace und setzt vor jeder Realisation exakt `set.seed(seeds[i])`; das
sicr()-Setup (Validierung, `pools2matrix()`, `prepare_ibnr()`,
Annuitätenzahlungen/-wahrscheinlichkeiten, XL-Indizes) läuft einmal je Aufruf.
Zurückgegeben wird eine Liste mit einem vollständigen `sicr()`-Ergebnisarray je
Realisation (inklusive `detailed_export` und Attribut `ibnr_list`), das
bitgleich zu `sicr::sicr(n = 1, seed = seeds[i], ...)` ist; der RNG-Zustand
nach der letzten Realisation entspricht der bisherigen Schleife. Für die
Huellen, bei denen sich Pools (M4-EB) oder die vorbereiteten IBNR-Listen (M6)
je Realisation ändern, aktualisiert der innere Lauf nur diese
realisationsspezifischen Setup-Objekte, das übrige Setup bleibt geteilt.

Umgestellt sind die Realisationsschleifen in `M1.R` (`sicr_realisations()`,
worüber auch `M1b.R` und `E2E.R` laufen), `M2.R` (`sicr_scenario_run()`),
`M4.R` (EB-Loop mit `pools_list`; der bestehende `sicr(n = n)`-Aufruf der
Poolstabilität bleibt für exakte Seed-Gleichheit unverändert), `M5.R`
(`sicr_tail_scenario_run()` und `.m5_variant_series()`) sowie `M6.R`
(Zählschicht mit `ibnr_prepared_list`). Paperkonforme Defaults, Methodenregeln
und die Ergebnis-CSVs des Standardlaufs bleiben unverändert.

**Nachher-Werte** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64; eine
Wiederholung mit Aufwärmlauf, dieselbe Konfiguration und dasselbe Skript wie
die Vorher-Werte, Ausgabe in ein temporäres Verzeichnis):

| Datensatz | n / B / Szenarien | Laufzeit gesamt | Prozess | Bootstrap | Szenarien | Diagnose | Backtest |
|---|---|---:|---:|---:|---:|---:|---:|
| `minimal` | 5 / 5 × 5 / 2 | 10,74 s | 0,31 s | 1,28 s | 3,25 s | 0,46 s | 5,40 s |
| `full` | 2 / 3 × 2 / 2 | 49,55 s | 1,14 s | 4,06 s | 17,07 s | 0,98 s | 26,12 s |

Gegenüber den Vorher-Werten liegt die Gesamtzeit in dieser Einzelmessung bei
`minimal` um ca. 22 % und bei `full` um ca. 6 % niedriger; die verbleibenden
großen Anteile (Szenario-/Backtest-Fallaufbau und `distribution_coverage()`)
sind die nächsten Schritte aus Issue #55. Die derzeit versionierten CSVs
`ergebnisse/methode_geschwindigkeit_*` sind die Schritt-1-Basismessung; die
Nachher-Messung lief über das `ausgabe`-Argument in ein temporäres Verzeichnis,
und `skripte/methode_geschwindigkeit.R` erzeugt aktuelle Werte reproduzierbar neu. `tests/methode/test-Batch.R` prüft die
bitgleiche Übereinstimmung von `sicr_batch()` mit `sicr(n = 1)` sowie des
Standardlaufs (Prozess, Bootstrap, Szenarien, Backtest) und von
M4-EB/M5/M6/E2E gegen die ungebatchte Referenz auf `minimal` und `full`.

### Case-Caching (Issue #55, Schritt 3)

`methode/M2.R` stellt **`sicr_case_cache_new()`**, **`sicr_case_cache_reset(cache)`**
und **`sicr_case_cache_stats(cache)`** bereit. Ein Cache ist ein `environment`,
der die vorbereiteten Daten (`indices`, `extended`, `large_claims_list`,
`history`) und die Pools (`generate_pools()`) je wirksamer Eingabekonfiguration
hält. Der Schlüssel sind unkomprimierte `serialize()`-Bytes aller wirksamen
Eingaben und wird per `identical()` verglichen (exakte Gleichheit ohne
Hash-Kollisionsrisiko, ohne gzip-Kompression je Schlüssel; siehe Issue #63,
Schritt 1): Geänderte Eingaben erzeugen einen
anderen Schlüssel und bauen automatisch neu; `sicr_case_cache_reset()` leert
einen Cache explizit. Die Vorbereitung wird über `claims_data`,
`historic_indices`, `first_orig_year`, `last_orig_year`, `threshold`,
`reserve_classes`, `pool_of_annuities`, `expected_year_of_growing_large`,
`index_year`, `index_gross_future`, `index_re_future` und `history_column`
geschlüsselt; die Pools zusätzlich über die Vorbereitungs-ID, `years_for_pools`,
`start_of_tail`, `end_of_tail`, `lower_outlier_limit`, `upper_outlier_limit`,
`pool_of_annuities` und die normalisierte Tail-Form (lineare Äquivalente
`linear`, `power` mit `shape = 1` und `exponential` mit `rate = 0` teilen einen
Schlüssel). Felder, die weder `prepare_data()` noch `generate_pools()` speisen
(`age_shift`, `mortality`, `exposure`, `active_annuities`, `reinsurance`,
`years_for_ibnr_pools`, `annuity_tail`), treffen den Cache.

Die Hüllen `sicr_scenario_build()`, `sicr_scenario_run()`, `sicr_scenarios()`
(M2), `.m5_build_case()`, `sicr_tail_scenario_run()`, `sicr_tail_scenarios()`,
`sicr_tail_scenario_calibration()`, `sicr_tail_calibration_diagnostic()`,
`sicr_tail_scenario_timeseries()` (M5), `sicr_uncertainty_report()` (M1b) und
`sicr_standard_report()` (Standard) nehmen optional `cache = NULL`. Die
zusammengesetzten Wrapper (`sicr_scenarios()`, `sicr_tail_scenarios()`,
`sicr_tail_scenario_calibration()`, `sicr_tail_scenario_timeseries()`,
`sicr_uncertainty_report()` und `sicr_standard_report()`) legen ohne
übergebenen Cache einen frischen an und reichen ihn an verschachtelte Aufrufe
weiter (`sicr_tail_calibration_diagnostic()` reicht ihn an
`sicr_tail_scenario_calibration()` weiter), sodass keine Zustandsreste zwischen
Aufrufen entstehen; die Basis-Funktionen `sicr_scenario_build()`,
`sicr_scenario_run()`, `.m5_build_case()` und `sicr_tail_scenario_run()` geben
`cache = NULL` lediglich weiter und bauen dann frisch ohne Cache-Umgebung. Der
Parameterbootstrap baut je Replikation bewusst frische Fälle, weil jede Ziehung
neue `claims_data` erzeugt. Im Standardlauf teilen Diagnose,
Prozess, Szenario-Ensemble und Backtest denselben Cache; im Backtest teilen
alle fünf Szenarien je Stichtag die Vorbereitung (1 Vorbereitungslauf statt 6),
und die drei linearen Szenarien teilen die Pools (3 Poolläufe statt 6 Aufbauten
inklusive des doppelten Baseline-Aufbaus).

`tests/methode/test-Cache.R` prüft Treffer/Wiederholung, explizite
Invalidierung per `sicr_case_cache_reset()`, die Abdeckung aller wirksamen
Eingaben (jede Änderung baut neu und ist identisch zum frischen Aufbau; die
unwirksamen Felder treffen), die M2-/M5-Schlüsselgleichheit, die erwarteten
Trefferzahlen für `sicr_tail_scenario_calibration()`, `sicr_tail_scenarios()`,
`sicr_scenarios()` und `sicr_standard_report()` sowie die Ergebnisgleichheit
der gecachten Hüllen gegen frisch gebaute Fälle. Defaults, Methodik und
Ergebnis-CSVs des Standardlaufs bleiben unverändert.

**Nachher-Werte (Schritt 3)** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux
aarch64; je Datensatz ein Aufwärmlauf und eine Messung mit
`sicr_benchmark_lauf()` in Standardkonfiguration, Seed 12345, direkt
hintereinander auf `origin/main` `97d41b7` und diesem Branch; absolute Zeiten
sind maschinen- und laufzeitabhängig):

| Datensatz | Stand | Laufzeit gesamt | Prozess | Bootstrap | Szenarien | Diagnose | Backtest |
|---|---|---:|---:|---:|---:|---:|---:|
| `minimal` | `origin/main` | 14,66 s | 0,65 s | 1,65 s | 4,58 s | 0,65 s | 7,09 s |
| `minimal` | Case-Cache | 9,21 s | 0,39 s | 1,56 s | 2,72 s | 0,82 s | 3,68 s |
| `full` | `origin/main` | 56,99 s | 1,25 s | 4,64 s | 22,17 s | 0,86 s | 27,44 s |
| `full` | Case-Cache | 37,74 s | 0,58 s | 3,57 s | 13,79 s | 0,99 s | 18,59 s |

Der Backtest allein sinkt in dieser Vergleichsmessung auf `minimal` um
48 % (7,09 s → 3,68 s) und auf `full` um 32 % (27,44 s → 18,59 s); der
Gesamtlauf um 37 % bzw. 34 %. Die versionierten CSVs
`ergebnisse/methode_geschwindigkeit_*` bleiben die Schritt-1-Basismessung.

### Vektorisierte Verteilungsabdeckung (Issue #55, Schritt 4)

`distribution_coverage()` in `methode/M3.R` berechnet die Zellen nicht mehr in
einer skalaren Schleife: Die Realisationen aller Zellen werden als Matrix
sortiert, Quantile (Typ 7), Intervallüberdeckung (einschließende Grenzen), PIT
(Mid-Rank bei Ties) und CRPS matrixweise je Zelle berechnet; auch die
Gruppenzeilen entstehen ohne `data.frame` je Stufe. Semantik,
Gruppenreihenfolge, Spalten und Attribute bleiben unverändert; `sim` und
`actual` werden weiter validiert. `tests/methode/test-M3.R` vergleicht die
vektorisierte Funktion per `expect_identical` mit einer skalaren Referenz der
bisherigen Zellen-Schleife (Ties, ganzzahlige Werte, mehrere Jahre, vertauschte
Zeilen und Spalten sowie verschiedene `levels`/`groups`).

**Nachher-Werte (Schritt 4)** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux
aarch64; je Datensatz Aufwärmlauf und Messung mit `sicr_benchmark_lauf()` in
Standardkonfiguration, Seed 12345, direkt auf `origin/main` `c36a290` und
diesem Branch, je drei Läufe, Median der Komponenten; absolute Zeiten
maschinen- und laufzeitabhängig):

| Datensatz | Stand | Laufzeit gesamt | Prozess | Bootstrap | Szenarien | Diagnose | Backtest |
|---|---|---:|---:|---:|---:|---:|---:|
| `minimal` | `origin/main` (`c36a290`) | 8,44 s | 0,20 s | 1,36 s | 2,16 s | 0,52 s | 3,64 s |
| `minimal` | `distribution_coverage()` vektorisiert | 7,87 s | 0,18 s | 1,40 s | 2,26 s | 0,47 s | 2,95 s |
| `full` | `origin/main` (`c36a290`) | 39,07 s | 0,73 s | 3,46 s | 13,88 s | 1,25 s | 19,61 s |
| `full` | `distribution_coverage()` vektorisiert | 32,40 s | 0,74 s | 3,94 s | 13,82 s | 0,95 s | 12,72 s |

Der Backtest sinkt in dieser Vergleichsmessung auf `minimal` um ca. 19 %
(3,64 s → 2,95 s) und auf `full` um ca. 35 % (19,61 s → 12,72 s); der
Gesamtlauf um ca. 7 % bzw. 17 %. Direkt je
`distribution_coverage()`-Aufruf in den Realgrößen des Standard-Backtests
(15 Zellen × 5 Realisationen bzw. 700 Zellen × 2 Realisationen, Median über
50 bzw. 25 Wiederholungen) sinkt die Laufzeit von 26 ms auf 7 ms (ca. 3,7×)
bzw. von 79 ms auf 11 ms (ca. 7,2×), jeweils mit `identical()`-gleichem
Ergebnis. Die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*`
bleiben die Schritt-1-Basismessung.

### Kernschleifen-Optimierungen (Issue #55, Schritt 5)

`methode/Simulation.R` beschleunigt die lokale `sicr()`-Kopie in `sicr_batch()` an den
Profil-Hotspots aus Schritt 1, ohne Paket-Namespace oder Quelltext von `sicr` 1.1.1 zu
ändern und ohne RNG-Reihenfolge oder Rechenreihenfolge zu verändern:

- **`xl_cashflow()`** verarbeitet nur Zeilen mit nichtverschwindenden Zukunftszahlungen
  und schneidet abschließende Nullspalten ab (beide Teile sind im Ergebnis exakt null);
  die indizierte/XL-Rechnung läuft dadurch auf einer kleineren Teilmatrix. Die
  XL-Indextabelle für IBNR-Aufrufe (ohne `xl_indices_per_claim`) wird je Aufruf
  einmal erzeugt und für weitere IBNR-Realisierungen wiederverwendet.
- **`sample_next_year()`/`get_matrix_info()`** ersetzen die `ifelse()`-Abfragen durch
  einmal vorberechnete, exakt gleiche Lookup-Tabellen je `start_of_tail`,
  `number_of_reserve_classes` und `pools_as_matrix[[1]]`; `tail_factor()` bleibt
  unverändert aufgerufen, damit auch M5-Overrides (nichtlineare Tail-Formen) erhalten
  bleiben.
- **`sample_ibnr()`** ersetzt `Vectorize(non_vec_history)` durch direkte
  Matrixzuweisung, schneidet die Zukunftsspalten per Index statt Doppeltransponierung und
  berechnet die Indexfaktoren ohne doppelte `%in%`-Suche; die Zufallsziehungen
  (`sample_1()`) bleiben in Anzahl und Reihenfolge exakt gleich.

`tests/methode/test-Kernschleifen.R` prüft die Lookup-Tabellen gegen `get_matrix_info()`,
das optimierte `xl_cashflow()` per `expect_identical` auf `minimal`/`full` (inklusive
Nullzahlungen, einer aktiven Zeile, `xl_indices`-Cache sowie `history`/`total`) und
`sicr_batch()` gegen `sicr(n = 1)` mit exaktem RNG-Zustand, Wiederholung und ohne
Rückversicherung.

**Nachher-Werte (Schritt 5)** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
Aufwärmlauf, je fünf Läufe, Median; maschinen- und laufzeitabhängig):

- Direkte Kernschleife `sicr_batch(full, n = 20, seeds 12345..12364)` gegen
  `origin/main` `d8c989a`: **4,373 s → 3,427 s (−21,6 %)**; im `Rprof()`-Profil
  (gleiche 20 Realisationen) sinkt `xl_cashflow()` von 1,21 s auf 0,38 s,
  `sample_next_year()` inklusive `get_matrix_info()` von 0,38 s auf 0,25 s und
  `sample_ibnr()` von 0,23 s auf 0,20 s.
- Standardlauf `sicr_benchmark_lauf()` (Standardkonfiguration, Seed 12345, je Datensatz
  drei Läufe, Median gegen `d8c989a`): `minimal` 6,52 s → 6,38 s, `full`
  29,08 s → 29,33 s (der Standardlauf ist nach den Schritten 2–4 stark von Setup und
  übrigen Komponenten geprägt, die Schritt-5-Differenz liegt hier in der
  Laufzeitschwankung; die Prozess-Komponente `full` sinkt von 0,66 s auf 0,57 s).
  Gegenüber der Schritt-1-Basismessung (13,70 s / 52,83 s) liegt der Standardlauf nach
  den Schritten 2–5 bei 6,38 s / 29,33 s (−53 % / −44 %).
- Die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die
  Schritt-1-Basismessung.

### Effizienzpfade C-V02/D-V01 (Issue #55, Schritt 6)

Die Profilprüfung nach den Schritten 1–5 auf `origin/main` `022fd91` zeigt, dass
`prepare_ibnr()` bzw. `ibnr_transform2dataframe()` weiterhin ein messbarer Setup-Hotspot ist:
im `Rprof()`-Profil (Standardkonfiguration, Seed 12345) entfallen auf
`ibnr_transform2dataframe()` 0,70 s von 6,60 s auf `minimal` (10,6 %) und 0,65 s von 27,77 s
auf `full` (2,3 %); gezählt werden 43 (`minimal`) bzw. 39 (`full`) `prepare_ibnr()`-Aufrufe
(ca. 0,66 s / 0,62 s). `generate_annuity_payments()` liegt mit 0,01 s (`minimal`) bzw. 0,11 s
(`full`, 0,4 %) auf demselben Setup-Pfad und wird mitgenommen.

`methode/Simulation.R` enthält daher lokale Methoden-Layer-Nachbauten ohne Änderung am
`sicr`-Namespace oder Quelltext von `sicr` 1.1.1:

- **`sicr_ibnr_transform2dataframe()` (C-V02)** ersetzt die dplyr/tidyr-Kette durch
  `expand.grid()` + `rep()` in base-R (gleiche Spalten, Typen, Reihenfolge und Attribute);
  **`sicr_prepare_ibnr()`** bildet den unveränderten `sicr::prepare_ibnr()`-Ablauf mit diesem
  Nachbau nach. Die direkten Aufrufe in `M1b.R`, `M2.R`, `M4.R` und `M6.R` nutzen ihn.
- **`sicr_generate_annuity_payments()` (D-V01)** baut die Rentenzahlungsmatrix ohne
  Zeilenschleife auf; für negative `cut_first`/`lasting` oder ungewöhnliche Eingaben fällt er
  wie der IBNR-Nachbau auf die Paketfunktion zurück.
- **`.sicr_kern_env()`** setzt `prepare_ibnr` und `generate_annuity_payments` in der lokalen
  `sicr_batch()`-Kopie nur dann, wenn der Aufrufer (M4-EB, gruppierte Pools, M6) keinen eigenen
  fachlichen Hook gesetzt hat; Custom-Hooks bleiben unverändert.

`tests/methode/test-Effizienz.R` prüft die Nachbauten per `expect_identical` gegen die
Paketfunktionen (Doku- und Randfälle, `minimal`/`full`, indexierte und künftige Renten,
Rückfallpfad) sowie die Einbindung in `sicr_batch()` inklusive Erhalt eines Custom-`prepare_ibnr`.

**Nachher-Werte (Schritt 6)** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
Aufwärmlauf, je drei Standardläufe, Median; maschinen- und laufzeitabhängig): `minimal`
6,97 s → 6,12 s, `full` 28,12 s → 28,05 s (die `full`-Gesamtdifferenz liegt in der
Laufzeitschwankung; der Profil-Hotspot sinkt dort von 0,65 s auf ca. 0,30 s). Im
`Rprof()`-Profil sinkt der `prepare_ibnr()`-Anteil auf `minimal` von 0,60 s auf 0,21 s
(0,17 s über die `sicr_batch()`-Aufrufstelle plus 0,04 s direkte Aufrufe) und auf `full` von
0,62 s auf 0,30 s; `ibnr_transform2dataframe()` fällt unter die Profil-Schwelle.
Direkt gemessen (Median mehrerer Serien mit `Sys.time()`): `ibnr_transform2dataframe()` auf
den realen gerundeten Matrizen 9,83 → 0,29 ms (`minimal`) bzw. 9,59 → 0,28 ms (`full`),
`prepare_ibnr()` 15,50 → 5,57 ms bzw. 16,63 → 6,81 ms, jeweils `identical = TRUE`.
`generate_annuity_payments()` gewinnt auf `full` 2,3 → 0,8 ms (bekannte Renten) bzw.
1,7 → 1,2 ms (künftige Renten); auf den winzigen `minimal`-Vektoren liegt der Nachbau im
Bereich der Messschwankung. Die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*`
bleiben unverändert die Schritt-1-Basismessung.

### Leichte Optimierungen (Issue #63, Schritt 1)

Die drei leichten Punkte aus Issue #63 sind ohne Änderung an `sicr` 1.1.1, paperkonformen
Defaults, Methodenregeln oder Ergebnis-CSVs umgesetzt:

- **Case-Cache-Schlüssel ohne gzip-Kompression:** `.m2_case_key()` in `M2.R` verwendet
  unkomprimierte `serialize()`-Bytes (Version 2L) statt `memCompress(..., "gzip")`; der
  Cache vergleicht die Bytes weiterhin exakt per `identical()`, also ohne
  Hash-Kollisionsrisiko. Alle wirksamen Eingaben und die Invalidierung über
  `sicr_case_cache_reset()` bleiben unverändert.
- **Validierung über gleiche Eingaben memoisiert:** `.sicr_memo_get()` in `Simulation.R`
  hält je Scope die tatsächlichen Argumente und das Ergebnis und vergleicht exakt per
  `identical()`. Ergebnisse mit Warnung werden nicht gespeichert und warnen bei jedem
  Aufruf erneut; Fehler werden nie gespeichert. Validierungsprädikate speichern nur
  erfolgreiche `TRUE`-Ergebnisse, sodass ungültige Eingaben weiter durch die Paketprüfung
  laufen und ihre Ausgabe/Fehlermeldung exakt wiederholen. `sicr_validate()` memoisiert
  erfolgreiche Basisprüfungen (`validate_base`), `sicr_prepare_data()` ist eine lokale
  Kopie von `sicr::prepare_data()` mit memoisierten `claims_data_ok()`, `indices_ok()` und
  `pool_of_annuities_ok()` (Aufrufer in `M2.R`, `M4.R`, `M5.R`), und die lokale
  `sicr_batch()`-Kopie nutzt memoisierte `active_annuities_ok()`, `pool_of_annuities_ok()`,
  `mortality_ok()`, `age_shift_ok()`, `exposure_ok()`, `indices_ok()` und
  `reinsurance_ok()`. Je Scope hält der Cache höchstens 64 Einträge; `.sicr_memo_reset()`
  und `.sicr_memo_stats()` dienen Tests/Diagnose.
- **Reine Setup-Helfer memoisiert:** `sicr_prepare_ibnr()` (auch direkte Aufrufer in
  `M1b.R`, `M2.R`, `M4.R`, `M6.R`), `pools2matrix()` und
  `generate_annuity_probabilities()` werden in der lokalen `sicr_batch()`-Kopie nur dann
  durch memoisierte Wrapper ersetzt, wenn der Aufrufer keine eigene fachliche Variante
  gesetzt hat (Custom-Hooks bleiben erhalten). `sicr_batch()` und direkte Aufrufer
  liefern bitgleiche Ergebnisse und RNG-Zustände; die versionierten CSVs bleiben
  unverändert.

`tests/methode/test-Memo.R` prüft in fünf Blöcken (70 Erwartungen): unkomprimierte
Case-Schlüssel per `expect_identical` gegen `serialize(..., version = 2L)` samt Cache-Treffern
und Invalidierung; memoisierte erfolgreiche Validierung, identische Fehlerausgabe und
Nicht-Speicherung ungültiger Eingaben; Gleichheit von `sicr_prepare_data()` mit
`sicr::prepare_data()` auf gültigen und ungültigen Eingaben; Gleichheit der memoisierten
Setup-Helfer mit den Paketfunktionen je exakter Eingabe, Nicht-Speicherung von Fehlern und
warnenden Ergebnissen samt identischer Warnungen; sowie die Nutzung der Wrapper in
`sicr_batch()` mit Erhalt von Custom-Hooks.

**Messung vorher/nachher** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
Aufwärmlauf, je drei Standardläufe mit `sicr_benchmark_lauf()`, Seed 12345, Median; der
Memo-Cache wird vor jedem gemessenen Lauf zurückgesetzt, damit nicht der Aufwärmlauf die
Messung speist; absolute Zeiten sind maschinen- und laufzeitabhängig):

| Datensatz | Stand | Laufzeit gesamt | Prozess | Bootstrap | Szenarien | Diagnose | Backtest |
|---|---|---:|---:|---:|---:|---:|---:|
| `minimal` | `origin/main` (`66c84d3`) | 5,911 s | 0,163 s | 1,176 s | 1,781 s | 0,443 s | 2,278 s |
| `minimal` | Branch (#64) | 5,673 s | 0,159 s | 1,132 s | 1,605 s | 0,431 s | 2,217 s |
| `full` | `origin/main` (`66c84d3`) | 27,957 s | 0,527 s | 3,377 s | 11,867 s | 0,921 s | 10,821 s |
| `full` | Branch (#64) | 22,456 s | 0,500 s | 3,109 s | 9,166 s | 0,801 s | 8,949 s |

Der Standardlauf sinkt damit auf `minimal` um ca. 4,0 % (5,911 → 5,673 s) und auf `full` um
ca. 19,7 % (27,957 → 22,456 s). Die isolierten Beiträge der drei Punkte (jeweils nur dieser
Punkt auf `origin/main` `66c84d3`, je zwei Läufe, Median, gleicher Reset) überlappen sich und
sind nicht addierbar: Case-Key `minimal` 5,843 s (−1,1 %) / `full` 25,756 s (−7,9 %),
Validierungs-Memo `minimal` 5,625 s (−4,8 %) / `full` 26,291 s (−6,0 %), Setup-Memo
`minimal` 5,762 s (−2,5 %) / `full` 24,251 s (−13,3 %). Der Case-Key allein liegt auf
`minimal` im Bereich der Laufzeitschwankung, auf `full` klar darüber; alle drei Punkte
bleiben wegen der bitgleichen Ergebnisse und des klaren `full`-Gewinns im PR enthalten.
Die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die
Schritt-1-Basismessung. Zum Stand von Schritt 1 blieben die übrigen mittleren und hohen Punkte
aus Issue #63 nächste Schritte; die gezielten `prepare_data()`/`generate_pools()`-Hotspots
folgten mit Schritt 3, die Kernschleife mit Schritt 4, Setup-Sharing mit Schritt 5, die
2D-Matrizen/Ausgabeallokation mit Schritt 6, der XL-Umbau mit Schritt 7, die vollständige
Base-R-Neufassung der übrigen `prepare_data()`-Schritte mit Schritt 8, die leichten
Paket-Helfer samt `pools2matrix()`-Restposten mit Schritt 9, der Body-/Formals-Template-Cache
für eigene `sicr_batch()`-Hüllen mit Schritt 10, dem `sicr_series()`-Setup-Sharing in den
Skriptpfaden mit Schritt 11, der Kernschleifen-/Profilrest-Schärfung mit Schritt 12 und der
Szenario-/Backtest-Kontext-Architektur mit Schritt 13 und den profilgetriebenen
Setup-/`prepare_data()`-Restpfaden mit Schritt 14 und dem gemeinsamen `sicr()`-Setup-Kontext
mit Schritt 15; Abschluss-Simulation, Legacy-`sicr`-1.1.1-Vergleich und Gesamtbilanz folgten
als Abschluss-Deliverable (siehe [Abschlussbilanz und Legacy-Vergleich](#abschlussbilanz-und-legacy-vergleich-issue-63-abschluss)).

### Bootstrap-Vorbereitung (Issue #63, Schritt 2)

Der mittlere Punkt **Bootstrap-Vorbereitung optimieren** ist ohne Änderung an `sicr` 1.1.1,
paperkonformen Defaults, Methodenregeln oder Ergebnis-CSVs umgesetzt:

- **Invariante Basis einmal vorbereiten:** `.m1b_bootstrap_plan()` trennt die Prüfung und
  Zerlegung der Bootstrap-Basis (Claim- und Rentenzeilen je `Claim_id`) von der Ziehung je
  Seed; `.m1b_bootstrap_draw()` zieht je Replikat nur noch die Einheiten und baut die
  `Claim_id`-Zuordnung aus demselben Plan. `bootstrap_claims()` und `sicr_bootstrap()`
  bleiben in Signatur, Rückgabe und RNG-Verhalten unverändert. `.m2_scenario_prepare()` teilt
  den Validierungs-/Cache-Pfad mit `sicr_scenario_build()`; `sicr_uncertainty_report()` reicht
  den bereits gebauten Basisfall an den Bootstrap durch.
- **Replikat-Setup bündeln:** Der Fast-Pfad in `.m1b_bootstrap_config()` baut die
  vorbereiteten Claim-Blöcke der Basis einmal auf und setzt jede Replikation in Base R aus den
  gezogenen Blöcken zusammen (neue `Claim_id`, `order(..., method = "radix")` wie
  `dplyr::arrange()`, danach unverändert `attach_future_annuities()`, `generate_pools()`,
  Claims-Liste und Historie). Damit entfallen `prepare_data()`/`claims_data_ok()` und die
  erneute Zerlegung je Replikat.
- **Konservativer Fallback:** Bei Warnungen (z. B. mehr als fünf neue Renten je Schaden und
  Kalenderjahr), leerem verlängertem Datensatz oder wenn in einer Replikation ein
  Basis-Kalenderjahr fehlt (mögliche Verschiebung der `reduce_data()`-Schwelle), greift je
  Replikat der bisherige `sicr_scenario_build()`-Pfad mit unverändertem Warn-/Fehlerverhalten.
  Die gezogenen Schäden, bekannten Schäden, Pools, Historien, IBNR-Listen und alle
  Ergebnis-/RNG-Zustände sind bitgleich.

`tests/methode/test-Bootstrap-Vorbereitung.R` prüft in vier Blöcken (36 Erwartungen) den
aktiven Fast-Pfad per `expect_identical` gegen den frischen Aufbau auf `minimal` und `full`
(inklusive `Claim_id`-Sortierung mit mehrstelligen Ziehungsnummern), Plan/Draw und
`calendar_year`-Einheit samt Zufallsseed, die Fallback-Fälle (Warnung mit genau einer Warnung
je Replikat, leeres `extended`, fehlendes Kalenderjahr) sowie die bitgleiche
`sicr_bootstrap()`-Ausgabe gegen den bisherigen Pfad.

**Messung vorher/nachher** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
Aufwärmlauf, je drei Standardläufe mit `sicr_benchmark_lauf()`, Seed 12345, Median; der
Memo-Cache wird vor jedem gemessenen Lauf zurückgesetzt; absolute Zeiten sind maschinen- und
laufzeitabhängig):

| Datensatz | Stand | Laufzeit gesamt | Prozess | Bootstrap | Szenarien | Diagnose | Backtest |
|---|---|---:|---:|---:|---:|---:|---:|
| `minimal` | `origin/main` (`d1a9603`) | 5,519 s | 0,183 s | 1,143 s | 1,565 s | 0,417 s | 2,165 s |
| `minimal` | Branch (#65) | 5,017 s | 0,152 s | 0,713 s | 1,643 s | 0,417 s | 2,104 s |
| `full` | `origin/main` (`d1a9603`) | 23,301 s | 0,435 s | 2,913 s | 9,787 s | 0,803 s | 9,275 s |
| `full` | Branch (#65) | 21,980 s | 0,542 s | 2,000 s | 9,603 s | 0,791 s | 9,087 s |

Der Standardlauf sinkt damit auf `minimal` um ca. 9,1 % (5,519 → 5,017 s) und auf `full` um
ca. 5,7 % (23,301 → 21,980 s); die Bootstrap-Komponente sinkt auf `minimal` um ca. 37,6 %
(1,143 → 0,713 s) und auf `full` um ca. 31,3 % (2,913 → 2,000 s). Die übrigen Komponenten
liegen im Laufzeitrauschen. Die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*`
bleiben unverändert die Schritt-1-Basismessung.

### Gezielte Hotspots (Issue #63, Schritt 3)

Der mittlere Punkt **Gezielte `prepare_data()`/`generate_pools()`-Hotspots** ist ohne Änderung
an `sicr` 1.1.1, paperkonformen Defaults, Methodenregeln oder Ergebnis-CSVs umgesetzt:

- **Profil auf `origin/main` `6f00737`:** Im `full`-Profil (Rprof 0,01 s, 27,57 s) lagen
  `sicr::generate_pools()` bei 2,27 s (8,3 %), `%in%` bei 2,17 s total / 1,96 s self (7,9 % /
  7,1 %) und `add_missing_years()` bei 0,62 s (2,3 %). `duplicated.data.frame()` ist nach
  PR #64/#65 nur noch 0,21 s (0,7 %) groß und liegt ausschließlich in der
  Abschlussvalidierung (`sicr::claims_data_ok()` über `.v_base_checks`/`sicr_validate()`),
  nicht in `prepare_data()`/`generate_pools()`; dieser Punkt wird mit der Messung bewusst
  ausgelassen.
- **`add_missing_years()`:** `sicr_add_missing_years()` in `Simulation.R` bildet die
  eindeutigen `(Claim_id, Origin_year)`-Paare und Join-Schlüssel über exakte
  Integer-Schlüssel, erzeugt die Kalenderjahre vektorisiert mit `sequence()` und ersetzt
  NA-Zahlungen weiter durch 0. Die lokale `sicr_prepare_data()`-Kopie bindet den Wrapper als
  `add_missing_years` ein. Spalten, Typen (inklusive `Calendar_year` als `double`),
  Reihenfolge, NA-Behandlung und Attribute bleiben identisch; bei abweichenden
  Spalten/Typen/Attributen, doppelten Schlüsseln oder ungültigen Jahren greift
  `sicr::add_missing_years()`.
- **`generate_pools()`:** `sicr_generate_pools()` in `Simulation.R` gruppiert Pretail-Zeilen
  einmalig über exakte Integer-Schlüssel und schneidet die Spalten einmal statt je Zelle zu;
  Tail-Zellen nutzen eine einmalige Jahres-/Entwicklungsmaske. Dummy-Zeilen, `pmax`/`pmin`,
  Tail-Faktor, Spaltenauswahl, Zeilenreihenfolge und Attribute entsprechen
  `sicr::generate_pools()`. Der Wrapper wird in `.m2_scenario_context()` (`M2.R`), im
  Bootstrap-Fast-Pfad in `M1b.R` und für lineare Nachlaufformen in `M5.R` verwendet;
  nichtlineare `M5`-Nachlaufformen mit eigenem `tail_factor` und ungewöhnliche Eingaben
  bleiben auf dem Paketpfad.

`tests/methode/test-Hotspots.R` prüft in drei Blöcken (18 Erwartungen im Quelltext) die
Gleichheit beider Wrapper mit den Paketfunktionen auf `minimal`/`full`, unsortierten,
NA-behafteten, leeren, doppelten und Zusatzspalten-Eingaben (inklusive mehrerer
`Origin_year`-Werte je `Claim_id` und dplyr-Attributreihenfolge), Ausreißer-/Jahres-/Tail-
Varianten, leerem `extended` samt Dummy-Zellen und Rückfallfällen sowie die Einbindung in
`sicr_prepare_data()` und den Wrapper-Aufruf in `sicr_scenario_build()`.

**Messung vorher/nachher** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
Aufwärmlauf, je drei Standardläufe mit `sicr_benchmark_lauf()`, Seed 12345, Median; der
Memo-Cache wird vor jedem gemessenen Lauf zurückgesetzt; absolute Zeiten sind maschinen- und
laufzeitabhängig):

| Datensatz | Stand | Laufzeit gesamt | Prozess | Bootstrap | Szenarien | Diagnose | Backtest |
|---|---|---:|---:|---:|---:|---:|---:|
| `minimal` | `origin/main` (`6f00737`) | 5,166 s | 0,153 s | 0,725 s | 1,650 s | 0,422 s | 2,134 s |
| `minimal` | Branch (#66) | 5,217 s | 0,253 s | 0,695 s | 1,526 s | 0,421 s | 2,081 s |
| `full` | `origin/main` (`6f00737`) | 21,518 s | 0,531 s | 1,986 s | 9,206 s | 0,879 s | 8,906 s |
| `full` | Branch (#66) | 18,973 s | 0,474 s | 1,677 s | 7,713 s | 0,666 s | 8,378 s |

Der `full`-Standardlauf sinkt damit um ca. **11,8 %** (21,518 → 18,973 s). Auf `minimal` liegt
der Lauf in der Laufzeitschwankung (ein Ausreißer 6,224 s); eine abwechselnde Paar-Messung mit
je fünf Läufen ergab 5,253 → 5,153 s (−1,9 %). Isolierte Mikro-Messung auf `full` (15 bzw. 8
Wiederholungen nach Aufwärmlauf): `add_missing_years()` 0,0405 → 0,0141 s je Aufruf (−65 %),
`generate_pools()` 0,1297 → 0,0169 s je Aufruf (−87 %). Das Nachher-Profil zeigt
`sicr_generate_pools()` bei 0,60 s (2,4 %) statt 2,27 s (8,2 %) und `%in%` bei 0,62 s total /
0,47 s self statt 2,17 s / 1,96 s. Die versionierten CSVs
`ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die Schritt-1-Basismessung.

Die Kernschleife folgte mit Schritt 4, Setup-Sharing über Szenario-/Backtest-Aufrufe mit
Schritt 5, die 2D-Matrix-Ablösung der 12-/15-Ebenen-Arrays mit Schritt 6, der XL-Umbau mit
Schritt 7, die vollständige Base-R-Neufassung der übrigen `prepare_data()`-Schritte mit
Schritt 8, die leichten Paket-Helfer samt `pools2matrix()`-Restposten mit Schritt 9, der
Body-/Formals-Template-Cache für eigene `sicr_batch()`-Hüllen mit Schritt 10, dem
`sicr_series()`-Setup-Sharing in den Skriptpfaden mit Schritt 11 und der
Kernschleifen-/Profilrest-Schärfung mit Schritt 12, der Szenario-/Backtest-Kontext-
Architektur mit Schritt 13, den profilgetriebenen Setup-/`prepare_data()`-Restpfaden
mit Schritt 14 und dem gemeinsamen `sicr()`-Setup-Kontext mit Schritt 15; Abschluss-Simulation,
Legacy-`sicr`-1.1.1-Vergleich und Gesamtbilanz folgten als Abschluss-Deliverable (siehe
[Abschlussbilanz und Legacy-Vergleich](#abschlussbilanz-und-legacy-vergleich-issue-63-abschluss)).

### Kernschleifen weiter schärfen (Issue #63, Schritt 4)

Der mittlere Punkt **Kernschleife weiter schärfen** samt den passenden Ergänzungen aus dem
aktuar3-Audit (3D-Ausgabeallokation, begrenzter Future-Renten-Scan, XL-/Index-Handling und
`sample_ibnr()`-Feinschliff) ist ohne Änderung an `sicr` 1.1.1, paperkonformen Defaults,
Methodenregeln oder Ergebnis-CSVs umgesetzt:

- **`xl_cashflow()` / `inc2cum()` / `cum2inc()`:** `.sicr_kern_inc2cum_fast()` führt die
  zeilenweise `cumsum()`-Reihenfolge wie `sicr:::inc2cum()` aus (Typ- und Dimnamen erhalten);
  aktive Zeilen und die letzte nichtverschwindende Zukunftsspalte werden in einem Durchgang
  über die linearen Nichtnull-Indizes bestimmt. Die XL-Zukunftswerte entstehen direkt als
  Spaltendifferenz der Spalten `h_count..h_count+k`; die XL-Indextabelle bleibt je
  IBNR-Aufruf gecacht. Eigene `inc2cum`/`cum2inc`-Hooks im Elternscope bleiben wie vor
  Schritt 4 wirksam; der Schnellpfad läuft nur, wenn beide `identical` zu den
  Namensraumfunktionen sind. Sonderformen (`output = "history"`/`"total"`, fehlende
  Matrizen, `NA`-Werte) fallen unverändert auf `sicr::xl_cashflow()` zurück.
- **`sample_next_year()`:** schnelle Bereichsprüfungen, vorberechnete Lookup-Tabellen und ein
  gecachter Standard-Tail-Faktor je Entwicklungsjahr. Der Cache invalidisiert auf
  `lengths`/`start_of_tail`/`number_of_reserve_classes`/`end_of_tail`/`tail_factor`; eigene
  `tail_factor`-Overrides, `NA`/ungültige Klassen oder Entwicklungsjahre, ungültiges
  `end_of_tail` und ein `end_of_tail < start_of_tail` bleiben auf dem konservativen
  Slow-Pfad. `runif()`-Anzahl und -Reihenfolge bleiben je Zeile unverändert.
- **`sample_ibnr()`:** gecachte, aus `ibnr_list` abgeleitete Metadaten (Zeilennamen,
  Spaltennamen, Verschiebungen, Leading-Zero-Basis, Claims-Liste) mit Invalidierung bei
  wechselnder IBNR-Liste, geänderten Jahresgrenzen/Spaltenzahlen; direkte
  Kalenderjahr-Faktortabelle bei regulären, lückenlosen `indices`; vektorisierte Nullmaske
  der führenden Spalten mit Fallback auf den bisherigen Schleifenpfad. Fehlermeldungen bei
  fehlenden Kalenderjahren bleiben identisch, fehlende/ungültige Shifts laufen wie bisher;
  M6 wechselt die IBNR-Liste je Realisation und invalidiert den Cache.
- **Lokale `sicr_batch()`-Kopie (Audit-Ergänzungen):** Der Future-Renten-Scan läuft nur über
  `seq_len(end_of_tail)` statt über alle 250 Jahre, die ungenutzte
  `array <- rbind(known_claims_realisation[, , 9])`-Kopie entfällt, die
  Index-Faktor-Ratio wird je benötigter Spalte vorab berechnet und der
  Tailfaktor je positivem Ereignis aus dem einmalig berechneten Nenner
  `end_of_tail - start_of_tail + 1` bestimmt; die
  `roll_out_annuity()`-Ziehungen bleiben einzeln in exakt derselben RNG-Reihenfolge.
  M5-Overrides (`tail_factor`/`annuity_tail_factor`) bleiben auf dem dynamischen Pfad, und
  der `include_future_annuities`-Zweig bleibt wie im Paket bedingt. Die Ausgabe allokiert
  bei `detailed_export = FALSE` nur noch die tatsächlich zurückgegebenen 7 Ebenen (15 bei
  `TRUE`) ohne abschließende Slice-Kopie.

`tests/methode/test-Kernschleifen.R` prüft in acht Blöcken (45 Erwartungen im Quelltext)
zusätzlich den Schnellpfad von `inc2cum()`/`xl_cashflow()` auf Streufällen, den
Tailfaktor-Cache samt Overrides und `end_of_tail`-Invalidierung, die
`sample_ibnr()`-Cache-Invalidierung bei wechselnder IBNR-Liste, geänderten `indices` und
fehlenden Kalenderjahren sowie Future-Renten-Scan/7-Ebenen-Ausgabe (`detailed_export`
`TRUE`/`FALSE`) und deaktivierte Renten bzw. deaktivierten Future-Rentenpool auf
`minimal`/`full`.

**Messung vorher/nachher** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `a43bdb2` gegen Branch; absolute Zeiten sind maschinen- und
laufzeitabhängig):

- Direkte Kernschleife `sicr_batch(full, n = 20, seeds 12345..12364)` in drei
  abwechselnden Paar-Runden: Median 4,220 s → 3,819 s (−9,5 %); alle drei Branch-Läufe
  (3,819/3,697/4,029 s) waren schneller als alle drei Basis-Läufe (4,198/4,220/4,901 s).
- Isolierte Mikromessung (je fünf abwechselnde Wiederholungen, Median je Aufruf):
  `xl_cashflow()` 15,55 → 9,95 ms (−36,0 %), `sample_next_year()` 0,191 → 0,174 ms
  (−8,9 %), `sample_ibnr()` 7,57 → 7,29 ms (−3,7 %).
- Die Wanduhrzeiten des vollen Standardlaufs streuten auf dem geteilten Host wegen
  Fremdlast stark (Basis `full` 19,7–28,5 s, Branch 17,7–43,9 s); die belastbaren
  Kernschleifen- und Mikrowerte stehen daher oben. Die versionierten CSVs
  `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die Schritt-1-Basismessung.

### Setup-Sharing über Szenario-/Backtest-Aufrufe (Issue #63, Schritt 5)

Der mittlere Punkt **Vorbereiteten Simulationskontext über Szenario-/Backtest-Aufrufe
teilen** samt den zugehörigen Ergänzungen aus dem aktuar3-Audit ist ohne Änderung an
`sicr` 1.1.1, paperkonformen Defaults, Methodenregeln oder Ergebnis-CSVs umgesetzt:

- **`generate_annuity_probabilities()` tiefer vektorisiert:**
  `sicr_generate_annuity_probabilities()` in `Simulation.R` bildet `f_age_shift()` über
  `match()` auf `(Gender, Birth_year)` ab und baut je Geschlecht die benötigten
  Überlebensreihen einmal aus der (ggf. um `min_age` erweiterten) Mortalitätstabelle auf,
  statt je Annuität `Gender == ... & Age %in% ...` zu filtern und `cumprod()` neu zu
  rechnen. Grenzwarnungen (untere/obere `Birth_year`-Grenze in Zeilenreihenfolge), Texte,
  `min_age`-Erweiterung und Ergebnisse bleiben exakt wie im Paket; zusätzliche Spalten in
  `annuities` werden vom Schnellpfad akzeptiert. `NA`/`Inf`, unbekannte Geschlechter,
  nicht-ganzzahlige Alter, doppelte Schlüssel, fehlende oder umbenannte Pflichtspalten,
  abweichende Spaltenlisten in `mortality`/`age_shift`, unpassende Typen/Attribute und
  leere Eingaben fallen auf `sicr::generate_annuity_probabilities()` zurück. Der bestehende
  Memo-Wrapper aus Schritt 1 ruft auf einem Cache-Miss diesen schnellen Pfad auf.
- **`generate_history_per_claim()` über Integer-Codes:** `sicr_generate_history_per_claim()`
  filtert `Origin_year`, kodiert `Claim_id` und `Calendar_year` als lineare Indizes und
  summiert doppelte Schaden-/Jahreskombinationen per `rowsum()`, statt je Aufruf `xtabs()`
  über ein Formel-`model.frame` zu bauen; Ergebnis, `dim`/`dimnames`, fehlendes
  `call`-Attribut nach dem Subset und die Klasse bleiben identisch (die Paketklasse
  nach `[.table` ist versionsabhängig: `"table"` in R 4.4, `c("xtabs", "table")` in
  R 4.6; der Schnellpfad übernimmt die lokale Dispatching-Ausgabe einmalig).
  Zusätzliche Spalten werden vom Schnellpfad akzeptiert; fehlende Kalenderjahre
  (bisheriger `merge()`-Pfad), `NA`-Werte, Einzel-/Leerzeilen, nicht-character `Claim_id`
  oder unpassende Typen/Attribute fallen auf das Paket zurück. Eingebunden in die
  Fallvorbereitung in `M1b.R`, `M2.R` und `M5.R`.
- **Annuitäten- und XL-Setup über wirksame Felder geteilt:** In der lokalen
  `sicr_batch()`-Kopie werden `generate_annuity_payments()` und
  `generate_xl_indices_per_claim()` nur bei unveränderten Paketfunktionen durch
  Memo-Wrapper ersetzt (Custom-Hooks bleiben erhalten). Die Schlüssel enthalten nur die
  tatsächlich wirksamen Argumente: Zahlungen `(annuities, last_orig_year, indices,
  future_annuities)`, XL-Indizes `(claims_list, reinsurance, indices, first_orig_year,
  last_orig_year)`; `age_shift`/`mortality` invalidieren nur die Annuitäten-
  wahrscheinlichkeiten, `exposure` nur `prepare_ibnr()`, und `active_annuities`/`reinsurance`
  nur die Helfer, die sie lesen. Die XL-Indizes sind auf 16 Cache-Einträge begrenzt, die
  übrigen Scopes auf 64. Zusätzlich wird die unveränderte Standardfunktion `sicr::sicr` in
  `.sicr_batch_function()` einmal als gebatchte Hülle aufgebaut und über Szenario-/
  Backtest-Aufrufe wiederverwendet; eigene `sim_fun`-Varianten oder Hooks bauen weiterhin
  eine eigene Hülle.
- **`prepare_ibnr()`-Innenschleifen nach Profil nicht angefasst:** Im aktuellen Profil nach
  den Schritten 1–4 entfallen auf `prepare_ibnr()` bzw.
  `get_additive_ibnr_model()`/`round_expected_ibnr_numbers()`/`generate_ibnr_pools()` nur
  noch rund 0,09 s (0,37 %) im `full`-Standardlauf; der Restbedarf rechtfertigt keinen
  Ersatz der sequenziellen Rundungslogik, daher bleiben diese Paketfunktionen unverändert.

`tests/methode/test-Setup-Sharing.R` prüft in fünf Blöcken (57 Erwartungen im Quelltext)
die Gleichheit beider lokaler Nachbauten mit den Paketfunktionen per `expect_identical`
(`minimal`/`full`, aktive und künftige Renten, alle Historien-Spalten), Randfälle und
Warnungstexte/-reihenfolge (Grenzen, `min_age`-Erweiterung, `NA`/Unbekanntes/Duplikate/
leere Daten), die tatsächliche Nutzung der Schnellpfade und die Memo-Treffer bzw.
wirksamen Schlüssel über Szenario-Aufrufe, die Wiederverwendung der Standard-
`sicr_batch()`-Hülle samt Bitgleichheit zu `sicr(n = 1)` sowie den Erhalt eigener Hooks.

**Messung vorher/nachher** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `892220d` gegen Branch; Aufwärmlauf, Median aus drei Läufen mit
`sicr_benchmark_lauf()`, Memo-Reset vor jedem Lauf; absolute Zeiten sind maschinen- und
laufzeitabhängig):

- **Standardlauf:** `minimal` 5,458 s → 4,956 s (−9,2 %; Basis 4,941/5,458/5,603 s,
  Branch 4,956/4,880/5,056 s); `full` 22,512 s → 16,889 s (−25,0 %; Basis
  18,695/22,512/26,714 s, Branch 18,787/15,724/16,889 s). Der geteilte Host streute
  während der Messung stark; die Komponenten- und die folgenden isolierten Werte sind
  deshalb die belastbareren Belege.
- **Rprof-Einzelprofil `full`:** gesamt 24,52 s → 23,88 s (−2,6 %); `sicr_batch()`
  13,88 s (56,61 %) → 12,92 s (54,10 %); `sicr::generate_history_per_claim()` 0,63 s
  (2,57 %) → `sicr_generate_history_per_claim()` 0,18 s (0,75 %);
  `generate_annuity_payments()` 0,20 s → 0,08 s; `generate_xl_indices_per_claim()`
  0,12 s → 0,06 s; `prepare_ibnr()` 0,09 s → 0,10 s (unverändert).
- **Aufrufzählung im Standardlauf (`measure_setup.R`):** Paketaufrufe
  `generate_history_per_claim()` 15/13 (`minimal`/`full`) → 2/0,
  `generate_annuity_probabilities()` 20/17 → 0/1,
  `generate_xl_indices_per_claim()` 51/68 → 18/25; die Memo-Scopes verzeichnen
  `generate_annuity_payments` 51/50, `generate_annuity_probabilities` 52/51 und
  `generate_xl_indices_per_claim` 21/21 Treffer.
- **Szenario-Mikromessung** (drei alternierende Paar-Runden, je eine frische Sitzung,
  vier Nachlaufformen über gemeinsamem Case-Cache auf `minimal`, Median aus je drei
  Durchläufen): Basis 0,284/0,280/0,292 s, Branch 0,275/0,288/0,270 s (gepoolter Median
  0,284 s → 0,279 s, −1,8 %; in zwei von drei Paar-Runden schneller).
- **Isolierte Mikromessung** (Median je Aufruf, drei Blöcke): `full`
  `generate_history_per_claim()` 41,55 ms → 8,25 ms (−80,1 %), `full`
  `generate_annuity_probabilities()` 11,47 ms → 3,18 ms (−72,3 %), `minimal`
  `generate_annuity_probabilities()` 0,730 ms → 0,493 ms (−32,5 %);
  `prepare_ibnr()` direkt (Cache-Miss, `minimal`) 15,12 ms.

### 2D-Matrizen und Ausgabeallokation in der Kernschleife (Issue #63, Schritt 6)

Der verbliebene Kernschleifen-Auditpunkt aus Abschnitt 1 des aktuar3-Audits (P1.6/P1.3/P1.2)
ist ohne Änderung an `sicr` 1.1.1, paperkonformen Defaults, Methodenregeln oder Ergebnis-CSVs
umgesetzt:

- **2D-Matrizen statt 12-/15-Ebenen-Arrays:** Die lokale `sicr_batch()`-Kopie baut die
  Realisation über 2D-Arbeitsmatrizen für Zahlungen, aktive/zukünftige Renten und Brutto statt
  über `known_claims_realisation`/`known_claims_array`/`start_array`; die Metadaten-Ebenen
  (Reserveklasse, Entwicklungsjahr, Future-Renten-Indizes, Zufallsindex) werden nur bei
  `detailed_export = TRUE` mitgeführt, bei `FALSE` entfallen sie aus der Akkumulation und
  Ausgabe. Die Bruttosumme wird direkt als lokale 2D-Matrix aus Schadenzahlungen, aktiven und
  künftigen Renten gebildet und für XL, IBNR, `sum()` sowie die Ausgabe wiederverwendet; das
  Ausgabe-Array allokiert weiterhin nur die tatsächlich zurückgegebenen 7 bzw. 15 Ebenen
  (keine 15-Ebenen-Allokation mit anschließendem Slicing). Die erste Realisation übernimmt die
  Matrizen ohne zusätzliche Nullsumme, die Division durch `n` entfällt beim gebatchten `n = 1`;
  die Additionsreihenfolge über mehrere Realisierungen bleibt für `n > 1` unverändert.
- **Geblockte Future-Renten-Indizes:** Die fünf Index-Layer liegen in einer 2D-Matrix mit fünf
  Spaltenblöcken zu je `seq_len(end_of_tail)` Spalten; `.sicr_kern_future_annuities()` scannt
  linear in exakt der früheren 3D-Reihenfolge (Zeile, Jahr, Layer), die
  `roll_out_annuity()`-Ziehungen bleiben einzeln in unveränderter RNG-Reihenfolge. Der
  Transition-Faktor des Jahresblocks (`tail(indices$Transition_factor, 250)`) wird einmal je
  Seed vorbereitet (P3); für `gross_results`/`reinsurance_results` ist beim `n = 1`-Batch keine
  messbare P3-Änderung offen (je eine Anhängeoperation, im Profil nicht messbar).
- **`sample_ibnr()`-Scan:** Die Faktor-Korrektur verwendet lineare Nichtnull-Indizes statt
  `which(..., arr.ind = TRUE)` (gleiche Zellreihenfolge, gleiche Fehlermeldungen), und
  `future_contig`/`leading_zeros_ok`/die Leading-Zero-Maske werden in den Metadaten-Cache
  vorbereitet; die `sample_1()`-Ziehungen und die Rückgabe bleiben unverändert. Der in
  Schritt 6 noch offene größere XL-Umbau ist mit Schritt 7 umgesetzt (siehe unten); die
  bestehende `xl_cashflow()`-Optimierung aus Schritt 4 bleibt erhalten.

`tests/methode/test-Kernschleifen.R` prüft in acht Blöcken (49 Erwartungen im Quelltext) die
bisherigen Kernschleifen-Pfade und zusätzlich, dass die gebaute Hülle keine 12-Ebenen-Arrays
mehr enthält; die Cache-/Leading-Maske-Gleichheit von `sample_ibnr()` wird samt
`.Random.seed` geprüft. Neu `tests/methode/test-Kernschleifen-2D.R` prüft in zwei Blöcken
(7 Erwartungen im Quelltext) die bitgleiche `sicr_batch()`-Realisation per `identical()` und
den exakten RNG-Zustand für `minimal`/`full`, `detailed_export = TRUE/FALSE` sowie mit/ohne
IBNR (`prepare_ibnr`-Override mit leerer Liste) und mit/ohne Renten (`age_shift = NULL`),
inklusive Ebenenzahl 7/15, und die RNG-Exaktheit des `sample_ibnr()`-Scans mit
Leading-Maske.

**Messung vorher/nachher** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `3c71c03` gegen Branch; Aufwärmlauf, veröffentlichte/anonymisierte RDS-Referenzen
nicht im Repo; absolute Zeiten sind maschinen- und laufzeitabhängig):

- **Standardlauf** (`sicr_benchmark_lauf()`, drei alternierende Paar-Runden mit je einem Lauf):
  `full` Basis 16,769 s (16,684/17,801/16,769 s) → Branch 12,661 s
  (12,606/12,661/12,680 s), **−24,5 %**. `minimal` Basis 4,742 s
  (4,742/4,938/4,554 s) → Branch 4,881 s (5,136/4,858/4,881 s), im
  Laufzeitrauschen des geteilten Hosts; die Komponenten Prozess (0,162 → 0,140 s),
  Bootstrap (0,669 → 0,632 s) und Szenarien (1,401 → 1,330 s) sind auf `minimal`
  schneller, der Backtest-Anteil schwankte gegenläufig.
- **Direkte Kernschleife** `sicr_batch(full, n = 20, seeds 12345..12364)`, drei
  alternierende Paar-Runden mit Aufwärmlauf: Basis 3,425 s (3,425/3,311/3,494 s) →
  Branch 2,343 s (2,312/2,343/2,453 s), **−31,6 %**.
- **Rprof-Einzelprofil `full`:** gesamt 23,56 s → 19,52 s (−17,1 %);
  `<Anonymous>`-Selbstanteil 5,69 s → 1,83 s; `.sicr_kern_future_annuities()` 1,86 s
  (self 1,49 s) → 0,36 s (self 0,05 s); `array()` 0,80 s → 0,60 s; `+` 0,27 s → 0,08 s;
  `rbind()` 0,40 s → 0,17 s; `sample_ibnr()` 0,67 s (self 0,19 s) → 0,45 s (self 0,11 s);
  `tail()` 0,05 s → 0 s. `matrix()` steigt durch die mehreren 2D-Arbeitsmatrizen von
  0,39 s auf 0,55 s, bleibt aber deutlich unter dem eingesparten Array-/Scan-Aufwand.
  Die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die
  Schritt-1-Basismessung.

### XL-Umbau mit geteiltem Zustand und Referenz-Fallback (Issue #63, Schritt 7)

Der größere XL-Umbau aus aktuar3 PR #6 (P1.3/P1.6) ist als lokale Methoden-Layer-Implementierung
in `methode/Simulation.R` umgesetzt, ohne `sicr` 1.1.1, Namespace, Defaults oder Ergebnis-CSVs
zu ändern:

- **Geteilter Zustand (`sicr_batch()`):** `.sicr_batch_patch_prefix_xl()` bereitet den
  konstanten XL-Zustand (Historienindexierung, Priorität/Limit/Quotenfaktor) einmal je
  `sicr_batch()`-Aufruf über `.xl_prepare_state()` vor und injiziert ihn als `.xl_state` in den
  `xl_cashflow()`-Aufruf der Realisationsschleife. Die Realisationen teilen den Zustand, die
  Zukunftsrechnung bleibt je Seed und Zufallsziehung exakt; ein nicht zu den aktuellen Eingaben
  passender Zustand wird verworfen und neu vorbereitet. IBNR-Teilhistorien, die sich je
  Realisation ändern, bereiten ihren eigenen Zustand einmal je Aufruf vor.
- **Getrennte Historie/Zukunft:** `.xl_cashflow_internal()` verarbeitet nur Zeilen mit
  nichtverschwindenden Zukunftszahlungen und schneidet abschließende Nullspalten ab; die
  Historie steuert den Anschluss am Historienende, die Zukunft wird auf der aktiven
  Teilmatrix kumuliert und als Spaltendifferenz ausgegeben. `.xl_prepare_state()` prüft
  endliche Historien/Indizes, positive Indizes, Origin-Jahres-Zuordnung und die
  `0 * Inf`-Fälle aus Priorität/Limit einmalig; `.xl_cashflow_reference()` bleibt die
  unveränderte Paket-Referenzrechnung.
- **Exakte Ausgabe und Randfälle:** `future`, `history` und `total` liefern bitgleiche Werte
  und Dimnames wie `sicr::xl_cashflow()`, inklusive NULL-Spaltennamen (wie in aktuar3-Fix
  `3d87daf`: NULL bleibt NULL, sonst werden fehlende Namen mit `""` gefüllt) und des
  einzeiligen `cum2inc()`-Verhaltens, das ohne Zeilennamen den ersten Spaltennamen als
  Zeilennamen setzt. Einzeilige Historien sind im Schnellpfad enthalten, weil
  `sample_ibnr()` die XL-Rechnung mit einer Teilhistorie je Realisation aufruft. `NA`/`NaN`/
  `Inf`, nicht-positive Indizes, fehlende Origin-Jahres-Zuordnung, ungültiges `output`,
  abweichende Formen und eigene `inc2cum`/`cum2inc`-Hooks im Elternscope fallen exakt auf die
  Referenz-/Paketlogik zurück; `.sicr_kern_make_xl_cashflow()` behält den
  `xl_indices_per_claim`-Cache und die Paket-Fallback-Pfade bei.

`tests/methode/test-XL-Umbau.R` prüft in drei Blöcken (28 Erwartungen im Quelltext) die
bitgleiche `prepare_state()`/`.xl_cashflow_internal()`-Ausgabe für `future`/`history`/`total`
auf synthetischen Dimnamen-/Formfällen (inklusive NULL-Spaltennamen, Zeilen nur, `n = 1`,
`h = 1`, `f = 1`, Nullzahlungen, eine aktive Zeile und trailing-zero-Spalten) sowie
`minimal`/`full` (auch mit `indices` ohne `xl_indices_per_claim`), die einmalige
Zustandsvorbereitung und `.xl_state`-Injektion in der gebauten `sicr_batch()`-Hülle samt
Bitgleichheit/RNG-Zustand zu `sicr(n = 1)`, und die Referenz-Fallbacks, Sonderwerte, eigenen
Hooks, unpassenden Zustand und `NA`/`NaN`/`Inf`-Fälle. Die Can-fail-Mutanten (Scratch-Kopie)
führen zu Fehlern: NULL-Spaltennamen-Fix deaktiviert → FAIL 14; `n = 1`-Zeilennamen-Fix
deaktiviert → FAIL 7; Zustandsprüfung deaktiviert → FAIL 1; `.xl_state`-Injektion deaktiviert
→ FAIL 1.

**Messung vorher/nachher** (2026-12-17 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `c86f32c` gegen Branch; Aufwärmlauf, fünf alternierende Paar-Runden für direkte
XL-Aufrufe, vier für `sicr_batch()`; absolute Zeiten sind maschinen- und laufzeitabhängig):

- **Direkter XL-Aufruf** auf `full` (`n = 788`, `h = 35`, `f = 250`, Median über fünf
  alternierende Runden mit je 30/15/15 Wiederholungen): `future` 15,600 ms → 15,633 ms
  (+0,2 %, im Rauschen; PR #67 hatte den Zukunftspfad bereits auf aktive Zeilen/Spalten
  getrimmt); `history` 51,800 ms → 10,800 ms (**−79,2 %**); `total` 50,733 ms → 28,200 ms
  (**−44,4 %**). Mit geteiltem Zustand sinkt die `future`-Rechnung in der Kernschleife von
  13,700 ms auf 13,033 ms (**−4,9 %**).
- **Direkte Kernschleife** (`sicr_batch()` mit festen Seeds): `full` (`n = 40`, Seeds
  12345..12384) Median 2,6125 s → 2,4815 s (**−5,0 %**; der erste Basis-Lauf war ein
  Ausreißer, die drei übrigen Paare lagen bei −4,2 %/−1,1 %/−2,3 %); `minimal` (`n = 200`,
  Seeds 12345..12544) Median 1,5340 s → 1,5095 s (−1,6 %, im Laufzeitrauschen des geteilten
  Hosts). Die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert
  die Schritt-1-Basismessung.

### Vollständige Base-R-Neufassung von `prepare_data()` (Issue #63, Schritt 8)

Der hohe Punkt **vollständige Base-R-Neufassung von `prepare_data()`/`generate_pools()`** ist
für die noch dplyr-dominierten Schritte als lokale Methoden-Layer-Fassung in
`methode/Simulation.R` umgesetzt, ohne `sicr` 1.1.1, Namespace, Defaults, Methodenregeln oder
Ergebnis-CSVs zu ändern; `generate_pools()` und `add_missing_years()` waren bereits mit Schritt 3
lokal ersetzt und bleiben unverändert:

- **`sicr_reduce_data()`:** ersetzt `reduce_data()`; exakte radix-Sortierung wie
  `dplyr::arrange()` (C-Locale), Gruppen-Cumsummen über `Claim_id` (auch bei mehreren
  `Origin_year`-Werten je `Claim_id`), `pmax(0, ...)`-Incurred-Bildung und Mitgliedschaftsfilter
  in ursprünglicher Zeilenreihenfolge. `minimal_threshold` wird wie im Paket aus den ersten
  `Calendar_year`-Werten über `match()` gegen `indices` gebildet.
- **`sicr_add_columns()`:** ersetzt `add_columns()`; sortiert einmal per radix, bildet
  `Development_year`/`Payment_cal`/`Reserve`, kumuliert je `(Claim_id, Origin_year)` und bildet
  die `Entry_*`-Lags (globales `lag()` mit `Calendar_year == Origin_year -> 0`) exakt wie die
  dplyr-Pipeline, inklusive Spaltenreihenfolge und `data.frame`-Attributen.
- **`sicr_add_indexed_columns()`:** ersetzt `add_indexed_columns()`; sortiert einmal, bildet
  `index_factors` über `match()` gegen `indices$Calendar_year`, die indizierten Zahlungs- und
  Reservegrößen mit `ifelse(... == 0, 0, ... / index_factors)`, die `Ind_entry_*`-Lags und die
  Kumulierung je `Claim_id` (nicht je `Origin_year`) über eine exakte Gruppen-Cumsumme
  (`split`-Pfad für nicht zusammenhängende Gruppen); `index_year` wird wie im Paket aus
  `indices` angehängt.
- **`sicr_filter_large_claims()`:** ersetzt `filter_large_claims()`; bestimmt die
  Großschadens-IDs und `Large_since = min(Calendar_year)` je `Claim_id` ohne dplyr-Join, setzt
  Alt-Schäden (`Origin_year < first_orig_year`) auf
  `Origin_year + expected_year_of_growing_large - 1`, berechnet
  `Dev_year_of_growing_large`/`Dev_year_since_large` und sortiert per radix; `index_year` bleibt
  erhalten, `threshold` wird angehängt.
- **`sicr_add_classes()`:** ersetzt `add_classes()`; `findInterval()` direkt auf
  `Ind_entry_cl_reserve`/`Ind_cl_reserve`, Spalten- und Attributreihenfolge wie im Paket;
  `reserve_classes` wird angehängt.
- **`sicr_attach_future_annuities()`:** ersetzt `attach_future_annuities()`; nummeriert die
  Renten je `(Claim_id, Entering_year)` in Eingabereihenfolge, bildet die
  `New_annuity_1..5`-Indizes als `row_number()`-Werte (wie die dplyr-`mutate`-Schleife),
  summiert sie gruppiert und sortiert die Gruppen wie `group_by()` (C-Locale/aufsteigend),
  gibt die Warnung bei mehr als fünf Renten je Schaden/Kalenderjahr genau einmal mit
  identischem Text aus und joint per exakten Integer-Schlüsseln; die `New_annuity_*`-Spalten
  sind wie nach `left_join()` + `replace(is.na, 0)` double, `pool_of_annuities` wird als
  Attribut angehängt. Der Bootstrap-Schnellpfad in `M1b.R` nutzt denselben Wrapper.
- **Guards/Fallbacks:** Die Fast-Paths akzeptieren nur reguläre plain `data.frame`s mit
  automatischen kompakten Zeilennamen, erwarteten Spalten/Typen und allen sechs
  Kern-Attributreihenfolgen von `names`/`row.names`/`class` (plus erlaubte Zusatzattribute
  wie `index_year`, `threshold`, `reserve_classes`, die hinter den Kernattributen bleiben).
  Die Ausgabe erhält kompakte Zeilennamen und exakt dieselbe Attributreihenfolge wie das
  Paket: Weil dplyr/vctrs diese je nach Version, Verb und Eingabereihenfolge unterschiedlich
  bilden (vctrs 0.7.3 immer `names,row.names,class`; 0.7.4 bei einfachen
  `data.frame`-Ergebnissen `row.names,names,class`, bei `mutate`/`select` auf Tibbles
  `names,row.names,class`; dplyr 1.1.4/vctrs 0.6.5 erhalten bei `reduce_data`,
  `filter_large_claims`, `add_classes` und `attach_future_annuities` die Eingabereihenfolge,
  liefern bei `add_missing_years` `names,class,row.names` und normalisieren bei
  `add_columns`/`add_indexed_columns` auf `names,row.names,class`), wird die Reihenfolge je
  Verb und Eingabereihenfolge einmal an einer leichten, gültigen 1-Zeilen-Probe des
  tatsächlichen Paketverbs gemessen und gecacht; die Probe des `pool_of_annuities`-Attributs
  nutzt entsprechend die Pool-Eingabereihenfolge. Schlägt eine Probe fehl, greifen die
  Wrapper auf die Paketfunktion zurück. Der `names`-Vektor wird frisch kopiert, damit
  wiederholte Spaltenzuweisungen keine abweichenden Interna hinterlassen. Bei leeren Daten,
  fehlenden/abweichenden Spalten/Typen/Attributen, `NA`-Schlüsseln, mehreren/ungültigen
  Klassen, nicht zusammenhängenden oder ungewöhnlichen Eingaben, `NULL`/leerem Rentenpool,
  jeder vorhandenen `New_annuity_*`-Spalte oder ungültigen `indices` greifen die Wrapper auf
  die unveränderten Paketfunktionen aus `sicr` 1.1.1 zurück. Damit bleiben Spalten, Typen,
  Zeilenreihenfolge, Attribute (inklusive Attributreihenfolge und kompakter Zeilennamen),
  Warnungen, Fehlermeldungen und RNG-Zustand bitgleich.

`tests/methode/test-Base-R-Prepare.R` prüft in fünf Blöcken (87 Erwartungen im Quelltext) die
Wrapper auf `minimal`/`full` per `expect_identical()` und bitgleicher
`serialize(..., version = 2L)`-Ausgabe je Wrapper und für `prepare_data()`, alle sechs
Kern-Attributreihenfolgen (inklusive permutiertem Rentenpool), Zusatzattribute hinter den
Kernattributen, gemischte Zeilenreihenfolgen, mehrere `Origin_year`-Werte je `Claim_id`,
leere/NA-/Zusatzspalten-Fälle, die `> 5`-Rentenwarnung samt RNG-Erhalt,
geänderte/permutierte/leere Rentenpools, vorhandene `New_annuity_6`/`New_annuity_7`-Spalten,
den Paket-Fehlerfall bei unsortierten Klassen, die Übereinstimmung der tatsächlichen
Paket-Proben mit der Paketausgabe sowie den sicheren Paket-Fallback bei fehlgeschlagener
Probe, die Einbindung in `.sicr_prepare_data_clone()`, `sicr_scenario_build()` und den
Bootstrap-Schnellpfad. Die
Can-fail-Mutanten (Scratch-Kopie, in allen drei Umgebungen R 4.6.2/vctrs 0.7.3,
R 4.3.3/vctrs 0.7.4 und R 4.3.3/dplyr 1.1.4/vctrs 0.6.5) erzeugen Fehler: nicht
zusammenhängende Gruppen-Cumsumme deaktiviert → FAIL 1; Warnschwelle `> 6` statt `> 5` →
FAIL 2; Alt-Schaden-Regel entfernt → FAIL 16; kompakte Zeilennamen entfernt → FAIL 71;
Klon-Bindung auf die Paketfunktion umgestellt → FAIL 1; Bootstrap-Schnellpfad auf die
Paketfunktion umgestellt → FAIL 1; `New_annuity_*`-Wächter auf `1..5` verengt → FAIL 3;
Attributreihenfolge fest auf `names,row.names,class` → FAIL 1 / 57 / 48; fehlgeschlagene
Probe liefert gecachte Default-Reihenfolge statt Paket-Fallback → FAIL 1 (alle drei).

**Messung vorher/nachher** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `0ba74e9` gegen Branch; absolute Zeiten sind maschinen- und laufzeitabhängig):

- **Direkter `prepare_data()`-Aufruf** (Median aus neun alternierenden Paar-Runden mit
  Aufwärmlauf, `minimal` je 20, `full` je 10 Wiederholungen; R 4.6.2/vctrs 0.7.3):
  `minimal` 119,85 ms → 6,65 ms (**−94,5 %**); `full` 367,8 ms → 127,3 ms (**−65,4 %**); in
  beiden Fällen identisch. Unter R 4.3.3/vctrs 0.7.4: `minimal` 95,5 → 6,55 ms (−93,1 %),
  `full` 421,4 → 150,4 ms (−64,3 %).
- **Einzelne Schritte** (gleiche Paar-Runden, Median, R 4.6.2/vctrs 0.7.3): `reduce_data()`
  `minimal` 9,70 → 0,65 ms (−93,3 %), `full` 59,8 → 28,7 ms (−52,0 %);
  `add_missing_years()` 15,8 → 0,95 ms (−94,0 %) / 32,9 → 8,9 ms (−72,9 %);
  `add_columns()` 18,1 → 0,75 ms (−95,9 %) / 73,8 → 19,2 ms (−74,0 %);
  `add_indexed_columns()` 21,4 → 1,05 ms (−95,1 %) / 83,8 → 21,5 ms (−74,3 %);
  `filter_large_claims()` 20,75 → 1,25 ms (−94,0 %) / 47,0 → 15,2 ms (−67,7 %);
  `add_classes()` 1,50 → 0,15 ms (−90,0 %) / 1,90 → 0,50 ms (−73,7 %);
  `attach_future_annuities()` 24,5 → 1,15 ms (−95,3 %) / 35,1 → 4,6 ms (−86,9 %);
  `generate_pools()` 23,75 → 17,70 ms (−25,5 %) / 145,6 → 17,60 ms (−87,9 %).
- **Standardlauf** (`sicr_benchmark_lauf()`, drei alternierende Paar-Runden mit je einem
  Lauf): `minimal` Basis 4,981 s (4,981/4,775/5,086 s) → Branch 4,075 s
  (4,075/3,915/5,726 s), **−18,2 %** (der dritte Branch-Lauf lag mit 5,726 s im Rauschen des
  geteilten Hosts, die ersten beiden bei 3,915/4,075 s); `full` Basis 15,987 s
  (16,253/13,422/15,987 s) → Branch 13,083 s (10,788/13,083/13,569 s), **−18,2 %**.
  Komponentenmedians `full`: Szenarien 4,946 → 3,816 s, Diagnose 0,693 → 0,502 s,
  Backtest 7,206 → 6,897 s, Bootstrap 1,034 → 1,012 s; Prozess 0,286 → 0,357 s
  (Startrauschen). Standardbericht (`ohne_zeiten`) und `.Random.seed` sind auf
  `minimal`/`full` bitgleich zu `origin/main` `0ba74e9`. Die versionierten CSVs
  `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die Schritt-1-Basismessung.

### Leichte Paket-Helfer und `pools2matrix()`-Restposten (Issue #63, Schritt 9)

Die leichten Paket-Helfer aus aktuar3 PR #7/#8 und der Setup-Restposten sind als lokale
Base-R-Schnellpfade in `methode/Simulation.R` umgesetzt; `sicr` 1.1.1, Namespace,
paperkonforme Defaults, Methodenregeln und Ergebnis-CSVs bleiben unverändert:

- **IBNR-Helfer:** `sicr_get_additive_ibnr_model()`, `sicr_round_expected_ibnr_numbers()` und
  `sicr_generate_ibnr_pools()` ersetzen die Paketfunktionen in `sicr_prepare_ibnr()` und in
  M6 (`ibnr_count_model()`); `sicr_ibnr_transform2dataframe()` bleibt beim bestehenden
  Base-R-Wrapper aus Schritt 5 und wurde um Guards für nicht-endliche/zu große Werte sowie
  eine je Laufzeit gemessene Attributreihenfolge des Paketverbs ergänzt (R 4.6/vctrs 0.7.3
  und vctrs 0.6.5: `names,row.names,class`, vctrs 0.7.4 auf R 4.3: `row.names,names,class`).
  `sicr_generate_ibnr_pools()` baut die Liste wie das Paket schrittweise per `[[i]]` auf,
  damit auch R 4.3/4.4 die gleiche Listenkapazität serialisiert. Bei NA/Inf,
  nicht-ganzzahligen oder außerhalb des Entwicklungsjahres liegenden
  Werten, ungewöhnlichen Jahren, fehlenden Spalten oder ungewöhnlichen Typen greifen die
  Wrapper auf `sicr::get_additive_ibnr_model()`, `sicr::round_expected_ibnr_numbers()` bzw.
  `sicr::generate_ibnr_pools()` zurück; die Rundungsreihenfolge (nur Nichtnull-Einträge je
  Zeile, gleicher kumulierter Rest) und der `integer`-Typ von `Ibnr_numbers` bleiben exakt.
- **Vektorisierte XL-Indizes:** `sicr_generate_xl_indices_per_claim()` bildet je
  `Base_year` die `cumprod()`-Reihe einmal und gruppiert exakt gleiche
  Typ/Base_year/Margin-Kombinationen über eine bitgenaue `%a`-Schlüsselung sowie eine
  stabile Schlüssel-ID auch bei nicht zusammenhängenden Wiederholungen; die Prefix-Länge
  wird gegen die Kalenderjahr-Position geprüft. Fehlende/doppelte Reinsurance-Zeilen,
  Faktoren, unbekannte Margin-Typen, NA/Inf, nichtnumerische oder nicht abgedeckte
  Kalenderjahre und doppelte Kalenderjahre fallen auf
  `sicr::generate_xl_indices_per_claim()` zurück. Die Funktion wird in
  `sicr_memo_generate_xl_indices_per_claim()` sowie in den M4-/M5-Direktaufrufen verwendet.
- **`sicr_pools2matrix()` und Memo-Schlüssel:** `sicr_pools2matrix()` baut den Längenvektor
  und die 7-spaltige Matrix in Base R aus den ersten sieben Spalten der Poolblöcke (ohne
  `as.matrix()` je Block) und liefert wie das Paket `list(lengths_vector, sample_matrix,
  pools[[3]])`; leere/ungültige Blöcke, fehlende Klassen, nichtnumerische/klassierte Spalten,
  abweichende Blocklängen und zu große Matrizen fallen auf `sicr::pools2matrix()` zurück.
  `sicr_memo_pools2matrix()` schlüsselt nur noch `pools[[1..3]]`: äußere Attribute wie
  `threshold` oder `start_of_tail` liest `pools2matrix()` nicht und lösten im Standardlauf
  einen unnötigen Cache-Miss aus. `pools2dataframe()` wird im Standardlauf nicht aufgerufen
  und blieb daher unverändert beim Paket (die Cache-Miss-Analyse zeigt keine Aufrufe).
- **Messung und Entscheidung:** siehe den Messabschnitt unten; der `pools2matrix()`-Restposten
  wurde nach der aktuellen Messung umgesetzt, weil die 27 Fehlschläge auf `minimal` bzw. 25
  auf `full` mit der Base-R-Konvertierung rund die Hälfte ihrer Zeit verlieren und der
  korrigierte Schlüssel einen weiteren Fehlschlag vermeidet. `sicr` 1.1.1 bleibt unverändert.

**Messung vorher/nachher** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `0c59f28` gegen Branch-Stand nach Fix-Runde 1; absolute Zeiten sind maschinen-
und laufzeitabhängig):

- **`pools2matrix()`-Memo und Cache-Misses** (Standardlauf `minimal`/`full`, jeweils mit
  `Rprof()`): auf `origin/main` gab es `minimal` 36 Aufrufe (9 Treffer, 27 Fehlschläge) und
  `full` 34 Aufrufe (9 Treffer, 25 Fehlschläge). Die Fehlschläge betrafen unterschiedliche
  Poolzustände; genau ein zusätzlicher Fehlschlag entstand durch äußere Pool-Attribute
  (`threshold`, `start_of_tail`), die `pools2matrix()` nicht liest. Nach dem wirksamen
  Schlüssel `pools[[1..3]]` sinkt das auf `minimal` 36/10/26 und `full` 34/10/24. Alle
  übrigen Misses sind echte unterschiedliche Poolzustände; `pools2dataframe()` wird im
  Standardlauf nachweislich nicht aufgerufen. Die reine Base-R-Konvertierung war im
  erneuerten Mikrobenchmark 11,23 → 2,68 ms (`minimal`) bzw. 25,26 → 7,49 ms (`full`) je
  Aufruf; der Restposten wurde daher umgesetzt.
- **Isolierte Helfer** (Mikrobenchmark, Mittel aus 100 Wiederholungen nach Aufwärmlauf,
  R 4.6.2): `sicr_get_additive_ibnr_model()` 5,07 → 1,75 ms (`minimal`) /
  9,13 → 0,59 ms (`full`); `sicr_round_expected_ibnr_numbers()` 1,28 → 0,25 ms /
  1,88 → 0,84 ms; `sicr_generate_ibnr_pools()` 0,28 → 0,08 ms / 1,65 → 0,20 ms;
  `sicr_generate_xl_indices_per_claim()` 2,58 → 0,82 ms / 8,17 → 3,45 ms;
  `sicr_pools2matrix()` 11,23 → 2,68 ms / 25,26 → 7,49 ms. Jeweils `identical()` und
  `serialize(..., version = 2L)` TRUE gegen die Paketfunktion.
- **Standardlauf `Rprof()` (10-ms-Stichprobe)**: `minimal` 4,839 → 3,775 s,
  `full` 18,582 → 22,886 s (der `full`-Lauf lag im Hostrauschen; die 10-ms-Stichprobe ist
  bei den Sub-10-ms-Helfern unsicher). `pools2matrix()` sank `minimal` von 0,45 s (10,71 %)
  auf 0,14 s (3,67 %; davon 0,06 s Base-R-Konvertierung) und `full` von 0,38 s (2,09 %) auf
  0,33 s (1,78 %; davon 0,29 s Base-R-Konvertierung). Die übrigen Helfer lagen im Profil
  im Bereich weniger 10-ms-Samples (z. B. `generate_xl_indices_per_claim` `full` 0,08 s /
  0,44 % → 0,16 s / 0,86 %); isoliert oben klar schneller. Die Profilwerte überlappen sich
  und sind nicht addierbar.
- **Standardlauf** (`sicr_benchmark_lauf()`, drei alternierende Paar-Runden mit je einem
  Lauf, `origin/main` `0c59f28` gegen Branch): `minimal` Basis 3,943 s
  (3,799/3,943/4,734 s) → Branch 3,547 s (3,442/3,547/3,665 s), Median −10,0 %; alle drei
  Paare waren schneller (−25,1 % / −3,5 % / −12,7 %, Paar-Median −12,7 %). `full` Basis
  10,957 s (10,845/10,957/12,077 s) → Branch 11,142 s (10,976/11,142/12,231 s), Median
  +1,7 % (Paare +1,3 % / +2,7 % / +0,2 %, Paar-Median +1,3 %; eine vorherige Dreierrunde
  lag bei −0,6 %); der `full`-Gewinn ist nach dem hohen Anteil von Schritt 8 erwartungsgemäß
  klein und liegt im Hostrauschen. Der Standardbericht (`ohne_zeiten`) und `.Random.seed`
  sind in allen drei Paaren auf `minimal`/`full` bitgleich zu `origin/main` `0c59f28`
  (`serialize(..., version = 2L)`). Die versionierten CSVs
  `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die Schritt-1-Basismessung.

### Gecachte `sicr_batch()`-Custom-Hüllen (Issue #63, Schritt 10)

Der mittlere Punkt **`sicr_batch()`-Custom-Hüllen/Templates cachen** ist in
`methode/Simulation.R` umgesetzt; `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln,
Seeds/RNG und Ergebnis-CSVs bleiben unverändert:

- **Exakter Template-Cache:** `.sicr_batch_template()` speichert die von `.sicr_batch_build()`
  gepatchte Hülle (Body und Formals) in `.sicr_batch_cache$templates` nach exaktem
  `identical()` über `body(sim_fun)` und `formals(sim_fun)`; die Umgebung gehört bewusst nicht
  zum Schlüssel. Standard-`sicr::sicr` nutzt weiterhin die zusätzlich gecachte
  `standard_function`; eigene `sim_fun`/Hooks mit gleichem Body und gleichen Formals teilen
  nur das unveränderliche Template.
- **Getrennte Kern-Umgebung je Aufruf:** `.sicr_batch_function()` setzt für eigene `sim_fun`
  weiterhin je Aufruf `environment(fun) <- .sicr_kern_env(environment(sim_fun))` auf ein
  frisches Funktionsobjekt; unterschiedliche `tail_factor`-/`annuity_tail_factor`-Closures
  oder Custom-Hooks mit identischem Body vermischen sich nicht. Eine Wiederverwendung der
  `sim_fun`-Umgebung in `.m5_make_sicr()` war nicht nötig: `.m5_make_sicr()` kostete im
  Profil nur rund 0,01–0,02 s, die Template-Erzeugung dagegen den Großteil.
- **Begrenzung/Reset/Diagnose:** Höchstens 32 Einträge werden gehalten (ältester weicht);
  `.sicr_batch_cache_stats()` liefert `hits`/`misses`/`entries`, `.sicr_batch_cache_reset()`
  leert Templates, Zähler und `standard_function`. Fehler aus `.sicr_batch_build()` werden
  nicht gespeichert (Template wird erst nach erfolgreichem Build eingetragen).
- **Tests/Doku:** neue `tests/methode/test-Batch-Cache.R` (6 Blöcke, 77 Erwartungen im
  Quelltext) mit `identical()`-Gleichheit für Standardbericht/Szenarien/Backtest auf
  `minimal`/`full`, Cache-Schlüssel (Body/Formals), Begrenzung/Reset, getrennten
  Tail-Umgebungen, `annuity_tail`, `detailed_export`, `n = 1`/`n > 1`, `.m5_variant_series()`,
  `sicr_tail_scenario_run()`, Fehler-/Warnungsverhalten und Can-fail-Nachweis; `README.md`
  (Testzahlen/PR-Einträge), `tests/methode/test-README.R`,
  `ergebnisse/testergebnisse.csv`.

**Messung vorher/nachher** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `e298028` gegen Branch; absolute Zeiten maschinen- und laufzeitabhängig):

- **Standardlauf `Rprof()` (10-ms-Stichprobe, Aufwärmlauf, danach `.sicr_memo_reset()`)**:
  `full` 11,266 s, `.sicr_batch_build()` 0,510 s (4,67 %; davon
  `.sicr_batch_patch_suffix()` 0,500 s) und `.sicr_batch_function()` 0,530 s (4,86 %) →
  Branch `full` 10,310 s, `.sicr_batch_build()` 0 s (0 Builds),
  `.sicr_batch_function()` 0,010 s (0,10 %); `minimal` 3,966 s,
  `.sicr_batch_build()` 0,400 s (10,90 %; Patch-Suffix 0,390 s) → Branch 3,304 s,
  `.sicr_batch_build()` 0 s (0 Builds), `.sicr_batch_function()` 0,020 s (0,60 %).
  Aufrufzahlen im gemessenen Standardlauf: `.m5_make_sicr()` 15, Custom-`sim_fun` 6,
  Template-Aufrufe 6; auf `origin/main` 3 Builds (dieselbe gepatchte
  `annuity_tail = "none"`-Hülle dreimal neu gebaut), im Branch 0 Builds/6 Treffer
  (2 Einträge: Standard-Template und gepatchte Hülle). Im kalten Branch-Lauf (Cache-Reset
  nach Aufwärmlauf) bleiben 2 Builds/Misses, 5 Treffer und 2 Einträge; der folgende warme
  Lauf hat 6 Treffer, 0 Fehlschläge und weiterhin 2 Einträge.
- **Standardlauf** (`sicr_benchmark_lauf()`, drei alternierende Paar-Runden mit je einem
  Lauf): `minimal` Basis 3,619 s (4,020/3,613/3,619 s) → Branch 3,441 s
  (3,441/3,234/3,550 s), Median −4,9 % (Paare −14,4 % / −10,5 % / −1,9 %, Paar-Median
  −10,5 %). `full` in denselben drei Paaren Basis-Median 11,389 s
  (11,389/11,668/10,822 s) → Branch 12,613 s (12,613/10,912/14,028 s), Median +10,7 %;
  wegen des starken Hostrauschens (Last ~2,5 auf 2 Kernen) wurden drei weitere
  alternierende Full-Paare ergänzt: über sechs Paare Basis-Median 11,001 s (Spanne
  10,716–11,668 s) → Branch 11,251 s (Spanne 10,468–14,028 s), Median +2,3 %
  (Paare +10,7 / −6,5 / +29,6 / +1,9 / +3,6 / −3,1 %, Paar-Median +2,7 %). Der per
  `Rprof()` entfernte Build-Anteil (0,51 s von 11,27 s ≈ 4,5 %) liegt damit unter der
  Hostschwankung; die Messung zeigt keine belastbare Full-Verbesserung über die
  Gesamtzeit, der Gewinn ist über den Rprof-Anteil und die Aufrufzahlen belegt.
- **Bitgleichheit:** Standardbericht (`ohne_zeiten`, `serialize(..., version = 2L)`) und
  `.Random.seed` sind auf `minimal`/`full` bitgleich zu `origin/main` `e298028`. Die
  versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die
  Schritt-1-Basismessung.

### Setup-Sharing für `sicr_series()` in den Skriptpfaden (Issue #63, Schritt 11)

Der mittlere Punkt **`sicr_series()`-Setup-Sharing für Skriptpfade** ist in
`methode/Simulation.R` umgesetzt und über `methode/M3.R` in den Skripten erreichbar;
`sicr` 1.1.1, paperkonforme Defaults, Methodenregeln, Seeds/RNG und Ergebnis-CSVs bleiben
unverändert:

- **Einmaliges Setup je Serie:** `.sicr_series_function()` baut aus demselben AST-gepatchten
  `sicr()`-Template wie `sicr_batch()` eine lokale Hülle, die das Setup einmal ausführt und in
  der Realisationsschleife je Lauf exakt `set.seed(seed - 1 + realisation)` setzt. Der lokale
  Wrapper reduziert jedes Ergebnis mit `columns`, `drop_ibnr_claims`, `rowSums(..., dims = 2)`
  und `simplify2array()` und setzt `last_orig_year`, `columns`, `large_claims_list` sowie
  Dimnames `seed:(seed + n - 1)` exakt wie `sicr::sicr_series()`. Die Hülle wird als
  `series_function` in `.sicr_batch_cache` gehalten; `.sicr_batch_cache_reset()` leert auch
  diesen Eintrag.
- **Warnungen, Fehler und `conditionCall()`:** Setup-Warnungen werden je Realisation in
  Reihenfolge und Anzahl mit derselben Bedingung erneut ausgegeben; die Validierungs- und
  Setup-`stop()`/`warning()`-Aufrufe tragen den `conditionCall` des Paketaufrufs
  `sicr(n = 1, ..., seed = seed - 1 + realisation, ...)`. Warnungen aus
  `generate_annuity_probabilities()` nutzen bewusst die Paketfunktion, damit auch der
  `Vectorize`-Aufrufrahmen und `deparse(conditionCall())` dem Paket entsprechen.
- **Paket-Fallback und Erreichbarkeit:** Bei `progress != FALSE` (einschließlich Default
  `progress = TRUE`), ungewöhnlichem `n`/`seed` (inklusive nicht-ganzzahlig, `n < 1`,
  Überlauf), ungültigen Spalten, fehlenden Pflichtargumenten, abweichender Paketversion oder
  nicht baubarer Hülle ruft der Wrapper unverändert `sicr::sicr_series()` mit der ursprünglichen
  Aufruf- und Fehlerform auf. `methode/M3.R` sourced `Simulation.R` über einen Sentinel; damit
  verwenden `skripte/methode_m3.R`, `skripte/methode_m8.R` und
  `skripte/methode_kalibrierung_casdatasets.R` den lokalen Wrapper, ohne den Paket-Namespace
  oder `sicr::sicr_series()` zu verändern.
- **JIT nur während des lokalen Laufs aus:** Die aus Quelltext geladenen lokalen Helfer
  würden sonst in einer frischen R-Sitzung beim ersten Serienaufruf von R-JIT (Stufe 3)
  byte-compiliert; das kostete gemessen ca. 1,5 s und überstieg den Setup-Gewinn (der erste
  Skriptlauf war dadurch zunächst sogar langsamer). Der Wrapper setzt JIT nur für den lokalen
  Lauf auf 0 und stellt den vorherigen Stand per `on.exit()` wieder her, auch bei Warnungen
  und Fehlern. Paketfunktionen sind bereits byte-compiliert; `sicr` 1.1.1 bleibt unberührt.

`tests/methode/test-Series.R` prüft in sieben Blöcken (74 Erwartungen im Quelltext) die
Bitgleichheit zu `sicr::sicr_series()` per `identical()` und `serialize(..., version = 2L)`
auf `minimal`/`full` mit `n = 1`, `n > 1`, Spaltenkombinationen, allen 15 Ebenen,
`drop_ibnr_claims = TRUE/FALSE`, Dimnames/Attributen und RNG-Zustand; außerdem
Setup-Sharing-Aktivierung, Cache/Reset und wiederholte Aufrufe, Attribut- und
Annuitätenwarnungen (`conditionCall`-Deparse), Setup-/Spalten-/Pflichtargumentfehler
(inklusive identischer serialisierter Bedingung), `progress = TRUE` und Paket-Default,
nicht-ganzzahliges `n`, JIT-Wiederherstellung und Paket-Fallback bei Hüllenfehler,
Umgebungs-Hooks sowie die Erreichbarkeit über `M3.R`/`Simulation.R`: alle drei Skripte
werden per geparstem AST auf einen echten `source`-Aufruf von `M3.R` geprüft (keine
Kommentartreffer), und zwei frische R-Kindprozesse sourcen entweder nur `M3.R` oder `M3.R`
gefolgt von `M8.R` und verlangen dort den lokalen, nicht den Paket-Wrapper. Die neun
Can-fail-Mutanten in Scratch-Kopien werden alle erkannt: Setup-Sharing-Bypass (3 FAIL),
Seed-Verschiebung (2), Attributverlust (28), entferntes Warnungs-Replay (7), falscher
`conditionCall` (4), nicht wiederhergestelltes JIT (3), fehlender `series_function`-Reset (3),
entfernte Progress-Guard (4) und gelöschter `M3.R`-Source-Guard (2). Die fokussierte Datei
läuft grün unter R 4.6.2/vctrs 0.7.3, R 4.3.3/vctrs 0.7.4 und R 4.3.3/dplyr 1.1.4/vctrs 0.6.5.

**Messung vorher/nachher** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `41dfef1` gegen Branch; absolute Zeiten maschinen- und laufzeitabhängig):

- **Skriptpfade** (je drei alternierende Paar-Runden in getrennten Kopien; Median):
  `skripte/methode_m3.R minimal 10` Gesamt 3,996 s -> 2,880 s (−27,9 %), Serienblock
  1,48 s -> 0,44 s (−70,3 %); `methode_m3.R full 2` Gesamt 5,424 s -> 4,314 s (−20,5 %),
  Serienblock 2,28 s -> 1,26 s (−44,7 %); `methode_m8.R minimal 20` Gesamt 8,955 s ->
  8,609 s (−3,9 %), Serie 0,72 s -> 0,37 s (−48,6 %); `methode_m8.R full 2` Gesamt
  11,936 s -> 11,653 s (−2,4 %), Serie 0,68 s -> 0,55 s (−19,1 %). Die erzeugten
  `ergebnisse/`-Bäume beider Skripte sind zwischen Basis und Branch bytegleich. Der
  Kalibrierungslauf ist ohne die nicht versionierten CASdatasets-Rohdaten lokal nicht
  ausführbar; seine Erreichbarkeit ist über das `M3.R`-Sourcing und die isolierten
  Serienmessungen geprüft.
- **Isolierte `sicr_series()`-Aufrufe** (`columns = "Claim_payments"`, frische R-Prozesse):
  warme Wiederholungen (Aufwärmlauf + Median aus 5) `minimal` n = 2 0,089 -> 0,020 s,
  n = 5 0,242 -> 0,043 s, n = 10 0,490 -> 0,085 s; `full` n = 2 0,701 -> 0,165 s,
  n = 5 1,499 -> 0,495 s, n = 10 2,970 -> 0,873 s. Einzelne frische Aufrufe (inklusive
  einmaligem Template-Build) `full` n = 2 1,002 -> 0,681 s, n = 5 1,909 -> 1,191 s,
  n = 10 3,354 -> 1,875 s; `minimal` n = 10 0,471 -> 0,300 s. Auf `minimal` n = 2/5 liegt
  der erste einzelne Aufruf wegen des einmaligen Template-Builds (ca. 0,14 s) noch knapp über
  dem Paket (0,106 -> 0,238 s bzw. 0,247 -> 0,260 s); ab weiteren Aufrufen amortisiert sich
  der Build, und die Skriptblöcke sind deutlich schneller.
- **Rprof-Vergleich** (10-ms-Stichprobe, frischer Drei-Aufruf-Block):
  `minimal` n = 10 1,451 s -> 0,488 s; `sicr` machte im Paket 93,5 % der Zeit aus, im Branch
  entfallen 25,9 % auf den einmaligen `.sicr_series_function()`-/`.sicr_batch_build()`-Aufbau
  und danach auf die lokalen Kernschleifen. `full` n = 5 5,116 s -> 2,623 s; `sicr` 96,9 % im
  Paket gegenüber 6,0 % einmaligem Aufbau im Branch, danach lokale `xl_cashflow()`-/
  `sample_next_year()`-Pfade.
- **Bitgleichheit:** Standardbericht (`sicr_benchmark_lauf()` `minimal`/`full`, ohne Zeiten,
  `serialize(..., version = 2L)`) und `.Random.seed` sind bitgleich zu `origin/main` `41dfef1`;
  die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert.

### Kernschleife `sample_next_year()`/Profilrest schärfen (Issue #63, Schritt 12)

Der mittlere Punkt **Kernschleife `sample_next_year()`/Profilrest weiter schärfen** ist in
`methode/Simulation.R` umgesetzt; `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln,
Seeds/RNG und Ergebnis-CSVs bleiben unverändert:

- **Gemeinsame Cache-Vorbereitung:** `.sicr_kern_sny_prepare()` und
  `.sicr_kern_sny_prepare_frame()` bereiten die Lookup-Tabellen für `start_of_tail`,
  `number_of_reserve_classes` und `pools_as_matrix[[1]]` sowie die gecachte
  Standard-Tailfaktortabelle nur bei exakter Änderung von `lengths_vector`,
  `start_of_tail`, `number_of_reserve_classes`, `end_of_tail`, `tail_factor` oder
  (in `.sicr_kern_sny_prepare()`) `get_matrix_info()` neu vor. Die Lookup-Tabellen werden nur bei finiten, ganzzahligen
  Skalaren (`start_of_tail >= 2`, `number_of_reserve_classes >= 1`, endliches
  `end_of_tail >= start_of_tail`) und echt ganzzahligen, finiten, lang genug belegten
  `lengths_vector` verwendet (`nres * (start_of_tail - 1) <= 1e6`); sonst tragen
  `lookup_ok`/`valid_default = FALSE` den Paketpfad. `sample_next_year()` nutzt dieselben
  Cache-Felder und leitet nicht-ganzzahlige, `NA`-/nicht-numerische oder außerhalb der
  Reserveklassen liegende Eingaben wie das Paket über den Slow-Pfad; die exakten
  `get_matrix_info()`-Ergebnisse bleiben bitgleich.
- **Jahresschleife der lokalen `sicr_batch()`-Kopie:** `.sicr_batch_patch_suffix()` ersetzt
  die erkannte `for (year in seq(end_of_tail))`-Schleife durch
  `.sicr_batch_year_loop_code()`: die Cache-Vorbereitung läuft einmal je Realisation statt je
  Jahr, und die Poolziehungen werden direkt in die 2D-Matrizen (`known_claims_payment`,
  `known_claims_idx`, bei `detailed_export` auch `known_claims_random`/`known_claims_reserve`/
  `known_claims_dev`) geschrieben, statt je Jahr eine 8-Spalten-Matrix zu allokieren und zu
  streuen. Je Jahr bleibt genau ein `floor(runif(claims_count, 1, sample_sizes + 1))` in
  unveränderter Reihenfolge; aktive Zeilen, Übergangsfaktor (inklusive nicht-finiter
  Fälle), Tailfaktor, Übergabefaktoren und Metadaten entsprechen exakt der bisherigen
  Schleife. Randfälle und eigene `tail_factor`-Hooks laufen unverändert über den
  `sample_next_year()`-Worker bzw. replizieren die vollflächige Faktormultiplikation
  (einschließlich `0 * NaN` in inaktiven Zeilen) bitgleich.
- **Matrix-Allokationen:** `known_claims_reserve` und `known_claims_dev` werden nur noch bei
  `detailed_export = TRUE` allokiert. Die in jeder Batch-Realisation mit `n = 1` genutzten
  `reinsurance_xl_array`-/IBNR-Arrays werden ohne die wirkungslose Nullinitialisierung,
  Addition über eine einzelne Realisation und `/n`-Division direkt aus der Realisation
  gebunden; die Ausgabespalte 6 wird nur bei `include_reinsurance` kopiert. Die Ausgabe
  bleibt in Werten, Attributen, Dimnames und Ebenen (7/15) unverändert.

`tests/methode/test-Kernschleife-Feinschliff.R` prüft in drei Blöcken (41 Erwartungen im
Quelltext): die AST-Ersetzung der Jahresschleife samt Cache-Aufruf und entfallenden
12-Ebenen-/Array-Allokationen; `identical()`, `serialize(..., version = 2L)` und exakten
`.Random.seed` zwischen `sicr_batch()` und `sicr::sicr(n = 1)` auf `minimal`/`full`,
`detailed_export = TRUE/FALSE`, Seed 20261223 und mehreren Seeds `c(12345, 5151)`;
außerdem die Cache-/Guard-Fälle der Closure (`normal`, ganzzahlige/nicht-ganzzahlige/`NA`/`NaN`/
`±Inf`/außerhalb der Grenzen/negative/leere Entwicklungsjahre, nicht-ganzzahlige `start_of_tail`/
`end_of_tail`, `start_of_tail = 1` und zu groß, eigene `tail_factor`-Hooks, nicht-ganzzahlige
`lengths_vector`, dynamische `get_matrix_info()`-Wrapper mit Invalidierung), die Batch-
Randfälle (`one_active`, `zero_active`, `frac_dev`, `frac_class`, `na_dev`), den Lauf ohne
Rückversicherung und einen nichtlinearen `tail_factor` auf `full`. Bei `na_dev` ist nur
`identical()`/RNG geprüft, weil sich die `serialize()`-Bytes in genau einem NaN-Payload
zwischen Paket und Batch bereits auf `origin/main` unterscheiden (bei identischer
R-Ausgabe). Die fünf Can-fail-Mutanten in Scratch-Kopien werden von
`test-Kernschleife-Feinschliff.R` alle erkannt (2/1/2/2/2 fehlschlagende Blöcke):
Draw-Obergrenze um eins verschoben, Cache-Schlüssel ohne `orig_gmi`, Matrixspaltenindex
vertauscht, Ganzzahl-Guard entfernt und Jahresschleifen-Ersetzung deaktiviert.

**Messung vorher/nachher** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `1be36a0` gegen Branch; absolute Zeiten maschinen- und laufzeitabhängig;
Hostlast 0,7–1,7 auf zwei Kernen, getrennte R-Prozesse, Aufwärmlauf und geleerte Memo-/
Template-Caches vor der Zeitmessung):

- **Standardlauf (`sicr_benchmark_lauf()`, alternierende Paar-Runden):** `minimal` (5 Paare)
  Basis-Median 3,676 s (3,676/3,902/3,428/3,424/3,855 s) → Branch 3,187 s
  (3,385/3,125/3,102/3,378/3,187 s), Median −13,3 % (Paare −7,9/−19,9/−9,5/−1,3/−17,3 %,
  Paar-Median −9,5 %); `full` (3 Paare) Basis-Median 10,692 s
  (10,467/10,989/10,692 s) → Branch 10,193 s (10,125/10,473/10,193 s), Median −4,7 %
  (Paare −3,3/−4,7/−4,7 %); alle drei Full-Paare liegen zwischen −3,3 % und −4,7 %,
  der Gewinn bleibt damit kleiner als bei `minimal` und im Bereich der Hostschwankung.
- **Direkte Kernschleife (`sicr_batch()`, Aufwärmlauf, Median aus 5 Wiederholungen):**
  `minimal` n = 200 Basis 1,450 s (1,428/1,450/1,450 s) → Branch 0,739 s
  (0,745/0,739/0,725 s), −49,0 %; `full` n = 20 Basis 1,263 s (1,256/1,362/1,263 s) →
  Branch 1,218 s (1,314/1,187/1,218 s), Median −3,6 % (Paare +4,6/−12,8/−3,6 %;
  der Full-Gewinn liegt teils im Hostrauschen). Die isolierte `sample_next_year()`-Closure
  misst 34,2 → 36,0 µs/Aufruf (+5,3 %, Median aus drei Runden à 25.000 Aufrufen); die
  zusätzlichen exakten Typ-/Ganzzahl-Guards kosten dort etwas und werden im Standard-/
  Kernpfad durch die direkt inline geführte Jahresschleife umgangen.
- **`Rprof()`-Vergleich (10-ms-Stichprobe, Aufwärmlauf):** Standardlauf `minimal`
  3,694 → 3,332 s (−9,8 %), `full` 11,123 → 10,557 s (−5,1 %); `sample_next_year()` sinkt
  von 0,45 s Self / 0,70 s Total (`minimal`) bzw. 0,52 s / 0,90 s (`full`) auf keine
  Messpunkte mehr, weil die Standard-Jahresschleife die Closure nicht mehr aufruft. Die
  Arbeit liegt jetzt in der inline erzeugten `sicr_batch()`-Hülle (`<Anonymous>`), deren
  Gesamtlaufzeit in derselben Messung sinkt.
- **Bitgleichheit:** Standardbericht (`sicr_benchmark_lauf()` `minimal`/`full`, ohne Zeiten,
  `serialize(..., version = 2L)`) und `.Random.seed` sind bitgleich zu `origin/main`
  `1be36a0`; die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben
  unverändert die Schritt-1-Basismessung. `test-Kernschleife-Feinschliff.R` läuft grün unter
  R 4.6.2/vctrs 0.7.3, R 4.3.3/vctrs 0.7.4 und R 4.3.3/dplyr 1.1.4/vctrs 0.6.5.

### Szenario-/Backtest-Kontext-Architektur (Issue #63, Schritt 13)

Der hohe Punkt **Szenario-/Backtest-Kontext-Architektur** ist in `methode/M5.R`,
`methode/M3.R` und `methode/Simulation.R` umgesetzt; `sicr` 1.1.1, paperkonforme Defaults,
Methodenregeln, Seeds/RNG/Attribute/Dimnames und Ergebnis-CSVs bleiben unverändert:

- **Backtest-Ansichten auf Ist-Jahre und ohne Detail-Export:** `.m5_variant_series()` nimmt
  ein optionales `years` entgegen; `sicr_tail_scenario_calibration()` übergibt die
  `backtest_years`. Die Jahre werden vor der Simulation auf ganze, endliche, eindeutige
  Kalenderjahre ohne `NA`/leere Werte geprüft; die Kalenderjahrdimension (2. Array-Dimension)
  der Ansichten wird über `col_keep` direkt auf die passenden Kalenderspalten zugeschnitten,
  statt je Ansicht alle Kalenderjahre zu aggregieren. Nicht enthaltene Jahre fallen auf die
  volle Ansicht zurück. Die Sichten lesen nur Ebenen aus 1:5; `detailed_export = FALSE`
  lässt die ungenutzten Metadatenebenen 8:15 weg (7 statt 15 Ebenen); ohne `years` bleibt das
  Ergebnis vollständig wie bisher.
- **`distribution_coverage()` ohne Zell-`data.frame`:** Die Gruppenspalten (`reserve_class`,
  `origin_year`, `dev_year`) entstehen direkt als Vektoren; die 0/1-Abdeckungsmatrix wird je
  Gruppe exakt mit `rowsum(cov_mat * 1, gid, reorder = TRUE) / counts` aggregiert statt mit
  `mean()` je Zelle. PIT/CRPS, `n_cells` und `n_claims` behalten die bisherigen
  `mean()`/`sd()`-/`unique()`-Aufrufe je Gruppe für bitgleiche Werte; die Ergebniszeilen
  werden mit `.set_row_names()` statt über `as.data.frame()` gebaut.
- **`sicr_generate_pools()`-Zellkonstruktion:** Der Fast-Pfad prüft zusätzlich, dass alle
  benötigten Spalten atomar, ohne `dim` und ohne Attribute sind, und fällt sonst auf
  `sicr::generate_pools()` zurück. Im Fast-Pfad werden die Spalten einmal als Vektoren
  extrahiert; Pretail- und Tail-Zellen entstehen direkt als `data.frame`-Struktur mit exakten
  Zeilennamen (kompakte Integer-Row-Names bzw. übernommene charakteristische/explizite
  Integer-Row-Names), leere Zellen teilen je Reserveklasse vorgebaute Vorlagen, und die
  Pretail-Gruppen nutzen präzise Integer-Schlüssel. Clamping, Tailfaktor und Spaltenauswahl
  (Tail ohne `Dev_year_since_large`) entsprechen dem Paket bitgleich.
- **AST-basierte Batch-Hüllenmuster:** `.sicr_batch_function()` erkennt die bekannten Muster
  in `sicr`-/`.m5_make_sicr()`-Hüllen über direkte AST-Vergleiche und `ast_has_name()` statt
  wiederholtem `deparse()`/`gsub()` (für die Erkennung der Jahresschleife und des
  `<-`-Zuweisungsmusters bleibt je ein `norm()`-Textvergleich), mit unverändertem
  Ersetzungs- und Fallback-Verhalten.

`tests/methode/test-Kontext-Architektur.R` prüft in vier Blöcken (28 Erwartungen im
Quelltext, 129 Laufprüfungen): die auf `years` beschränkten Ansichten samt Werten, Dimnames,
Attributen und `distribution_coverage()`-Gleichheit auf `minimal`/`full`, den Rückfall bei
nicht enthaltenen Jahren und die Ablehnung ungültiger/doppelter Jahre; den tatsächlich
übergebenen `detailed_export = FALSE`-Schalter; die Bitgleichheit des
`sicr_generate_pools()`-Fast-Pfads samt Clamping, charakteristischen/expliziten Integer-
Zeilennamen, kurzem Tail, echtem Paket-Fallback bei geerbtem Spaltenattribut (per
`trace()` genau ein Paketaufruf) und regulärem Fast-Pfad ohne Paketaufruf; sowie die per AST
erkannten Batch-Hüllenmuster für `shared`/`none`/`sicr::sicr`. Die acht Can-fail-Mutanten
in Scratch-Kopien werden alle erkannt: vertauschter Abdeckungs-Spaltenindex (180
fehlgeschlagene Erwartungen im M3-Referenzblock), umgangene Jahresbeschränkung (32),
`detailed_export = TRUE` (1), vertauschte Clamping-Reihenfolge (6 plus 1 Abbruch),
ignorierte Zeilennamen (2), entfernte numerische Jahresprüfung (`"abc"`, 2023.5, `TRUE`,
`Inf`, `NaN`: 10 fehlgeschlagene Erwartungen) sowie die deaktivierten AST-Muster für
`future_annuities_indices` und `known_claims_realisation[, , 12]` (jeweils 3 fehlschlagende
Blöcke).

**Messung vorher/nachher** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64;
`origin/main` `cb2c5c1` gegen Branch; absolute Zeiten maschinen- und laufzeitabhängig;
Hostlast ca. 1,7–2,1 auf zwei Kernen, getrennte R-Prozesse, Aufwärmlauf und geleerte
Memo-/Template-Caches vor der Zeitmessung):

- **Standardlauf (`sicr_benchmark_lauf()`, 3 alternierende Paar-Runden):** `minimal`
  Basis-Median 3,455 s (3,686/3,203/3,455 s) → Branch 2,440 s (2,648/2,305/2,440 s),
  Median −29,4 % (Paare −28,2/−28,0/−29,4 %, Paar-Median −28,2 %); `full` Basis-Median
  10,302 s (10,588/10,243/10,302 s) → Branch 9,294 s (8,991/9,294/9,352 s), Median −9,8 %
  (Paare −15,1/−9,3/−9,2 %, Paar-Median −9,3 %). Der Backtest-Anteil sinkt im Median `full`
  von 5,405 → 4,202 s (−22,3 %), `minimal` von 1,612 → 1,110 s (−31,1 %); die übrigen
  Komponenten liegen teils im Hostrauschen (`full` Szenarien +10,0 %, `minimal` Szenarien
  −25,8 %).
- **Direkte `sicr_batch()`-Messung zu `detailed_export` (Aufwärmlauf, Median aus 5
  Wiederholungen, Cache-Reset je Lauf):** im Branch `full` n = 2 mit `TRUE` 197 ms → mit
  `FALSE` 178 ms (−9,6 %), `minimal` n = 5 mit `TRUE` 61 ms → mit `FALSE` 59 ms (−3,3 %).
  Die direkte Einzelmessung von `sicr_generate_pools()` (`minimal`) sinkt im Median von
  16 → 5 ms (−68,8 %, 20 Aufrufe je Seite); `distribution_coverage()` für `claims`,
  2023:2024 mit drei Gruppen/Stufen von 7 → 4 ms (−42,9 %, 10 Aufrufe je Seite,
  1-ms-Auflösung).
- **`Rprof()`-Vergleich (10-ms-Stichprobe, Aufwärmlauf, Standardlauf):** gesamt `minimal`
  3,814 → 2,423 s (−36,5 %), `full` 10,945 → 8,903 s (−18,7 %). Funktionen (Total, `full`
  bzw. `minimal`): `distribution_coverage()` 1,03 → 0,40 s bzw. 0,45 → 0,30 s,
  `sicr_generate_pools()` 0,47 → 0,24 s bzw. 0,52 → 0,09 s, `.m5_variant_series()`
  2,85 → 2,01 s bzw. 0,75 → 0,49 s, `.sicr_batch_build` 0,35 → 0,05 s bzw.
  0,35 → 0,06 s.
- **Bitgleichheit:** Standardbericht (`sicr_benchmark_lauf()` `minimal`/`full`, ohne Zeiten)
  sowie `.Random.seed` sind `identical()` und `serialize(..., version = 2L)`-bitgleich zu
  `origin/main` `cb2c5c1`; die alte und die neue `distribution_coverage()`-Fassung liefern
  für `claims`/`annuities`/`gross`/`rv` und Jahre 2023 bzw. 2023:2024 identische Ergebnisse
  auf `minimal`/`full`; die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben
  unverändert die Schritt-1-Basismessung.

### Profilgetriebene Setup- und prepare_data()-Restpfade (Issue #63, Schritt 14)

Der verbleibende Profilanteil in Szenario-/Backtest-Schleifen und `prepare_data()` ist in
`methode/M2.R` und `methode/Simulation.R` reduziert; `sicr` 1.1.1, paperkonforme Defaults,
Methodenregeln, Seeds/RNG/Attribute/Dimnames und Ergebnis-CSVs bleiben unverändert:

- **Case-Cache-Schlüssel ohne wiederholte Serialisierung:** `.m2_case_key()` hält die
  unkomprimierten `serialize(..., version = 2L)`-Bytes für bis zu acht exakt per
  `identical()` verglichene Eingaben. Treffer liefern dieselben Bytes ohne erneute
  Serialisierung des großen `claims_data`-Blocks; geänderte Eingaben erzeugen einen neuen
  Schlüssel, `.m2_case_key_reset()` leert den Cache, die Cache-Schlüssel selbst bleiben
  unverändert.
- **Schneller exakter `claims_data_ok()`-Pfad:** `.sicr_claims_data_ok_fast()` prüft
  Struktur, Spaltentypen, Jahresbedingungen und Dubletten direkt; Dubletten werden über das
  exakte Paar `(Claim_id, Calendar_year)` als präziser Double-Schlüssel (nur bis 2^52)
  erkannt. Jede Abweichung (u. a. `NULL`, kein reiner `data.frame`, fehlende oder doppelte
  Namen, `NA`/nicht endliche Werte, falsche Typen, Dubletten oder Jahresverletzungen) läuft
  unverändert durch `sicr::claims_data_ok()`, sodass Rückgaben und Konsolenmeldungen auch bei
  ungültigen Eingaben bitgleich bleiben; `sicr_memo_claims_data_ok()` nutzt diesen Pfad.
- **`prepare_data()`-Restpfade:** `add_missing_years()` bestimmt die Claim-Gruppierung direkt
  über `match(x, x)` statt eines getrennten `unique()`-Durchlaufs; `add_columns()` und
  `add_indexed_columns()` kumulieren gruppiert über `.sicr_grouped_cumsum2()` und behandeln
  Nullwerte sowie `Entry_*`-Spalten mit vektorisierten Masken statt `ifelse()`/`lag()` (bei
  nicht endlichen Werten oder Null-Faktoren bleibt der `ifelse()`-Zweig aktiv);
  `add_columns()`, `add_indexed_columns()` und `filter_large_claims()` überspringen
  Sortierungen, wenn die Reihenfolge bereits der Zielreihenfolge entspricht;
  `reduce_data()` erkennt nicht zusammenhängende `Claim_id`-Gruppen (mehrere `Origin_year`
  je `Claim_id`) über `anyDuplicated(ids[starts])` und gruppiert sie exakt wie das Paket.
  Attributreihenfolge, Warnungen und Paket-Fallbacks bleiben erhalten.

`tests/methode/test-M14-Restpfade.R` prüft in drei Blöcken (30 Erwartungen im Quelltext,
64 Laufprüfungen) die `claims_data_ok()`-Parität samt Meldungen für gültige und ungültige
Eingaben (inklusive Dubletten, falscher Typen, `NA`, doppelter Namen und Unterklassen), die
Null-/Faktor-, All-`NA`-Reserve-ohne-`Origin_year`-Zeile- und Mehr-`Origin_year`-Randfälle der
`prepare_data()`-Schnellpfade sowie den exakten, begrenzten und rücksetzbaren Case-Key-Cache.

**Can-fail:** Sieben Mutanten in Scratch-Kopien werden alle erkannt (jeweils fehlschlagende
Erwartungen): entfernte Dublettenprüfung im `claims_data_ok()`-Schnellpfad (1), zurückgesetzte
Erkennung nicht zusammenhängender Gruppen in `reduce_data()` (1), entfernter Null-Reset für
`-0`-Zahlungen in `add_indexed_columns()` (1), entfernte Cumsumme im
`.sicr_grouped_cumsum2()`-Schnellzweig (4), entfernter Cache-Treffer in `.m2_case_key()` (2),
Cache-Rückgabe ohne `identical()`-Vergleich (7) sowie erzwungene numerische
`NA_real_`-Entry-Lags bei logischem `Ind_*_reserve` (2).

**Messung vorher/nachher** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64; `a5caad3` gegen Branch; getrennte R-Prozesse mit Aufwärmlauf und geleerten Memo-/Template-/Case-Key-Caches; paralleler `cl1`-Legacy-Lauf auf einem der zwei Kerne, Hostlast ca. 2,1–3,5):
- **Standardlauf (`sicr_benchmark_lauf()`, 3 ABBA-Paarrunden mit wechselnder Reihenfolge):**
  `full` Basis-Median 9,126 s (10,552/9,126/8,758 s) → Branch 8,622 s (9,769/8,622/7,937 s),
  Median **−5,5 %** (Paare −7,4/−5,5/−9,4 %, Paar-Median −7,4 %); die Benutzer-CPU-Zeit
  (ohne Wartezeit durch Hostkonkurrenz) sinkt im Median von 8,657 → 8,102 s (−6,4 %, Paare
  −3,5/−9,7/−8,4 %). Eine erste 3-Paar-Runde mit Basis jeweils zuerst ergab 11,074 → 9,238 s
  Median (−8,6 %, Paare −8,6/−6,6/−20,2 %) bei höherer Last. `minimal`: 5 ABBA-Paarrunden
  ergeben bei der stabileren Benutzer-CPU-Zeit 2,371 → 2,325 s (−1,9 %; Basis
  2,600/2,375/2,349/2,344/2,371 s, Branch 2,314/2,350/2,507/2,267/2,325 s); die
  Wanduhr-Mittelwerte schwanken unter Hostlast stark (2,623 → 2,695 s Median, Einzelpaare
  −53/+2,7/+17,6/−7,5/+29,5 %), die kleinen Restpfade liegen dort im Rauschen.
- **Direkte Mikromessungen (Median, gleiche Hostlast):** `sicr_prepare_data()` `full`
  129,8 → 100,8 ms je Aufruf (−22,3 %); Case-Schlüssel `.m2_case_key()` für die `full`-Prep-
  Eingaben 8,2 → unter 0,1 ms (Cache-Treffer); `claims_data_ok()` `full` 71,6 → 6,85 ms
  (−90,4 %). Auf `minimal` sind die Posten klein: `prepare_data()` 7,1 → 7,1 ms, Case-Key
  0,14 → unter 0,1 ms, `claims_data_ok()` 1,55 → 0,20 ms.
- **Bitgleichheit:** Standardbericht (`sicr_benchmark_lauf()` `minimal`/`full`, ohne Zeiten)
  sowie `.Random.seed` sind `identical()` und `serialize(..., version = 2L)`-bitgleich zu
  `a5caad3` (gespeicherte RDS-Referenzen außerhalb des Repos); die versionierten CSVs
  `ergebnisse/methode_geschwindigkeit_*` bleiben unverändert die Schritt-1-Basismessung.

### Gemeinsamer sicr()-Setup-Kontext (Issue #63, Schritt 15)

Der verbleibende hohe Roadmap-Punkt **vollständiger gemeinsamer `sicr()`-Setup-Kontext**
aus den Szenario-/Stichtags-/Backtest-Schleifen ist in `methode/Simulation.R`, `M2.R` und
`M5.R` umgesetzt; `sicr` 1.1.1, paperkonforme Defaults, Methodenregeln, Seeds/RNG,
Attribute/Dimnames und versionierte Ergebnis-CSVs bleiben unverändert:

- **Ein gemeinsames Kontextobjekt:** `.sicr_setup_context_new()` hält die deterministischen
  Setup-Bausteine des `sicr()`-Prefix getrennt und begrenzt (je Baustein höchstens 8
  Einträge, `pools_info` einen Eintrag, ältester Eintrag weicht):
  `validation` (alle wirksamen Validierungsfelder, `pools`-Attribute und
  `large_claims_list`-Attribute), `pools_info` (Tailgrenzen, Reserveklassenzahl und
  `pools2matrix()`), `history_matrix`, `prepare_ibnr` (Large-Claims-Liste, Jahre, Exposure,
  IBNR-Pools), `annuities` (aktive und künftige Annuitätenzahlungen/-wahrscheinlichkeiten
  samt wirksamen Flags) sowie `xl` (XL-Indizes und `.xl_prepare_state()`-Zustand). Der
  Schlüssel jedes Bausteins umfasst genau seine wirksamen Felder und vergleicht strikt
  (`identical(..., num.eq = FALSE, single.NA = FALSE, attrib.as.set = FALSE)`), sodass
  unveränderte Bausteine wiederverwendet und nur geänderte Felder neu gebaut werden.
  `.sicr_setup_context_stats()` weist Treffer/Fehlschläge je Baustein aus.
- **Einbindung ohne Verhaltensänderung:** `sicr_batch()`, `sicr_scenario_run()`,
  `sicr_scenarios()`, `.m5_variant_series()`, `sicr_tail_scenario_run()`,
  `sicr_tail_scenarios()`, `sicr_tail_scenario_calibration()` und
  `sicr_tail_scenario_timeseries()` nehmen optional einen `context` entgegen (die
  Szenario-/Kalibrierungs-/Zeitreihen-Hüllen legen je Aufruf einen frischen Kontext an und
  teilen ihn über ihre Varianten). Die gebaute Kontext-Hülle setzt dieselben gepatchten
  Realisations-/Ausgabeteile ein und lädt nur die Bindings aus dem Kontext; jede Warnung
  oder jeder Fehler in einem Baustein verwirft den Kontexttreffer und läuft unverändert
  durch den bisherigen `sicr_batch()`-Pfad, damit Warnungs-/Fehlerreihenfolge und
  `conditionCall` bitgleich bleiben. Eigene `sim_fun`-Hooks (auch mit geändertem Prefix
  und leerer Umgebung), `pools_list`, `ibnr_prepared_list`, `progress`/`summary` und
  nicht unterstützte Hüllen umgehen den Kontext; der Kontextpfad verlangt, dass die
  Ausdrücke vor der Realisationsschleife exakt dem `sicr`-Prefix entsprechen. Der
  Paket-Namespace bleibt unberührt.
- **Strikte effektive Case-Cache-Schlüssel:** `.m2_case_effective_key()` übergibt die
  wirksamen Eingabelisten direkt an den Case-Cache; `.m2_identical_exact()` vergleicht sie
  bitweise/attributreihenfolgegenau wie die früheren `serialize(..., version = 2L)`-Bytes,
  ohne den großen `claims_data`-Block je Variante erneut zu serialisieren. Auch der
  `.m2_case_key()`-Cache vergleicht strikt.
- **Nichtlineare Tail-Pools im schnellen Pfad:** `sicr_generate_pools()` akzeptiert ein
  optionales `tail_factor = NULL`; `M5` übergibt die nichtlineare Tail-Funktion direkt an
  den lokalen Fast-Path statt über eine Umgebungs-Patch-Kopie von `sicr::generate_pools`
  zu laufen. Das Ergebnis ist inklusive `serialize(..., version = 2L)` bitgleich zur
  Paketfunktion; `sicr` 1.1.1 selbst bleibt unverändert.

`tests/methode/test-Setup-Kontext.R` prüft in sechs Blöcken (91 Erwartungen im Quelltext,
171 Laufprüfungen) die Bitgleichheit von `sicr_batch()` und aller Szenario-Hüllen mit/ohne
Kontext samt exaktem RNG-Zustand, die Komponenten-Wiederverwendung und gezielte Neuberechnung
nur geänderter Felder (Tail-Form, Sterblichkeit), Randfälle ohne Rückversicherung/aktive/
künftige/leere Annuitäten, Warnungs-/Fehler-`conditionCall`- und RNG-Parität mit
Paket-Fallback ohne Warnungs-Cache, das Umgehen des Kontexts bei `pools_list` und eigenen
Hooks einschließlich eines Hooks mit geändertem Prefix und leerer Umgebung, die exakte
Gleichheit des schnellen nichtlinearen `sicr_generate_pools()`-Pfads zum
Paketpfad (`power`/`exponential`, `minimal`/`full`) sowie die strikten effektiven
Case-Key- und Kontext-Schlüssel (0/−0, Attributreihenfolge).

**Can-fail:** 10 Mutanten in Scratch-Kopien werden alle erkannt (jeweils fehlschlagende
Erwartungen): Deaktivieren des Kontextpfads in `sicr_batch()`, Sterblichkeit im
Validierungs- und Annuitätenschlüssel, Pools im `pools_info`-Schlüssel, Large-Claims-Liste
im `prepare_ibnr`-Schlüssel, Cachen einer warnenden Kontextkomponente, Ignorieren des
übergebenen `tail_factor` im schnellen `generate_pools()`-Pfad, geschwächte strikte
Vergleiche in Case-Cache und Kontext sowie Ignorieren des Prefix-Vergleichs für eigene
Hooks.

**Messung vorher/nachher** (2026-12-18 UTC, R 4.6.2, `sicr` 1.1.1, Linux aarch64; `1279bfa`
gegen Branch; getrennte R-Prozesse mit Aufwärmlauf und geleerten Memo-/Template-/Case-Key-
Caches; Hostlast siehe Rohwerte):

- **Standardlauf (`sicr_benchmark_lauf()`, 6 Paare in wechselnder Basis-/Branch-Reihenfolge, Aufwärmlauf und geleerte Memo-/Template-/Case-Key-Caches):** `full` Benutzer-CPU-Zeit Median 7,941 s (Basis 7,870–8,252 s) → 7,572 s (Branch 7,475–8,019 s), **−4,6 %**; die sechs Paare ergeben −2,8/−4,9/−4,4/−4,2/−3,8/−8,9 %, Paar-Median **−4,3 %**. Die Wanduhrzeit ist unter Hostlast (ca. 2,4–3,6) erwartungsgemäß stärker verrauscht: Paar-Median −5,9 % (−16,1/−7,3/−1,7/+11,5/−4,6/−8,6 %), Median der Rohwerte 8,407 → 8,218 s (−2,2 %). `minimal` (3 Paare): Benutzer-CPU 2,400 → 2,334 s (−2,7 %, Paare −1,9/−1,6/−3,4 %), Paar-Median Wanduhr −5,7 % (Rohmedian 2,619 → 2,421 s, −7,6 %).
- **Direkte Mikromessung nichtlinearer Pool-Tails (Median je Aufruf, 5 Wiederholungen, `full` 21.181 Zeilen, `minimal` 450 Zeilen):** `power 2` `full` 0,4340 → 0,0240 s (**18,1×**), `exponential 0,1` `full` 0,3900 → 0,0160 s (**24,4×**); `minimal` `power 2` 0,0810 → 0,0170 s (4,8×), `exponential 0,1` 0,0310 → 0,0090 s (3,4×), jeweils `identical`/`serialize` bitgleich zum Paketpfad (Rohwerte hostlastabhängig).

- **Bitgleichheit:** `sicr_benchmark_lauf()` `minimal`/`full` ohne Zeiten sowie
  `.Random.seed` sind `identical()` und `serialize(..., version = 2L)`-bitgleich zu
  `1279bfa`; die versionierten CSVs `ergebnisse/methode_geschwindigkeit_*` bleiben
  unverändert die Schritt-1-Basismessung.

### Abschlussbilanz und Legacy-Vergleich (Issue #63, Abschluss)

Die Abschlussmessung fasst den Endstand `8e50392` (nach PR #78) gegen die PR-#56-Basis
`a6908f6` und den Issue-#63-Ausgangspunkt `66c84d3` zusammen. Aufbau: R 4.6.2, `sicr` 1.1.1,
Linux aarch64, Seed 12345, Standardbericht `sicr_benchmark_lauf()` für `minimal` und `full`,
getrennte R-Prozesse, Aufwärmlauf, geleerte Memo-/Template-/Case-Key-Caches, alternierende
ABBA-Paare. Absolute Zeiten sind hostabhängig; maßgeblich sind die paarweisen Prozente.

- **Gesamtgewinn (`minimal` / `full`):** gegen `a6908f6` Median 15,7597 → 2,2296 s
  (**−85,9 %**, 7,1×) bzw. 58,2039 → 8,5252 s (**−85,4 %**, 6,8×); gegen `66c84d3`
  6,4371 → 2,0527 s (**−68,1 %**, 3,1×) bzw. 30,8902 → 7,9424 s (**−74,3 %**, 3,9×);
  Paar-Mediane −85,9/−85,4 % bzw. −68,3/−73,7 %.
- **Komponenten (PR #56 → Endstand, `minimal` / `full`):** Prozess −73,0/−80,0 %,
  Bootstrap −87,6/−81,9 %, Szenarien −89,4/−86,4 %, Diagnose −25,0/−59,7 %,
  Backtest −88,4/−86,8 %; gegen `66c84d3` Prozess −33,3/−55,1 %, Bootstrap −78,2/−78,3 %,
  Szenarien −80,4/−76,3 %, Diagnose −26,2/−64,9 %, Backtest −62,6/−71,5 %.
- **Legacy-`sicr` 1.1.1 direkt (gleiche Eingaben/Seeds, alle `identical`/`serialize` TRUE):**
  `prepare_data()` `minimal` 0,1312 → 0,0060 s (−95,4 %), `full` 0,4248 → 0,0888 s (−79,1 %);
  `generate_pools()` 0,0243 → 0,0053 s (−78,2 %) / 0,1434 → 0,0110 s (−92,3 %);
  `sicr()` n = 5/2 0,1530 → 0,0400 s (−73,9 %) / 0,4610 → 0,1190 s (−74,2 %);
  `sicr_series()` n = 5/2 0,2500 → 0,0320 s (−87,2 %) / 0,6580 → 0,3500 s (−46,8 %).
- **Regressionsfreiheit und Tests:** Standardbericht/Serialisierung/`.Random.seed` bitgleich
  gegen beide Basen; 24/24 Mehrseed-Fälle (`minimal`/`full` × drei Seeds × vier Varianten)
  identisch zu `sicr::sicr(n = 1)`; volle Suite 255/255, Wächterprüfungen ok, Node 11/11;
  `Rprof()` (10 ms) `full` 33,00 → 8,38 s (−74,6 %), `minimal` 7,29 → 2,59 s (−64,5 %) gegen
  `66c84d3`; Defaults, `sicr`-Namespace und Ergebnis-CSVs unverändert.
- **Ehrliche Einordnung:** Die Einzel-PR-Tabelle mit allen Messwerten und Rauschhinweisen
  steht in [`doku/ERGAENZUNGEN.md`](../doku/ERGAENZUNGEN.md#gesamtbilanz-der-geschwindigkeits-prs-issue-5563);
  PR #78 bleibt mit `full` Benutzer-CPU −4,6 % knapp unter seinem 5-%-Ziel (Wanduhr-Paar-Median
  −5,9 % unter Hostlast), lieferte aber den gemeinsamen `sicr()`-Setup-Kontext und 18,1×/24,4×
  schnellere nichtlineare Pool-Tails. Die vollständige deutsche Abschlusszusammenfassung
  mit allen Einzel-PRs wird auf Issue #58 veröffentlicht.

## Eingabe- und Annahme-Prüfung sowie Reconciliation (Punkt 4)

`source("methode/Validierung.R")` lädt die dünne Validierungsschicht auf unverändertem `sicr` 1.1.1:
**`sicr_validate(base, report = NULL, tolerance = 1e-8)`** und
**`sicr_validation_write(validation, output_dir = "ergebnisse", prefix = "validierung", suffix = NULL)`**.
`sicr_validate()` verändert `base` nicht, korrigiert keine Eingaben und ändert keine Defaults; es meldet
jeden Befund als Zeile im maschinenlesbaren Bericht der Klasse `sicr_validation_report`:

- `checks`: `data.frame` mit `check`, `area`, `severity` (`error`, `warning` oder `info`), `passed`,
  `observed`, `expected` und `message`; jede Zeile ist ein Prüfpunkt, kein Abbruch und keine stille
  Korrektur. `valid`/`ok` sind `TRUE`, wenn kein `error`-Prüfpunkt fehlschlägt; `all_passed` ist nur `TRUE`,
  wenn auch alle `warning`-Prüfpunkte bestehen; `n_checks`, `n_errors`, `n_warnings` zählen die Zeilen.
- `metadata`: `first_orig_year`, `last_orig_year`, `threshold`, `min_rv_priority`, `M = start_of_tail - 1`,
  `T = end_of_tail`, `report_included`, `tolerance` und die Abgrenzung `note` (VaR/TVaR/Quantile sind nicht
  additiv und werden nicht addiert).
- **Jahreszuordnung (`area = "jahreszuordnung"`)**: `claims_data` hat ganzzahlige Jahre, je `Claim_id`
  genau ein `Origin_year`, eindeutige `(Claim_id, Calendar_year)`-Paare, `Origin_year <= Calendar_year <=
  last_orig_year` und je Schaden aufsteigende Kalenderjahre; `historic_indices$Calendar_year` ist streng
  aufsteigend, lückenlos und beginnt spätestens bei `first_orig_year` und endet bei `last_orig_year`;
  `exposure` und `reinsurance` sind streng aufsteigend und enthalten genau `first_orig_year:last_orig_year`;
  `index_year` ist ein ganzes Jahr zwischen dem ersten historischen Indexjahr und dem letzten zuzüglich
  250 Jahren.
- **Exposure-Vollständigkeit (`area = "exposure"`)**: `exposure` enthält genau die Jahre
  `first_orig_year:last_orig_year` ohne Dubletten und ohne zusätzliche Jahre, mit endlichen positiven
  Werten. `exposure = NULL` bleibt ausdrücklich zulässig (dann nimmt `sicr` wie bisher eine konstante
  Exposure von 1 an; der Default bleibt unverändert) und wird als `info`-Zeile dokumentiert.
- **G gegen RV-Priorität (`area = "g_vs_rv"`)**: `Priority` und `Limit` müssen endlich und nichtnegativ
  sein. Für aktive XL-Jahre (`Limit > 0`) muss `G = threshold` unter der minimalen Priorität liegen
  (Paper D.2.2, Empfehlung „sollte“); Jahre ohne XL (`Limit = 0`, etwa mit `Margin_type = "none"`) werden
  nicht als Priorität gewertet. Ein Verstoß wird als `warning` mit der beobachteten minimalen Priorität
  und ihrem `Origin_year` gemeldet und nicht korrigiert. Zusätzlich werden fehlende `Limit`-Spalten
  (`E-F07`) und AAD/AAL-Spalten (von `sicr` 1.1.1 nicht angewendet) als `error` gemeldet.
- **M/T-Konsistenz (`area = "m_t"`)**: `start_of_tail` und `end_of_tail` sind ganze Zahlen mit
  `3 <= start_of_tail <= end_of_tail` (`M = start_of_tail - 1`) und `end_of_tail <= 250` (Zukunftshorizont
  von `sicr`). Bei aktiver künftiger Rentenprognose (`pool_of_annuities` mit Zeilen, `age_shift` und
  `mortality`) warnt die Prüfung bei `end_of_tail > 121`, weil neue Renten bis Abwicklungsjahr
  `end_of_tail + 129` reichen und den 250-Jahres-Horizont überschreiten können.
- **Bestehende Eingabeprüfungen (`area = "eingabe"`)**: `sicr::claims_data_ok()`,
  `sicr::historic_indices_ok()`, `sicr::exposure_ok()`, `sicr::pool_of_annuities_ok()`,
  `sicr::active_annuities_ok()`, `sicr::age_shift_ok()`, `sicr::mortality_ok()`, `sicr::indices_ok()` auf
  den über `sicr::expand_historic_indices()` und `sicr::add_transition_factor()` erweiterten Indizes sowie
  `sicr::reinsurance_ok()` werden unverändert aufgerufen; ihre Konsolenmeldungen landen im
  `message`-Feld, nicht auf der Konsole. `area = "parameter"` prüft zusätzlich die direkt vom Standardlauf
  benötigten Parameter (`first_orig_year`, `last_orig_year`, `threshold`, `reserve_classes`,
  `expected_year_of_growing_large`, `index_gross_future`/`index_re_future`, Ausreißergrenzen,
  `years_for_pools`/`years_for_ibnr_pools` und unbekannte Felder).
- **Reconciliation (`area = "reconciliation"`)**: nur mit übergebenem `report` aus
  `sicr_standard_report()` prüft `sicr_validate(base, report)` je Zeile `gross = ceded + net` sowie
  `ceded = ceded_xl + ceded_quota` in `process_realisations` und `parameter_realisations`, `gross = ceded
  + net` in den Mittelwerten `risk_measures`/`process`, `parameter_bootstrap` und `scenario_ensemble`.
  Die relative Toleranz bezieht sich auf `max(1, |links|, |rechts|)` und ist standardmäßig `1e-8`; fehlende
  Tabellen/Spalten, leere Tabellen oder nicht endliche Werte sind `error`. Die nicht additiven
  VaR/TVaR-/Quantilgrößen werden bewusst nicht addiert; `note` hält das fest.
- **Standardlauf**: `sicr_standard_report()` ruft `sicr_validate(base)` vor dem Aufbau der Pools und jeder
  Simulation auf. Ein `error` bricht mit `"Eingabevalidierung fehlgeschlagen: ..."` ab; Warnungen bleiben
  im Bericht. Nach dem Lauf wird `sicr_validate(base, report = report)` als `report$validation` und in
  den `metadata`-Feldern abgelegt; `sicr_standard_write()` schreibt die Prüfzeilen als
  `<prefix>_validation[_<suffix>].csv`. `sicr_validation_write()` schreibt für Einzelläufe
  `<prefix>_checks[_<suffix>].csv` und `<prefix>_metadata[_<suffix>].csv`.
- **Messung (R 4.3.3, `sicr` 1.1.1, 2026-12-15 UTC)**: `Rscript skripte/methode_validierung.R minimal`
  und `... full` prüfen die Beispielbasis mit `n = 1`, `n_boot = 1`, `n_scenario = 1`, Seed 12345. Beide
  Datensätze bestehen 43 Prüfungen (36 Eingabe-/Annahme-Prüfungen vor dem Lauf, davon 11 `eingabe`,
  12 `parameter`, 5 `jahreszuordnung`, 4 `m_t`, 2 `exposure`, 2 `g_vs_rv`; nach dem Lauf 7
  `reconciliation`-Prüfungen), ohne Fehler oder Warnungen; die Beispielbasis hat `G = 400.000` unter der
  minimalen aktiven RV-Priorität `500.000`, `M = 16`, `T = 50`. Die Messlauf-Tabellen stehen unter
  `ergebnisse/methode_validierung_checks_{minimal,full}.csv` und
  `ergebnisse/methode_validierung_metadata_{minimal,full}.csv`; die Standardlauf-Tabellen unter
  `ergebnisse/methode_standard_validation_{minimal,full}.csv` mit denselben 43 bestandenen Prüfungen und
  den `validation_*`-Metadatenfeldern. Die Laufzeit des kleinen Validierungs-Messlaufs inklusive
  Standardlauf und Reconciliation beträgt in der Messsitzung 2,9 s (`minimal`) bzw. 5,8 s (`full`).

## End-to-End-Validierung mit synthetischer Wahrheit (Punkt 2)

`source("methode/E2E.R")` lädt eine dünne Validierungsschicht auf unverändertem `sicr` 1.1.1,
die den Standardlauf (`Standard.R`) und die vorhandene Kette aus Datenaufbereitung, Pools,
Prozessrealisationen und Rückversicherung gegen einen bekannten Daten erzeugenden Prozess prüft:

- **`sicr_e2e_simulate()`** erzeugt einen synthetischen Bestand: je Anfalljahr `n_per_year`
  Schäden, Zahlungen je Abwicklungsjahr unabhängig Gamma-verteilt mit bekannten Erwartungswerten
  `means`, deterministische erwartete Restreserve, alle Schäden werden durch die hohe Reserve in
  Abwicklungsjahr 1 groß, Quote-Rückversicherung ohne XL, Indizes ohne Inflation. Alte Jahrgänge
  (`history_years`, `history_per_year`) füllen die Pools, ohne simuliert zu werden. Die nach
  `last_orig_year` austretenden Zahlungen werden ausgeblendet und als bekannte Wahrheit
  (`truth`, `truth_views` für brutto/zediert/netto, `total_truth`, `expected_future_total`)
  zurückgegeben.
- **`sicr_e2e_normalize_base()`** sortiert die Eingabetabellen stabil nach ihren Schlüsseln
  (`claims_data`: `Origin_year`, `Claim_id`, `Calendar_year`; `historic_indices`/`exposure`/
  `reinsurance` nach Jahr; Renten-/Sterbetafeln nach ihren Schlüsseln). Fehlende Spalten bleiben
  unangetastet, damit die vorhandenen Eingabeprüfungen den Fehler melden. `sicr_e2e_report()`
  wendet die Normalisierung vor `sicr_standard_report()` an; Defaults und Methoden bleiben
  unverändert.
- **`sicr_e2e_permutation_check()`** vergleicht den normalisierten Standardlauf mit zeilenweise
  gemischten Eingabetabellen (einzeln und gemeinsam) über den vollständigen Bericht ohne das
  Laufzeit-Attribut (`n`, `n_boot`, `n_scenario`, Seeds identisch).
- **`sicr_e2e_failure_check()`** injiziert die elf Fälle aus `sicr_e2e_failure_cases()`
  (fehlende Spalte, doppelter Schlüssel, Kalenderjahr vor Anfalljahr, leere Schäden,
  fehlende/doppelte Jahre in Exposure oder Indizes, fehlendes RV-Jahr, fehlende Renten-Spalte,
  ungültige Einheit/Schwelle; eigene Fälle sind über `cases` möglich) und prüft, dass der
  Standardlauf mit der erwarteten Meldung abbricht, statt still zu korrigieren.
- **`sicr_e2e_calibration()`** wiederholt den synthetischen DGP (`R` Datensätze mit Seeds
  `seed + r - 1`), schickt jeden durch die Prozesskette (`sicr_e2e_process()`, Seeds
  `process_seed + r - 1`) und berechnet je Sicht (brutto/zediert/netto) Bias
  `mean(y) - truth`, zentrale Intervallüberdeckung (Typ-7-Quantile wie `risk_measures()`) für
  wählbare Level sowie den SBC-Mittelrang `(sum(y < truth) + 0.5 * sum(y == truth)) / n`.
  `metadata$all_within_mc` prüft alle Kennzahlen gegen die Monte-Carlo-Streuung (`|z| <= mc_z`,
  Standard 2). `sicr_e2e_process()` und `sicr_e2e_report()` stellen den Sitzungs-Zufallsseed wieder
  her.

Aufruf aus der Repo-Wurzel:

```sh
Rscript skripte/methode_e2e.R        # Standard: R = 16, n = 150
Rscript skripte/methode_e2e.R 4 50   # kleiner Lauf
```

### Messung End-to-End-Validierung

Aufruf `Rscript skripte/methode_e2e.R 16 150` (Seeds 1 und 1000, `n_per_year = 3`,
`history_years = 5`, `history_per_year = 20`, Anfalljahre 2021–2024, `duration = 4`,
`means = c(300, 200, 120, 60)`, `shape = 4`, `threshold = 200`, `quota_share = 0.2`,
R 4.3.3, `sicr` 1.1.1, 2026-12-15 UTC); Laufzeit 61,09 s:

| Sicht | Bias | MC-Streuung | z | innerhalb MC |
|---|---:|---:|---:|---|
| brutto | 77,32 | 60,52 | 1,28 | ja |
| zediert | 15,46 | 12,10 | 1,28 | ja |
| netto | 61,85 | 48,41 | 1,28 | ja |

| Level | Abdeckung (je Sicht gleich) | MC-Streuung | z | innerhalb MC |
|---:|---:|---:|---:|---|
| 0,50 | 0,500 | 0,125 | 0,00 | ja |
| 0,90 | 0,875 | 0,075 | −0,33 | ja |
| 0,95 | 0,875 | 0,054 | −1,38 | ja |

SBC-Mittelrang je Sicht 0,434 (MC-Streuung 0,072, z = −0,91, innerhalb MC). Die
Permutationsprüfung (2 Permutationen × 4 Tabellen plus 2 kombinierte Fälle) meldet alle 10 Fälle
gleich, die Failure-Injection alle 11 Fälle mit erwarteter Meldung erkannt. Die Tabellen stehen
unter `ergebnisse/methode_e2e_{bias,coverage,sbc,replicates,coverage_detail,permutation,failures,metadata}.csv`.

**Grenzen.** Die Validierung ist ein synthetischer Smoke-/Kalibrierungslauf, keine Kalibrierung
auf Realbeständen: Der DGP kennt nur unabhängige Gamma-Zahlungen, deterministische Reserven,
sofortige Großschaden-Einstufung, Quote-RV und Null-Inflation; XL-Rückversicherung, Renten,
Inflation und eine über `last_orig_year` hinausgehende Indexhistorie sind nicht abgedeckt. Die
Reihenfolgeunabhängigkeit gilt für die kanonische Normalisierung durch `sicr_e2e_normalize_base()`;
rohes `sicr` 1.1.1 bleibt an mehreren Stellen positionsabhängig (B-F01, C-F03, D-F03/E-F02), und
`bootstrap_claims()` zieht Einheiten in Eingabereihenfolge, weshalb ein roh gemischter
`claims_data` das Bootstrap-Mittel vor der Normalisierung verändert. Die Überdeckungsprüfung nutzt
empirische Typ-7-Quantile und `|z| <= mc_z`; mit kleinem `R` ist ihre Trennschärfe begrenzt.

## M1 — Verteilung und Risikomaße ausweisen

`source("methode/M1.R")` lädt drei Funktionen:

- **`sicr_realisations()`** ruft `sicr_batch()` mit den gekoppelten Seeds
  `seed, seed + 1, ..., seed + n - 1` auf; jede Realisation entspricht exakt
  `sicr(n = 1, seed = seed - 1 + i)` (entsprechend `sicr_series()`), das Setup
  läuft aber nur einmal. Zurückgegeben werden
  `totals` je Realisation (`gross`, `ceded`, `net`, `ceded_xl`, `ceded_quota`), Summen je
  Anfalljahr (`by_origin_year$gross/ceded/net`, einschließlich der IBNR-Zeilen) und je Kalenderjahr
  (`by_calendar_year$gross/ceded/net`) sowie Laufzeit und Seed-Bereich. Die Summen je Realisation
  sind Bruttozahlungen, RV-Anteil und Netto = Brutto − RV-Anteil.
- **`risk_measures(x, probs, reference, n_boot, seed)`** liefert Mittelwert, VaR als empirisches
  Quantil (Typ 7), TVaR als Mittel der Werte `>= VaR`, die Unterdeckungswahrscheinlichkeit
  `P(x > reference)` (Standard `reference = mean(x)`, für eine konkrete Reserve oder ein Best
  Estimate explizit übergeben) und den Monte-Carlo-Fehler. Der Fehler des Mittelwerts ist
  `sd(x) / sqrt(n)`, der Fehler der Unterdeckungswahrscheinlichkeit ist binomial; die Fehler von
  VaR und TVaR werden mit einem nichtparametrischen Bootstrap (`n_boot`, fester Seed) geschätzt.
  Der Zufallsseed der Session wird nach dem Aufruf wiederhergestellt.
- **`sicr_risk_report(realisations, views = c("gross", "ceded", "net"), ...)`** wendet
  `risk_measures()` auf die Gesamtsichten an. `reference` kann `NULL` (Mittel je Sicht), ein
  Skalar oder ein benannter Vektor sein.

Beispiel:

```r
source("methode/M1.R")
r <- sicr_realisations(n = 100, large_claims_list = large_claims_list,
                       first_orig_year = 1989, last_orig_year = 2023,
                       pools = pools, indices = indices, history = history,
                       progress = FALSE)
risk_measures(r$totals$gross, reference = best_estimate)
sicr_risk_report(r, views = c("gross", "net"))
```

### Messung auf den Beispieldaten

Aufruf aus der Repo-Wurzel (Seed 12345, vollständige Beispielkonfiguration inklusive Exposure,
Renten, Sterbetafel und Rückversicherung):

```sh
Rscript skripte/methode_m1.R minimal 50
Rscript skripte/methode_m1.R full 10
```

Gemessen am 2026-12-14 UTC in einer R-4.3.3-Sitzung mit `sicr` 1.1.1 (Rundung auf eine Nachkommastelle;
VmHWM ist der Spitzen-RSS des Prozesses inklusive Paketstart):

| Datensatz | Schäden (bekannt + IBNR) | n | Laufzeit Schleife | R-Objekt | R `max used` | Prozess VmHWM |
|---|---|---:|---:|---:|---:|---:|
| `minimal` | 15 + 1 | 50 | 3,83 s (gesamt 3,95 s) | 0,36 MB | 75,6 MB | 174,1 MB |
| `full` | 788 + 43 | 10 | 5,74 s (gesamt 5,90 s) | 0,12 MB | 272,7 MB | 448,0 MB |

Die Laufzeit wächst linear mit `n`; pro Realisation kostete `minimal` rund 0,08 s und `full` rund
0,57 s. Der Rückgabewert ist linear in `n` und der Zahl der Anfalljahre (Kalendersummen: `n × 250`).

Der `risk_measures()`-Fehler ist nur die Monte-Carlo-Unsicherheit der Simulation bei festen Pools,
Parametern und Modell. Die getrennte Parameter- und Modellunsicherheit setzt der zweite Schritt um.

### M1 zweiter Schritt: äußerer Bootstrap und Szenario-Ensemble

`source("methode/M1b.R")` lädt aufbauend auf `M1.R` und `M2.R` drei Funktionen:

- **`bootstrap_claims(claims_data, pool_of_annuities = NULL, active_annuities = NULL, seed = 12345L, unit = "claim")`**
  zieht historische Schäden als Einheiten mit Zurücklegen. Mit `unit = "claim"` (Default) ist die
  Resampling-Einheit der Schaden; seine Schadenjahre bleiben zusammen. Mit
  `unit = "calendar_year"` werden ganze Kalenderjahr-Kohorten des Anfalljahres (`Origin_year`)
  gezogen: alle Schäden desselben Anfalljahres kommen gemeinsam mit Zurücklegen in die Stichprobe,
  ihre vollständige Schadenhistorie bleibt erhalten. `Origin_year` ist das Kalenderjahr des Schadens
  und ordnet jeden Schaden eindeutig genau einer Kohorte zu; eine Gruppierung nach der Spalte
  `Calendar_year` würde dagegen Schäden über Jahre zerschneiden. Die über `Claim_id` verknüpften
  Renten in `pool_of_annuities` und `active_annuities` werden je Ziehung mitvervielfacht und auf neue
  eindeutige `Claim_id`s gemappt. Zurückgegeben werden `claims_data`, `pool_of_annuities`,
  `active_annuities`, `claim_ids` (Ziehung, `source_unit`, Quell-Claim, neuer Claim), `units` (Ziehung,
  `source_unit`, Zahl der Schäden je Ziehung), `unit`, `seed`, `n_units`, `n_claims`,
  `n_distinct_source_claims` und `n_distinct_source_units`; der Sitzungs-Zufallsseed wird
  wiederhergestellt. Bei `calendar_year` ist `n_claims` die Gesamtzahl gezogener Schäden (nicht die
  Zahl der Einheiten) und `claim_ids$draw` der Index der Kohortziehung.
- **`sicr_bootstrap(base, n_boot = 10L, n = 10L, seed = 12345L, process_seed = seed, level = 0.95, progress = FALSE, unit = "claim")`**
  baut je Bootstrap-Replikation über `sicr_scenario_build()` Pools, Liste der bekannten Schäden und
  Historie aus den neu gezogenen Schäden neu; die IBNR-Erwartung wird über `prepare_ibnr()`/`sicr()`
  ebenfalls aus den neu gezogenen Schäden geschätzt (also auch die Anzahlen). `unit` wird an
  `bootstrap_claims()` durchgereicht (`"claim"` oder `"calendar_year"`). Danach zieht sie `n`
  Prozessrealisationen mit denselben Prozessseeds `process_seed .. process_seed + n - 1`
  für alle Replikationen (gekoppelte Zufallszahlen); die Ziehungsseeds sind `seed .. seed + n_boot - 1`.
  Zurückgegeben werden je Replikation `replicates` (Ziehungsseed, Zahl der Quell-Schäden, bekannte
  Schäden, erwartete IBNR-Schäden, Poolzeilen, Brutto-/RV-/Netto-Kennzahlen), die langen
  `realisations`, eine `parameter_summary` (Spanne der Kennzahlen über die Replikationen), die
  Seed-Bereiche und die verwendete `unit`. Exposure, Indizes, Sterbetafel, `age_shift` und
  Rückversicherung bleiben fest.
- **`sicr_uncertainty_report(base, n, n_boot, n_scenario, seed, process_seed, scenario_seed, level, probs, scenarios, n_boot_mc, progress, unit = "claim", cache = NULL)`**
  weist die drei Unsicherheitsquellen **getrennt** aus und addiert sie nicht zu einer Gesamtzahl:
  `process` (feste Pools/Parameter, `sicr_risk_report()` auf `sicr_realisations()`),
  `parameter_bootstrap`/`parameter_summary` (äußere Schaden-Bootstrap-Schleife aus
  `sicr_bootstrap()`, mit `unit` als Resampling-Einheit) und
  `scenario_ensemble`/`scenario_tornado` (Szenario-Ensemble aus `M2.R`,
  standardmäßig `sicr_scenario_grid()` über G, M, T, Reserveklassen, Historienfenster, Indexierung und
  Ausreißergrenzen). `metadata$components_separate = TRUE`, `metadata$unit` und ein Hinweis halten das
  fest; es gibt bewusst keine Spalte `total` oder `combined`.

Beispiel aus der Repo-Wurzel:

```r
source("methode/M1b.R")
base <- list(
   claims_data = minimal_claims_data_xmpl,
   historic_indices = historic_indices_xmpl,
   first_orig_year = 1989L, last_orig_year = 2023L,
   threshold = 400000, expected_year_of_growing_large = 3,
   reserve_classes = c(1, 200001, 400001, 700001, 1400001),
   pool_of_annuities = minimal_pool_of_annuities_xmpl,
   index_year = 2022L, index_gross_future = 0.03, index_re_future = 0.02,
   years_for_pools = 2014:2023, years_for_ibnr_pools = 2014:2023,
   start_of_tail = 17, end_of_tail = 50,
   lower_outlier_limit = -Inf, upper_outlier_limit = Inf,
   exposure = exposure_xmpl,
   active_annuities = minimal_active_annuities_xmpl,
   age_shift = age_shift_xmpl, mortality = mortality_xmpl,
   reinsurance = reinsurance_xmpl
)
b <- bootstrap_claims(base$claims_data, base$pool_of_annuities,
                      base$active_annuities, seed = 12345L)
b_cal <- bootstrap_claims(base$claims_data, base$pool_of_annuities,
                          base$active_annuities, seed = 12345L,
                          unit = "calendar_year")
bs <- sicr_bootstrap(base, n_boot = 10, n = 10, seed = 12345L,
                     process_seed = 12345L, unit = "calendar_year")
rep <- sicr_uncertainty_report(base, n = 10, n_boot = 10, n_scenario = 5,
                               seed = 12345L, unit = "calendar_year")
rep$process
rep$parameter_summary
rep$scenario_ensemble
```

### Messung M1 zweiter Schritt

Aufruf aus der Repo-Wurzel (Seed 12345, gekoppelte Realisationsseeds, R 4.3.3, sicr 1.1.1,
2026-12-14 UTC):

```sh
Rscript skripte/methode_m1b.R minimal 5 5 2
Rscript skripte/methode_m1b.R full 2 3 2
```

`minimal` (`n = 5`, `B = 5 × 5`, Szenarien `n = 2`, Laufzeit gesamt 53,2 s: Prozess 3,7 s,
Bootstrap 16,9 s, Szenarien 32,6 s):

- Prozessverteilung brutto: Mittel 3.255.043, VaR 95 % 3.833.239, TVaR 95 % 3.946.974;
  netto Mittel 2.343.527, VaR 95 % 2.775.470, TVaR 95 % 2.856.818.
- Parameter-Bootstrap: 44 bis 51 der 74 Quell-Schäden gezogen, bekannte Schäden 13–16, erwartete
  IBNR-Schäden 0–7, Pretail-Poolzeilen 125–164; Brutto-Mittel je Replikation 151.522 bis 5.455.784
  (Mittel 2.907.717, SD 2.137.291), Netto-Mittel 95.203 bis 4.093.661 (SD 1.616.732).
- Szenario-Ensemble brutto Mittel: Baseline 3.662.420; stärkste Abweichungen `G_high` 837.926
  (−77,1 %), `index_high` 6.097.273 (+66,5 %), `history_low` 1.246.404 (−66,0 %), `G_low`
  1.842.749 (−49,7 %).

`full` (`n = 2`, `B = 3 × 2`, Szenarien `n = 2`, Laufzeit gesamt 156,3 s: Prozess 7,8 s,
Bootstrap 23,2 s, Szenarien 125,3 s):

- Prozessverteilung brutto: Mittel 123.934.642, VaR 95 % 124.194.580, TVaR 95 % 124.223.462;
  netto Mittel 76.139.979, VaR 95 % 76.967.703, TVaR 95 % 77.059.672.
- Parameter-Bootstrap: 2.304 bis 2.345 der 3.675 Quell-Schäden gezogen, bekannte Schäden 760–787,
  erwartete IBNR-Schäden 33–56, Pretail-Poolzeilen 3.405–3.781; Brutto-Mittel je Replikation
  112.215.208 bis 163.550.933 (Mittel 139.592.570, SD 25.838.079), Netto-Mittel 72.576.366 bis
  91.216.349 (SD 9.729.221).
- Szenario-Ensemble brutto Mittel: Baseline 123.934.642; stärkste Abweichungen `index_high`
  157.314.219 (+26,9 %), `index_low` 101.335.657 (−18,2 %), `T_low` 139.161.130 (+12,3 %),
  `G_high` 135.436.365 (+9,3 %), `G_low` 135.027.321 (+9,0 %), `history_low` 114.617.673 (−7,5 %).

Die Werte mit kleinem `n`/`B` sind Illustration und Monte-Carlo-verrauscht; die Bootstrap-Spanne
misst Streuung zwischen Ziehungen, nicht ein Konfidenzintervall und keine Kalibrierung. Die
Komponenten sind getrennt zu lesen: die Prozessverteilung hält Pools und Parameter fest, der
Bootstrap variiert Pools/Anzahlen bei festen Inputs (Exposure, Indizes, Sterbetafel,
Rückversicherung) und das Szenario-Ensemble variiert Modell-/Parameterannahmen auf den
Originaldaten; eine Gesamtverteilung durch Addieren oder Mischen der Komponenten wird bewusst nicht
ausgegeben. Die Resampling-Einheit ist über `unit` wählbar (`"claim"` Default oder
`"calendar_year"` für Anfalljahreskohorten); das Beispielskript nimmt sie als optionales fünftes
Argument und schreibt bei `calendar_year` eigene Tabellen mit Suffix `_calendar_year`.

### Regeln für eine kombinierte Unsicherheitsaussage

Die Entscheidungsvorlage [`M1_Regeln.md`](M1_Regeln.md) hält die Ausgangslage, die Grundregeln
und die vom Owner am 2026-12-16 bestätigten Entscheidungen (E1 A Ausgabeform, E2 A
einzubeziehende Quellen, E3 A Freigabe/Kalibrierung) fest. Kurz: Die getrennte Ausweisung
bleibt Default, es gibt keine stille Addition und keine Addition von VaR/TVaR oder Quantilen;
Szenarien sind ohne kalibrierte Gewichte keine Wahrscheinlichkeitsmischung, und eine kombinierte
Aussage bleibt bis zur Kalibrierung auf passenden Realbeständen illustrativ. Eine optionale kombinierte
Ausgabe ist nicht implementiert und ändert keine bestehenden Rückgabewerte. Die Kalibrierung
der Szenariobreiten auf deutsche Realbestände bleibt zurückgestellt; der FR/Proxy-only-Lauf
auf CASdatasets steht in [`Realdaten.md`](Realdaten.md).

## M2 — Pool- und Parameterdiagnostik

`source("methode/M2.R")` lädt die Diagnose- und Szenariofunktionen:

- **`pool_diagnostics(pools, large_claims_list, first_orig_year, last_orig_year, exposure, years_for_ibnr_pools, thin_below = 5L)`**
  baut ohne neue Simulation drei Tabellen:
  - `occupancy`: eine Zeile je Pretail-, Nachlauf- und IBNR-Pool mit `pool_type`, `reserve_class`
    (IBNR ohne Klasse: `NA`), `dev_year`, `n`, `n_dummy`, `n_eff = n - n_dummy` (effektive
    Stichprobengröße der tatsächlich ziehbaren Zeilen), `empty`, `thin` (`0 < n_eff < thin_below`),
    `expected_claims` (bei IBNR die erwartete Schadenzahl aus `prepare_ibnr()`), sowie je Zelle
    `share_positive_payment`, `mean_payment`, `new_annuity_links`, `new_annuity_rate`,
    `annuity_mean_age` und `annuity_share_male`. Eine Zelle gilt als Dummy, wenn sie genau eine
    Zeile enthält, deren Zahlung, Renten-Indizes und Einstiegsreserve 0 sind und deren
    Austrittsklasse unverändert bleibt (so füllt `generate_pools()` leere Pools). Die IBNR-Pools
    sind die aus `large_claims_list` und `prepare_ibnr()` bekannten Indizes je
    Abwicklungsjahr des Großwerdens.
  - `composition` (`pool_composition()`): lange Tabelle `component`/`metric`/`value` mit
    Zahlungen und neuen Renten je Pretail-/Nachlaufpool, Alter beim Eintritt, Geschlechteranteil,
    Jahresrente und Dynamikanteil des Rentenpools, Zahlungsarten, großen Schäden und IBNR-Pools.
  - `parameters` (`pool_parameters()`): Parameterstand als `parameter`/`value`-Tabelle mit
    Reserveklassengrenzen, Indexjahr, G (`threshold`), M (`start_of_tail - 1`), T (`end_of_tail`),
    Ausreißergrenzen, Historienfenster, IBNR-Historienfenster sowie Anzahl und Bestand der großen
    Schäden. Die Tabellen werden im Beispielskript versioniert unter `ergebnisse/` abgelegt.
- **`sicr_scenario_build(config, cache = NULL)`** baut für eine Parameterliste (`claims_data`,
  `historic_indices`, `first_orig_year`, `last_orig_year`, `threshold`, `reserve_classes`,
  `index_year`, `years_for_pools`, `start_of_tail`, `end_of_tail` und
  optional `pool_of_annuities` (darf wie `active_annuities` `NULL` sein, etwa bei deaktivierten
  Renten im FR/Proxy-only-Lauf), `expected_year_of_growing_large`, `index_gross_future`,
  `index_re_future`, `lower_outlier_limit`, `upper_outlier_limit`, `years_for_ibnr_pools`,
  `exposure`, `active_annuities`, `age_shift`, `mortality`, `reinsurance`) Indizes,
  `prepare_data()`, `generate_pools()`, `large_claims_list` und `history`. Mit `cache` aus
  `sicr_case_cache_new()` werden Vorbereitung und Pools je wirksamer Eingabekonfiguration
  wiederverwendet (siehe „Case-Caching“); `cache = NULL` baut wie bisher frisch.
- **`sicr_scenario_run(base, overrides, n = 1L, seed = 12345L, level = 0.95, progress = FALSE,
  cache = NULL)`** zieht `n`
  Realisationen gebatcht mit `sicr_batch()` (je Realisation exakt `sicr(n = 1)`)
  und den Seeds `seed, seed + 1, ..., seed + n - 1`; die
  Sitzungs-Zufallsseed wird danach wiederhergestellt. Zurückgegeben werden Realisationen
  (`gross`, `ceded`, `net`) und Kennzahlen (Mittelwert, Standardabweichung, Median, VaR als
  Quantil Typ 7, TVaR als Mittel der Werte `>= VaR`).
- **`sicr_scenarios(base, scenarios, n = 10L, seed = 12345L, include_baseline = TRUE,
  level = 0.95, progress = FALSE, cache = NULL)`**
  wertet eine benannte Liste von Overrides aus; alle Szenarien nutzen dieselben
  Realisationsseeds (gekoppelte Zufallszahlen) und werden als `scenario`-Tabelle mit
  Attributen (`seed_range`, `overrides`, `realisations`) zurückgegeben. Ohne `cache`
  legt der Aufruf einen frischen Cache an und teilt `prepare_data()`/`generate_pools()`
  zwischen den Szenarien.
- **`sicr_case_cache_new()`, `sicr_case_cache_reset(cache)`, `sicr_case_cache_stats(cache)`**
  erzeugen, leeren und protokollieren den Case-Cache (`prep_hits`, `prep_misses`,
  `pools_hits`, `pools_misses`, `prep_entries`, `pools_entries`).
- **`sicr_tornado(result, metric = "gross_mean", baseline = "baseline")`** sortiert die
  Szenarien nach `|delta|` gegen die Baseline und weist `value`, `delta` und `delta_pct` aus.
- **`sicr_scenario_grid(base, ...)`** erzeugt die 14 Standardvarianten: G ±20 %, M ±2
  (`start_of_tail = M + 1`), T ±10, Reserveklassengrenzen ×0,8/×1,25, Historienfenster
  letzte Hälfte/verlängert, Indexannahmen ±2 Prozentpunkte (bei 0 gekappt) und Ausreißergrenzen
  eng/weit (Standard: obere Grenze G bzw. 5G, untere 0 bzw. `-Inf`; im Beispielskript aus den
  Poolzahlungen als 95 %-/99 %-Quantil gesetzt).

Beispiel aus der Repo-Wurzel:

```r
source("methode/M2.R")
d <- pool_diagnostics(pools, large_claims_list = large_claims_list,
                      first_orig_year = 1989L, last_orig_year = 2023L,
                      exposure = exposure_xmpl, years_for_ibnr_pools = 2014:2023)
base <- list(claims_data = minimal_claims_data_xmpl,
             historic_indices = historic_indices_xmpl, ...)
res <- sicr_scenarios(base, sicr_scenario_grid(base), n = 10, seed = 12345L)
sicr_tornado(res, metric = "gross_mean")
```

Der vollständige Aufruf mit allen Feldern von `base` steht in `skripte/methode_m2.R`.

### Messung auf den Beispieldaten

Aufruf aus der Repo-Wurzel (Seed 12345, vollständige Beispielkonfiguration; die Tabelle ist
ohne neue Simulation, die Szenarien laufen mit gekoppelten Seeds; Rundung auf zwei Stellen):

| Datensatz | Zellen Pretail/Nachlauf/IBNR | Dummy | leer | dünn (< 5) | Diagnose | Szenarien | Laufzeit Szenarien | Baseline brutto Mittel | VaR 95 % | TVaR 95 % |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `minimal` | 90 / 6 / 34 | 46 | 77 | 50 | 3,23 s | 15, n = 10 | 35,41 s | 3.124.023 | 4.348.515 | 4.677.048 |
| `full` | 90 / 6 / 34 | 1 | 20 | 15 | 4,24 s | 15, n = 5 | 72,74 s | 122.492.403 | 125.618.826 | 125.967.667 |

Die stärksten Ausschläge im Tornado (brutto Mittel) sind im `full`-Beispiel die
Indexannahmen (+25,7 % / −17,8 %) und die enge Ausreißergrenze (−9,5 %), im `minimal`-Beispiel
G und die Indexannahmen; die vollständigen Tabellen und Parameterstände stehen unter
`ergebnisse/pool_*_<datensatz>.csv` und `ergebnisse/methode_m2_*_<datensatz>.csv`.
Die Szenarien sind Sensitivitäten bei festen Pools bzw. neu gebauten Pools, keine
Wahrscheinlichkeitsaussage; die Monte-Carlo-Zahl `n` ist klein und die Werte daher verrauscht.
Die Kalibrierung der Szenariobreiten und die Validierung der Poolstabilität (M4) auf
deutschen Realbeständen bleiben zurückgestellt; der FR/Proxy-only-Lauf auf CASdatasets
([`Realdaten.md`](Realdaten.md)) ergänzt die M4-Schwellenvalidierung im Vignettenbeispiel mit M3.

## M3 — Backtesting auf gleicher Preisbasis, Verteilungsabdeckung

`source("methode/M3.R")` lädt vier Funktionen:

- **`ultimate_backtest(paid, reserved, benchmarks = NULL)`** erwartet Kalenderjahr-Dreiecke
  (Zeilen Anfalljahre, Spalten Kalenderjahre; Zahlungen inkrementell, Reserven am Ende des
  Spaltenjahres) einzeln oder als benannte Liste je Bestand (z. B. Schadenzahlungen, Renten,
  RV-Anteile). Pro Bewertungsstichtag t wird
  `Ultimate_t = kumulierte Zahlungen bis t + Best Estimate (Reserve) t` gebildet und daraus
  `(Ultimate_t - Ultimate_{t-1}) / BE_{t-1}` berechnet; Zahlungen und Reserven müssen auf
  derselben Preisbasis stehen. Die Kennzahl wird je Jahr mit `benchmark` (Skalar oder benannter
  Vektor je Bestand), der eigenen Historie (laufender Mittelwert der bisherigen Kennzahlen) und
  deren Abweichungen ausgewiesen; `summary` fasst Mittel/Median/Min/Max, Benchmark-Abstand und
  die Zahl der Jahre über Benchmark bzw. eigener Historie je Bestand zusammen. Das erste
  Bewertungsjahr hat keine Kennzahl; bei `BE_{t-1} = 0` bleibt sie `NA`.
- **`ultimate_history_benchmark(backtest, statistic = c("mean", "median"), from = NULL,
  to = NULL, min_years = 1L)`** kalibriert je Bestand eine Benchmark aus der eigenen
  Ultimate-Historie: Mittelwert oder Median der endlichen `metric`-Werte aus der Ausgabe von
  `ultimate_backtest()`, optional auf das Kalenderjahrfenster `from`..`to` begrenzt und mit
  Mindestzahl `min_years`. Zurückgegeben werden `portfolio`, `calibration_from`,
  `calibration_to`, `n_metric`, `mean_metric`, `median_metric`, `statistic`, `benchmark`,
  `external_benchmark` (aus `summary`) und `origin` je Bestand; `attr(..., "origin")`
  dokumentiert Fenster, Statistik, Mindestzahl und die Herkunft der externen Benchmark. Die
  Kalibrierung über die Gesamthistorie ist retrospektiv und enthält das Bewertungsjahr; für die
  rollierende Jahresbewertung ohne Look-ahead dient weiterhin `own_history_mean`/`own_history_diff`
  aus `ultimate$series` (nur Vorjahre).
- **`actual_payments_matrix(claims_data, claim_ids, calendar_years, columns = "Cl_payment_cal")`**
  baut die tatsächlichen nominalen Zahlungen je Schaden und Kalenderjahr (fehlende Zellen 0,
  mehrere Datensätze je Zelle werden summiert) passend zu `sicr_series()`.
- **`distribution_coverage(sim, actual, levels = c(0.5, 0.9, 0.95), groups = c("reserve_class", "origin_year", "dev_year"))`**
  wertet ein 3D-Array aus `sicr_series()` (`drop_ibnr_claims = TRUE`, Dimensionen Schäden ×
  Kalenderjahre × Realisationen) gegen die Ist-Matrix auf derselben Preisbasis aus. Je Zelle
  (Schaden × beobachtetes Kalenderjahr) werden die empirische Intervallüberdeckung zentraler
  Intervalle (einschließende Grenzen), der PIT (Mid-Rank `(Anteil < y + 0,5 · Anteil = y)`) und
  der empirische CRPS über die Realisationen berechnet und je Reserveklasse
  (`Exit_reserve_class`), Anfalljahr (`Origin_year`) und Abwicklungsjahr
  (`Kalenderjahr - Large_since + 1`) sowie insgesamt gemittelt. Die Kennzahlen sind nach
  Empfehlung getrennt für Schadenzahlungen, Renten, brutto und RV-Anteil auswertbar. Seit
  Issue #55, Schritt 4, laufen Zellsortierung, Quantile, PIT, CRPS und Gruppenaggregation
  matrixweise; `tests/methode/test-M3.R` prüft die Identität zur früheren skalaren Schleife.

Die **Benchmark-Herkunft** ist im Code und in `attr(..., "benchmark_origin")` festgehalten:
9 % (KH-Bestände) bzw. 10 % (Feuer, Sach) nach DAV-Ergebnisbericht S. 22, 43, 49, dokumentiert
in [`analyse/F_plots_backtesting.md`](../analyse/F_plots_backtesting.md) (F-H01). Der
Beispielbestand ist keiner Sparte zugeordnet; im Beispielskript wird der Benchmark 10 % nur
illustrativ für die Gegenüberstellung gesetzt. Zusätzlich kalibriert
`ultimate_history_benchmark()` je Bestand eine Benchmark aus der eigenen Ultimate-Historie
(Mittelwert oder Median der endlichen Kennzahlen im optionalen Fenster `from`..`to`,
`min_years`); `origin` je Zeile und `attr(..., "origin")` dokumentieren Fenster, Statistik,
Anzahl und die externe Herkunft. Die Kalibrierung über die Gesamthistorie ist retrospektiv;
für die rollierende Bewertung ohne Look-ahead bleibt `own_history_mean` in `ultimate$series`
maßgeblich.

### Messung auf den Beispieldaten

Aufruf aus der Repo-Wurzel (R 4.3.3, sicr 1.1.1, 2026-12-14 UTC):

```sh
Rscript skripte/methode_m3.R minimal 10
Rscript skripte/methode_m3.R full 2
```

Ultimate-Backtesting auf `all_claims_*_xmpl` und `all_annuities_*_xmpl` (Benchmark 10 %
illustrativ; Werte gerundet):

| Bestand | Bewertungsjahre | Kennzahljahre | Mittel | Median | Min | Max | über Benchmark | über eigener Historie |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `claims` | 1989–2023 | 34 | 0,363 | 0,197 | 0,052 | 2,330 | 33 | 0 |
| `annuities` | 1989–2023 | 29 | 0,101 | 0,072 | −0,011 | 0,607 | 8 | 3 |

Die vollständigen Zeitreihen stehen unter `ergebnisse/methode_m3_ultimate.csv` und
`ergebnisse/methode_m3_ultimate_summary.csv`. Die Kalibrierung aus der eigenen Historie
(`ultimate_history_benchmark(ultimate)`, Statistik `mean`, volles Fenster) steht in
`ergebnisse/methode_m3_benchmark_calibration.csv`:

| Bestand | Fenster | n Kennzahlen | Mittel | Median | Benchmark (`mean`) | externer Benchmark |
|---|---|---:|---:|---:|---:|---:|
| `claims` | 1990–2023 | 34 | 0,363 | 0,197 | 0,363 | 0,10 |
| `annuities` | 1995–2023 | 29 | 0,101 | 0,072 | 0,101 | 0,10 |

Die eigene Historie liegt bei `claims` deutlich über dem illustrativen DAV-Benchmark 10 %
(33/34 Jahre darüber; auch der Median 0,197 liegt darüber), bei `annuities` liegt der Mittelwert
nahe 10 %, der Median darunter (8/29 Jahre über 10 %). Die Dreiecke sind Beispiel-/synthetische
Daten; die Werte sind Illustration, keine Kalibrierung auf reale Bestände. Die Wahl von
Statistik und Fenster bleibt eine Modellentscheidung; für die rollierende Bewertung ohne
Look-ahead gilt weiterhin `own_history_mean` (laufender Mittelwert der Vorjahre).

Verteilungsabdeckung im Vignettenbeispiel (Reservierung 2022, Ist 2023, Seed 12345; jeweils
777 bzw. 15 Zellen/Schäden; CRPS in der Einheit der Zahlungen):

| Datensatz | n | Sicht | Abdeckung 50/90/95 % | PIT | CRPS | Laufzeit Serien |
|---|---:|---|---|---:|---:|---:|
| `minimal` | 10 | Schadenzahlungen | 0,733 / 0,800 / 0,800 | 0,517 | 11.378,6 | 10,25 s |
| `minimal` | 10 | Renten | 0,867 / 0,867 / 0,867 | 0,567 | 279,5 | |
| `minimal` | 10 | brutto | 0,667 / 0,733 / 0,733 | 0,547 | 11.632,2 | |
| `minimal` | 10 | RV-Anteil | 0,800 / 0,800 / 0,800 | 0,350 | 1.427,5 | |
| `full` | 2 | Schadenzahlungen | 0,550 / 0,595 / 0,600 | 0,501 | 13.140,4 | 14,08 s |
| `full` | 2 | Renten | 0,874 / 0,875 / 0,875 | 0,491 | 664,9 | |
| `full` | 2 | brutto | 0,524 / 0,568 / 0,574 | 0,494 | 13.462,0 | |
| `full` | 2 | RV-Anteil | 0,543 / 0,546 / 0,548 | 0,335 | 3.791,0 | |

Alle Sichten nutzen dieselben Realisationsseeds; der RV-Ist-Wert 2023 wird über `xl_cashflow()`
aus den gezahlten Beträgen bestimmt. Die vollständigen Tabellen je Reserveklasse, Anfalljahr
und Abwicklungsjahr stehen unter `ergebnisse/methode_m3_coverage_*_<datensatz>.csv`. Die
Zahl `n` ist klein, die Abdeckung damit verrauscht und keine Kalibrierung auf Realbestände;
die PIT-Werte um 0,5 zeigen keine grobe Einseitigkeit, die Renten-Abdeckung liegt angesichts
der kleinen Stichprobe hoch. Die Zeitreihe der Kennzahlen über Bewertungsstichtage und
Versionssätze mit Drift-Hinweis ist in `M5.R` als
`sicr_tail_scenario_timeseries()` umgesetzt, im M5-Abschnitt gemessen und über den optionalen
`backtest`-Block Teil des Standardlaufs (`Standard.R`/`skripte/methode_standard.R`, Tabellen
`methode_standard_backtest_*`); die Benchmark lässt sich je Bestand aus der eigenen Historie
kalibrieren (`ultimate_history_benchmark()`), die Kalibrierung auf deutsche reale Bestände ist
zurückgestellt ([`Realdaten.md`](Realdaten.md)), der FR/Proxy-only-Lauf auf CASdatasets ist dort
dokumentiert; offen bleibt die Festlegung von Statistik/Fenster.

## M4 — Poolstabilität

`source("methode/M4.R")` lädt acht Funktionen:

- **`ibnr_pool_groups(large_claims_list, first_orig_year, last_orig_year, exposure = NULL, years_for_ibnr_pools = NULL, min_pool_size = NULL, group_from = NULL, adaptive_target_rel_se = NULL, adaptive_max_pool_size = NULL)`**
  baut die IBNR-Pools unverändert über `sicr::prepare_ibnr()` und fasst sie optional zusammen:
  `group_from = k` bündelt alle Abwicklungsjahre `>= k` in einer Gruppe; `min_pool_size = m` legt
  dünne Gruppen mit benachbarten Abwicklungsjahren zusammen, bis eine Gruppe mindestens `m`
  historische Schäden enthält (die letzte Restgruppe wird mit der vorherigen verbunden; ist der
  gesamte Pool kleiner als `m`, bleibt eine Restgruppe unter der Schwelle). Optional setzt
  `adaptive_target_rel_se = s` je Abwicklungsjahr eine datenabhängige Schwelle aus dem
  beobachteten Variationskoeffizienten der `Cl_reserve`-Werte (`adaptive_pool_threshold()`), die
  Untergrenze ist `min_pool_size` (Default 2), eine Obergrenze optional `adaptive_max_pool_size`;
  gebündelt wird, bis jede Gruppe die größte ihrer Mitgliedsschwellen erreicht (oder eine
  Restgruppe übrig bleibt). Erwartete IBNR-Anzahlen
  und Abwicklungsjahre bleiben unverändert; nur die Höhenziehung sampelt aus dem gebündelten Pool.
  `groups` enthält je Abwicklungsjahr Basisgröße (`pool_n`), `expected_claims`, Gruppenzugehörigkeit
  und -grenzen, rohe Gruppengröße (`group_pool_n`), das älteste erwartete Anfalljahr
  (`min_expected_origin`) sowie die tatsächlich ziehbare Größe (`sample_n`) und
  `excluded_by_origin`; im adaptiven Modus zusätzlich `adaptive_required` (und `summary`:
  `adaptive_required_max`). `summary` fasst jede Gruppe zusammen. `pools` ist die Liste je
  Abwicklungsjahr für `sicr()`; `adaptive_thresholds` weist die Schwellen je Abwicklungsjahr aus.
- **`pretail_tail_pool_groups(pools, min_pool_size = NULL, adaptive_target_rel_se = NULL, adaptive_max_pool_size = NULL)`** bündelt optional dünne
  Pretail- und Nachlaufpools der Ausgabe von `sicr::generate_pools()`. Als Größe zählt die Zahl
  echter (nicht-Dummy-)Zeilen je Zelle. Im Pretail werden innerhalb jeder Reserveklasse
  benachbarte Abwicklungsjahre zusammengelegt, bis eine Gruppe mindestens `min_pool_size` echte
  Zeilen enthält; im Nachlauf werden benachbarte Reserveklassen ebenso gebündelt (dort gibt es je
  Klasse nur einen Pool über `start_of_tail .. end_of_tail`). Dünne Gruppen werden mit dem
  Nachbarn verbunden, die letzte Restgruppe mit der vorherigen; eine Gruppe unter der Schwelle
  bleibt nur übrig, wenn die gesamte Klasse bzw. der gesamte Pool zu klein oder leer ist. Mit
  `adaptive_target_rel_se`/`adaptive_max_pool_size` wird die Schwelle je Zelle aus den
  `Ind_cl_payment_cal`-Werten der echten Zeilen über `adaptive_pool_threshold()` bestimmt
  (Untergrenze `min_pool_size`, Default 2); Tabellen und `adaptive_thresholds` weisen
  `adaptive_required` je Zelle/Gruppe aus. Beim
  Zusammenlegen werden Dummy-Nullzeilen entfernt, sobald die Gruppe echte Zeilen enthält; eine
  völlig leere Gruppe behält je Zelle/Klasse eine Dummy-Zeile mit ihrer bisherigen
  Austrittsklasse. Alle Zellen einer Gruppe ziehen aus demselben gebündelten Zeilensatz; erwartete
  IBNR-Anzahlen und Abwicklungsjahre bleiben unberührt. Zurückgegeben werden `pretail` (je
  Reserveklasse × Abwicklungsjahr) und `tail` (je Reserveklasse) mit `n`, `n_dummy`, `n_eff`,
  `group_id`, Gruppengrenzen, `group_pool_n`, `group_n_eff`, die Gruppenzusammenfassungen
  `pretail_summary`/`tail_summary`, das neue `pools`-Objekt (Attribute erhalten),
  `min_pool_size`, `adaptive_target_rel_se`, `adaptive_max_pool_size` und (im adaptiven Modus)
  `adaptive_thresholds`.
- **`adaptive_pool_threshold(values, target_rel_se = 0.5, min_pool_size = 2L, max_pool_size = NULL)`**
  berechnet die adaptive Mindestpoolgröße `ceiling((sd(values) / (target_rel_se * |mean(values)|))^2)`
  aus der beobachteten Streuung: eine Gruppe soll das mittlere Poolniveau mit relativer
  Standardabweichung höchstens `target_rel_se` schätzen. Bei weniger als zwei Werten, Mittelwert 0
  oder Streuung 0 greift die Untergrenze `min_pool_size`; optional kappt
  `max_pool_size`. Nicht endliche Eingaben und ungültige Parameter werden abgelehnt. Die Funktion
  ist rein datenabhängig und ändert keine Defaults.
- **`sicr_pool_stability(...)`** hat dieselben Argumente wie `sicr()` plus `min_pool_size` und
  `group_from` für IBNR, `min_pretail_tail_pool_size` für Pretail/Nachlauf sowie optional
  `adaptive_target_rel_se`, `adaptive_pretail_tail_target_rel_se` und `adaptive_max_pool_size`
  für die adaptiven Varianten; als letztes, eigenes Argument kommt optional `eb_pooling =
  NULL` für das hierarchische/empirische-Bayes-Pooling hinzu (`TRUE` oder benannte Liste mit
  `uncertainty` (Standard `TRUE`) und `seed`). Ohne diese Optionen ruft sie unverändert `sicr()`
  auf; mit Optionen speist sie die IBNR-Pools über eine lokale Kind-Umgebung und die
  Pretail-/Nachlaufpools direkt in den unveränderten `sicr()`-Code ein, ohne das
  Paket-Namespace zu verändern. Mit `eb_pooling` werden die vorher festen oder adaptiven
  Pooloptionen abgelehnt (eigene Variante); je Realisation wird bei `uncertainty = TRUE` ein
  log-normaler Zellfaktor mit der ausgewiesenen Posterior-Streuung gezogen und auf die
  Pretail-/Nachlauf-Poolzeilen sowie die IBNR-Ausgabezeilen (brutto, zediert und
  Komponenten; Näherung für die XL-Anteile) angewandt, bei `uncertainty = FALSE` nur das
  EB-Punktmittel. Die EB-Realisationsschleife nutzt `sicr_batch()` (Pools je
  Realisation, übriges `sicr()`-Setup einmal je Aufruf). Als Attribute hängt sie
  `ibnr_pool_groups` sowie `ibnr_grouping`, im adaptiven
  Modus `ibnr_adaptive_thresholds`, bei gesetzter Seitenoption `pretail_tail_pool_groups`
  (Zusammenfassungen) sowie `pretail_tail_grouping` (Zeilenzuordnung) und ggf.
  `pretail_tail_adaptive_thresholds` an das Ergebnis; im EB-Modus zusätzlich
  `eb_pooling_cells`, `eb_pooling_groups` und `eb_pooling_metadata`. `sample_ibnr()` verschiebt
  die Historie um `erwartetes Anfalljahr − historisches Anfalljahr`; ein negativer Abstand ist
  dort nicht vorgesehen. Deshalb nimmt `ibnr_pool_groups()` je Abwicklungsjahr nur historische
  Schäden auf, deren Anfalljahr nicht nach dem ältesten erwarteten Anfalljahr dieses
  Abwicklungsjahres liegt (im `full`-Beispiel betrifft das 3 Abwicklungsjahre der späten Gruppe
  mit zusammen 11 ausgeschlossenen historischen Schäden).
- **`eb_pool_shrinkage(large_claims_list = NULL, pools = NULL, first_orig_year = NULL,
  last_orig_year = NULL, exposure = NULL, years_for_ibnr_pools = NULL)`** ist der optionale
  EB-Prototyp (Punkt 8): Auf der Log-Skala positiver Poolzahlungen schrumpft ein
  Normal-Normal-Random-Effects-Modell (DerSimonian-Laird) die Zellmittel je Pool-Familie –
  IBNR über Abwicklungsjahre (`Cl_reserve`), Pretail über Abwicklungsjahre innerhalb jeder
  Reserveklasse, Nachlauf über Reserveklassen (`Ind_cl_payment_cal`). Zurückgegeben werden
  `cells` je Zelle (`n_rows`, `n_real`, `n_positive`, `observed_mean_log`, `within_var`,
  `se_log`, `shrinkage_weight`, `eb_mean_log`, `posterior_sd_log`, `ci_low_log`,
  `ci_high_log`, `scale_factor`), `groups` (`mu_log`, `between_sd_log`, `within_sd_log`,
  `mu_sd_log`, `method = "DerSimonian-Laird"`), die punktuell geschrumpften `pools`
  (Pretail/Nachlauf; Zellen ohne positive Zahlungen leihen sich die positiven Zeilen ihrer
  Gruppe und skalieren sie auf das EB-Gruppenmittel), die gewichteten `ibnr_pools`
  (deterministische Mixtur aus eigenem und Gruppen-Pool, Mischungsgröße 20) samt `ibnr_scale`
  und `metadata` (`default_changed = FALSE`, Grenzenhinweis). Die Pooling-Unsicherheit steht
  damit getrennt in `cells`/`groups`/`ibnr_scale` und wird in `sicr_pool_stability()` optional
  in die Verteilung weitergegeben; `sicr` 1.1.1, Paper-Defaults und die Poolbildung ohne
  `eb_pooling` bleiben unverändert.
- **`estimate_year_of_growing_large(extended_claims_data, first_orig_year, method = c("median", "mean", "mode"))`**
  schätzt das Jahr des Großwerdens aus den Großschäden mit voller Historie
  (`Origin_year >= first_orig_year`, mehrzeilige `extended_claims_data` wird je `Claim_id` einmal
  gezählt). Aus der Verteilung von `Dev_year_of_growing_large` werden `mean`, `median`, `mode`,
  `min`, `max` und die vollständige Verteilungstabelle (`dev_year`, `n`, `share`) ausgewiesen;
  die Punktschätzung `estimate` ist der Median (Default, robust gegen die rechtsschiefe
  Verteilung), der auf eine ganze Zahl gerundete Mittelwert oder der Modus (kleinster Wert bei
  Gleichstand). Ohne Großschaden mit voller Historie bricht der Schätzer ab.
- **`prepare_data_growing_large(...)`** ist die optionale Hülle um `sicr::prepare_data()` mit
  denselben Argumenten (ohne den festen `expected_year_of_growing_large`) plus `method`. Sie
  schätzt zuerst über `estimate_year_of_growing_large()` aus den vollen Jahrgängen und ruft
  `sicr::prepare_data()` dann mit dem geschätzten `expected_year_of_growing_large` auf. Dadurch
  erhalten nur Schäden mit gekürzter Historie (`Origin_year < first_orig_year`) die geschätzte
  `Large_since`; volle Jahrgänge, `large_claims_list` (weiterhin `Origin_year >= first_orig_year`)
  und Historie bleiben gegenüber `sicr::prepare_data()` unverändert. Attribute
  `growing_large_estimate` und `expected_year_of_growing_large` halten Schätzung und verwendetes
  Jahr fest; `sicr` 1.1.1 selbst bleibt unverändert. Der 3.2.7-Schätzer ist implementiert und in
  `tests/methode/test-M4.R` getestet (Median/Mittel/Modus, gekürzte vs. volle Jahrgänge,
  `generate_pools()`-Wirkung); seine Kalibrierung auf deutschen Realbeständen ist zurückgestellt
  ([`Realdaten.md`](Realdaten.md)); der FR/Proxy-only-Lauf auf CASdatasets steht dort.
- **`sicr_pool_threshold_calibration(base, variants = NULL, n = 10L, seed = 12345L, valuation_year = NULL, include_baseline = TRUE, views = c("claims", "gross"), levels = c(0.5, 0.9, 0.95), groups = c("reserve_class", "origin_year", "dev_year"), progress = FALSE)`**
  validiert feste und adaptive Poolvarianten mit der M3-Verteilungsabdeckung
  (`distribution_coverage()`): im Vignettenbeispiel (Bewertung `valuation_year`, Ist
  `backtest_year = valuation_year + 1`) werden bekannte Schäden je Sicht gegen die Ist-Zahlungen
  sowie die im `backtest_year` groß werdenden IBNR-Zellen (brutto) gegen die neu groß gewordenen
  Schäden geprüft; baselineseitig werden `delta_*`-Spalten ausgewiesen. Jede Variante ist eine
  benannte Liste aus `min_pool_size`, `group_from`, `min_pretail_tail_pool_size`,
  `adaptive_target_rel_se`, `adaptive_pretail_tail_target_rel_se`, `adaptive_max_pool_size`
  oder als eigene Variante `eb_pooling` (nicht mit den festen/adaptiven Feldern kombinierbar);
  unbekannte Felder und ein reservierter Name `baseline` werden abgelehnt. Zurückgegeben werden
  `coverage`, `coverage_detail`, `ranking` (illustrativer Abdeckungs-/PIT-Score),
  `recommended_variant`, `pool_summary` (bei vorhandener EB-Variante zusätzlich um
  `eb_pooling`, `eb_cells`, `eb_groups`, `eb_ibnr_between_sd_log` und
  `eb_tail_between_sd_log` ergänzt), `pool_groups` (bei EB-Variante mit `$eb` aus Zellen,
  Gruppen, IBNR-Skalen und Metadaten), `cohort_cells`, Kenngrößen und eine
  Abgrenzungs-`note`. Die Empfehlung wird nirgends automatisch Default; Defaults und
  Paper-Konformität bleiben unverändert.

### Messung auf den Beispieldaten

Aufruf aus der Repo-Wurzel (Seed 12345, gekoppelte Realisationsseeds `seed .. seed + n - 1`,
R 4.3.3, sicr 1.1.1, 2026-12-14 UTC):

```sh
Rscript skripte/methode_m4.R minimal 10
Rscript skripte/methode_m4.R full 5
```

Poolgrößen der IBNR-Pools (`group_from = 7`, `min_pool_size = 5`; Größen der ziehbaren Pools für
Abwicklungsjahre mit erwarteten Schäden):

| Datensatz | Variante | Gruppen | nichtleer / leer | Pool n min / Median / max | ziehbar min / Median / max | nach Anfalljahr ausgeschlossen |
|---|---|---:|---:|---:|---:|---:|
| `minimal` | Baseline | 34 | 3 / 31 | 1 / 1 / 2 | 1 / 1 / 1 | 0 |
| `minimal` | `group_from = 7` | 6 | 2 / 4 | 2 / 2 / 2 | 2 / 2 / 2 | 0 |
| `minimal` | `min_pool_size = 5` | 1 | 1 / 0 | 4 / 4 / 4 | 4 / 4 / 4 | 0 |
| `full` | Baseline | 34 | 15 / 19 | 1 / 2 / 42 | 1 / 2 / 42 | 0 |
| `full` | `group_from = 7` | 6 | 6 / 0 | 5 / 12 / 42 | 5 / 19 / 42 | 11 |
| `full` | `min_pool_size = 5` | 8 | 8 / 0 | 5 / 7,5 / 42 | 5 / 6 / 42 | 0 |

Im `minimal`-Beispiel ist der gesamte IBNR-Pool mit 4 Schäden kleiner als `min_pool_size = 5`;
deshalb bleibt dort eine Restgruppe unter der Schwelle.

Pretail-/Nachlauf-Poolgrößen mit `min_pretail_tail_pool_size` (Gruppen mit echten Zeilen; `unter
min` zählt auch verbliebene leere/zu kleine Restgruppen; `n_eff` real min / Median / max):

| Datensatz | Variante | Pretail-Gruppen (gesamt / mehrjährig / leer / unter min) | Pretail `n_eff` | Nachlauf-Gruppen (gesamt / mehrklassig / leer / unter min) | Nachlauf `n_eff` |
|---|---|---:|---:|---:|---:|
| `minimal` | Baseline | 90 / 0 / 44 / – | 1 / 2 / 4 | 6 / 0 / 2 / – | 1 / 22,5 / 38 |
| `minimal` | `min_pretail_tail_pool_size = 5` | 14 / 14 / 1 / 2 | 2 / 6 / 10 | 3 / 1 / 0 / 0 | 12 / 34 / 38 |
| `minimal` | `min_pretail_tail_pool_size = 10` | 9 / 9 / 1 / 3 | 2 / 10 / 19 | 3 / 1 / 0 / 0 | 12 / 34 / 38 |
| `full` | Baseline | 90 / 0 / 1 / – | 1 / 36 / 109 | 6 / 0 / 0 / – | 15 / 244 / 2.141 |
| `full` | `min_pretail_tail_pool_size = 5` | 85 / 3 / 0 / 0 | 6 / 39 / 109 | 6 / 0 / 0 / 0 | 15 / 244 / 2.141 |
| `full` | `min_pretail_tail_pool_size = 10` | 81 / 4 / 0 / 0 | 10 / 41 / 109 | 6 / 0 / 0 / 0 | 15 / 244 / 2.141 |

Im `minimal`-Beispiel bleiben bei Schwelle 5 nur die sehr dünne Pretail-Klasse 3 (2 echte
Zeilen) und die ganz leere Klasse 5 unter der Schwelle, bei Schwelle 10 zusätzlich Klasse 4
(9 echte Zeilen); im `full`-Beispiel hat der Nachlauf in allen Klassen bereits mindestens 15
echte Zeilen, sodass erst größere Schwellen dort ändern. Die volle
Gruppenzuordnung steht unter `ergebnisse/methode_m4_{pre,t}ail_{pools,summary}_*.csv`.

Wirkung auf Best Estimate und Verteilung (brutto; IBNR-Anteil separat; `n` klein und daher
verrauscht, die Werte sind Illustration, keine Kalibrierung):

| Datensatz | Variante | n | Brutto-Mittel | IBNR-Mittel | Brutto-SD | VaR 95 % | TVaR 95 % | Netto-Mittel |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `minimal` | Baseline | 10 | 3.124.023 | 1.261.701 | 891.284 | 4.348.515 | 4.677.048 | 2.249.773 |
| `minimal` | `group_from = 7` | 10 | 2.435.037 | 572.715 | 750.532 | 3.414.259 | 3.443.680 | 1.698.584 |
| `minimal` | `min_pool_size = 5` | 10 | 2.171.592 | 309.271 | 828.195 | 3.414.064 | 3.443.680 | 1.487.829 |
| `minimal` | `min_pretail_tail_pool_size = 5` | 10 | 3.291.629 | 1.171.031 | 584.361 | 4.086.141 | 4.329.271 | 2.357.227 |
| `minimal` | `min_pretail_tail_pool_size = 10` | 10 | 3.435.554 | 1.279.878 | 936.066 | 4.591.414 | 4.658.620 | 2.468.988 |
| `minimal` | IBNR `min_pool_size = 5` + Seiten `= 5` | 10 | 2.455.749 | 335.150 | 777.363 | 3.754.072 | 4.329.271 | 1.688.523 |
| `full` | Baseline | 5 | 122.492.403 | 18.474.783 | 3.037.492 | 125.618.826 | 125.967.667 | 75.546.092 |
| `full` | `group_from = 7` | 5 | 120.862.590 | 16.844.970 | 2.475.079 | 123.347.013 | 123.362.226 | 74.395.228 |
| `full` | `min_pool_size = 5` | 5 | 122.389.393 | 18.371.773 | 3.658.601 | 125.554.462 | 125.833.682 | 75.428.116 |
| `full` | `min_pretail_tail_pool_size = 5` | 5 | 119.745.712 | 18.315.780 | 2.287.025 | 121.982.433 | 122.028.127 | 75.246.347 |
| `full` | `min_pretail_tail_pool_size = 10` | 5 | 120.477.536 | 18.083.933 | 2.537.195 | 123.271.212 | 123.611.071 | 74.864.317 |
| `full` | IBNR `min_pool_size = 5` + Seiten `= 5` | 5 | 121.100.145 | 19.670.213 | 1.875.462 | 122.873.313 | 122.943.787 | 76.257.019 |

Die vollständigen Pool- und Wirkungstabellen stehen unter `ergebnisse/methode_m4_pools_*.csv`,
`ergebnisse/methode_m4_pool_summary_*.csv`, `ergebnisse/methode_m4_pretail_pools_*.csv`,
`ergebnisse/methode_m4_pretail_summary_*.csv`, `ergebnisse/methode_m4_tail_pools_*.csv`,
`ergebnisse/methode_m4_tail_summary_*.csv`, `ergebnisse/methode_m4_side_summary_*.csv` und
`ergebnisse/methode_m4_effect_*.csv`.

### Adaptive Schwellen und M3-Validierung

Aufruf aus der Repo-Wurzel (Seed 12345, gekoppelte Realisationsseeds `seed .. seed + n - 1`,
R 4.3.3, sicr 1.1.1, 2026-12-15 UTC):

```sh
Rscript skripte/methode_m4_adaptive.R minimal 5
Rscript skripte/methode_m4_adaptive.R full 2
```

`skripte/methode_m4_adaptive.R` vergleicht die paperkonforme Baseline (keine Bündelung) mit
festen Schwellen (`min_pool_size = 5`/`10`) und adaptiven Schwellen
(`adaptive_target_rel_se = 0.5`/`0.75`/`1.0`, zusätzlich `0.5` mit Obergrenze
`adaptive_max_pool_size = 10`) über `sicr_pool_threshold_calibration()`. Validiert wird mit der
M3-Verteilungsabdeckung: bekannte Schäden gegen die Ist-Zahlungen 2023 (Sichten `claims`/`gross`)
und im `full`-Beispiel 5 IBNR-Zellen, die 2023 groß werden (brutto); im `minimal`-Beispiel gibt
es 2023 keine IBNR-Zelle mit Großwerden (`Large_since = 2047`), deshalb enthält dort nur der
Bekannte-Schäden-Teil Abdeckungswerte. Der Score in `ergebnisse/methode_m4_adaptive_ranking_*.csv`
ist `coverage_error + pit_error` (mittlere Abweichung von 50/90/95-%-Überdeckung und PIT 0,5)
und nur eine illustrative Auswahlhilfe auf kleinen Beispieldaten, keine Kalibrierung auf
Realbeständen; die Empfehlung wird nicht automatisch Default.

Abdeckung der bekannten Schäden (`gross`, Overall; n = 5 `minimal`, n = 2 `full`):

| Datensatz | Variante | Überdeckung 50/90/95 % | PIT | CRPS | Score | Rang |
|---|---|---:|---:|---:|---:|---:|
| `minimal` | Baseline | 0,667 / 0,667 / 0,667 | 0,560 | 11.419 | 0,263 | 7 |
| `minimal` | `fixed_min_pool_size_5` | 0,667 / 0,733 / 0,733 | 0,547 | 11.048 | 0,206 | 1 |
| `minimal` | `adaptive_rel_se_0_75` | 0,667 / 0,667 / 0,667 | 0,533 | 12.717 | 0,237 | 2 |
| `minimal` | `adaptive_rel_se_0_5` | 0,667 / 0,667 / 0,667 | 0,540 | 10.939 | 0,243 | 4 |
| `full` | Baseline | 0,524 / 0,568 / 0,574 | 0,494 | 13.462 | 0,379 | 1 |
| `full` | `fixed_min_pool_size_5` | 0,524 / 0,568 / 0,574 | 0,494 | 13.530 | 0,456 | 7 |
| `full` | `adaptive_rel_se_0_5_cap10` | 0,523 / 0,566 / 0,573 | 0,495 | 13.447 | 0,379 | 2 |
| `full` | `adaptive_rel_se_0_5` | 0,462 / 0,511 / 0,516 | 0,483 | 13.309 | 0,385 | 3 |

Im `full`-Beispiel liegen die 5 IBNR-Zellen (brutto) bei Baseline 0/0,2/0,2 (50/90/95 %),
`fixed_min_pool_size_5` 0/0/0, `adaptive_rel_se_0_5` 0,2/0,2/0,2 und den übrigen Varianten
0/0,2/0,2. Die Werte sind wegen kleiner `n` und weniger Zellen sehr verrauscht; im `minimal`-Beispiel
führt die Abdeckung zum Illustrationsrang `fixed_min_pool_size_5`, im `full`-Beispiel bleibt die
Baseline vorn. Deshalb bleibt die Baseline Default; keine Variante wird ohne Realbestand-Validierung
und Owner-Wort Default.

Poolwirkung (Gruppen; adaptive Schwellenbereich):

| Datensatz | Variante | IBNR-Gruppen / unter Schwelle | IBNR-Schwelle min/Median/max | Pretail-Gruppen | Nachlauf-Gruppen | Seiten-Schwelle min/Median/max |
|---|---|---:|---:|---:|---:|---:|
| `minimal` | Baseline | 33 / – | – | 90 | 6 | – |
| `minimal` | `fixed_min_pool_size_5` | 1 / 1 | – | 13 | 3 | – |
| `minimal` | `adaptive_rel_se_0_5` | 1 / 1 | 2 / 2 / 5 | 18 | 1 | 2 / 2 / 53 |
| `minimal` | `adaptive_rel_se_0_5_cap10` | 1 / 1 | 2 / 2 / 5 | 17 | 3 | 2 / 2 / 10 |
| `full` | Baseline | 33 / – | – | 90 | 6 | – |
| `full` | `fixed_min_pool_size_5` | 8 / 0 | – | 85 | 6 | – |
| `full` | `adaptive_rel_se_0_5` | 9 / 0 | 2 / 2 / 19 | 66 | 1 | 2 / 9,5 / 7.682 |
| `full` | `adaptive_rel_se_0_5_cap10` | 9 / 0 | 2 / 2 / 10 | 85 | 6 | 2 / 9,5 / 10 |

Die adaptiven Schwellen wachsen mit der beobachteten Streuung: im `full`-Beispiel kappt die
Obergrenze 10 die sehr streuungsreichen Seitenzellen (ohne Kappung bis 7.682), sodass deutlich
weniger Poolzeilen gebündelt werden als ohne Kappe; im `minimal`-Beispiel sind die IBNR-Pools so
dünn, dass die adaptive Bündelung alle Abwicklungsjahre zu einer Gruppe zusammenlegt. Die
vollständigen Tabellen stehen unter
`ergebnisse/methode_m4_adaptive_{coverage,groups,ranking,pool_summary,thresholds}_<datensatz>.csv`.

### Hierarchisches/empirisches-Bayes-Pooling (Punkt 8, optionale M4-Erweiterung)

Aufruf aus der Repo-Wurzel (Bewertung 2022, Ist 2023, Seed 12345, gekoppelte
Realisationsseeds `12345 .. 12345 + n - 1`, R 4.3.3, `sicr` 1.1.1, 2026-12-16 UTC):

```sh
Rscript skripte/methode_m4_eb.R minimal 5
Rscript skripte/methode_m4_eb.R full 2
```

`skripte/methode_m4_eb.R` vergleicht im Vignettenbeispiel die paperkonforme Baseline mit der
harten M4-Bündelung (`min_pool_size = 5`/`min_pretail_tail_pool_size = 5`) und dem optionalen
EB-Prototyp in zwei Stufen: `eb_point` (`uncertainty = FALSE`, nur EB-Punktmittel) und
`eb_uncertainty` (`uncertainty = TRUE`, Posterior-Unsicherheit je Realisation in die Verteilung
gegeben). `eb_pool_shrinkage()` schrumpft die Log-Mittel der Poolzahlungen je Familie über
Abwicklungsjahre (IBNR, Pretail innerhalb der Reserveklasse) bzw. Reserveklassen (Nachlauf) mit
DerSimonian-Laird; Zellen ohne positive Zahlungen leihen sich die positiven Zeilen ihrer Gruppe
skaliert auf das EB-Gruppenmittel, IBNR-Pools werden als gewichtete Mixtur aus eigenem und
Gruppen-Pool gebildet und die IBNR-Ausgaben je Realisation auf das EB-Niveau skaliert. Die
Pooling-Unsicherheit steht getrennt in `cells`/`group_summary`/`ibnr_scale` (Posterior-SD,
95-%-Intervall, Schrumpfungsgewicht, `tau`) und wird bei `uncertainty = TRUE` zusätzlich als
log-normaler Zellfaktor in die Verteilung gegeben. `sicr` 1.1.1, die Paper-Defaults und der
Standardlauf ohne `eb_pooling` bleiben unverändert.

EB-Gruppen (Log-Mittel `mu_log`, Zwischen-Streuung `tau` bzw. `between_sd_log` und
Within-Streuung; Zellen mit positiven Zahlungen):

| Datensatz | Gruppe | Zellen / informativ | `mu_log` | `between_sd_log` | `within_sd_log` |
|---|---|---:|---:|---:|---:|
| `minimal` | Pretail Klasse 1 | 15 / 10 | 9,53 | 2,57 | 0,19 |
| `minimal` | Pretail Klasse 2 | 15 / 12 | 8,96 | 0,00 | 3,19 |
| `minimal` | Nachlauf alle Klassen | 6 / 2 | 9,61 | 1,89 | 1,83 |
| `minimal` | IBNR alle Abwicklungsjahre | 33 / 3 | 11,21 | 0,42 | 1,28 |
| `full` | Pretail Klasse 1 | 15 / 15 | 8,73 | 0,30 | 1,75 |
| `full` | Pretail Klasse 5 | 15 / 15 | 11,16 | 0,52 | 1,22 |
| `full` | Nachlauf alle Klassen | 6 / 6 | 9,57 | 0,72 | 1,55 |
| `full` | IBNR alle Abwicklungsjahre | 33 / 15 | 12,09 | 0,20 | 1,07 |

Streuung und Schrumpfung der informativen Zellen: im `minimal`-Beispiel sind nur 31 von 129 Zellen informativ
(Median Schrumpfungsgewicht 0, Spanne 0–0,997; Posterior-SD 0,02–2,05; Skalenfaktor 0,09–104,3,
sehr extrem wegen Ein-Beobachtungs-Zellen), im `full`-Beispiel 100 von 129 (Median 0,47, Spanne
0,04–0,99; Posterior-SD 0,08–1,01; Skalenfaktor 0,30–9,41). Im Nachlauf `full` reichen die
Schrumpfungsgewichte von 0,18 (Klasse 0) bis 0,99 (Klasse 1). Die vollständigen Zell- und
Skalentabellen stehen unter `ergebnisse/methode_m4_eb_{cells,group_summary,ibnr_scale}_<datensatz>.csv`.

Vergleich mit harter M4-Bündelung (Overall-Abdeckungs-/PIT-Score; kleiner `n`, illustrativ):

| Datensatz | Variante | Abdeckungsfehler | PIT-Fehler | Score | mittlerer CRPS | Rang |
|---|---|---:|---:|---:|---:|---:|
| `minimal` | `fixed_min_pool_size_5` | 0,172 | 0,033 | 0,206 | 10.934,5 | 1 |
| `minimal` | `eb_point` | 0,194 | 0,040 | 0,234 | 9.449,1 | 2 |
| `minimal` | `eb_uncertainty` | 0,194 | 0,053 | 0,248 | 9.689,6 | 3 |
| `minimal` | Baseline | 0,217 | 0,047 | 0,263 | 11.305,0 | 4 |
| `full` | Baseline | 0,376 | 0,002 | 0,379 | 32.630,3 | 1 |
| `full` | `fixed_min_pool_size_5` | 0,421 | 0,036 | 0,456 | 38.152,4 | 2 |
| `full` | `eb_point` | 0,420 | 0,085 | 0,505 | 62.571,8 | 3 |
| `full` | `eb_uncertainty` | 0,420 | 0,086 | 0,505 | 78.041,3 | 4 |

Im `minimal`-Beispiel verbessert der EB-Prototyp den Score gegenüber der Baseline und den
mittleren CRPS gegenüber allen anderen Varianten, ohne die harte Bündelung zu schlagen; im
`full`-Beispiel bleibt die Baseline vorn, und die IBNR-Abdeckung verschlechtert sich durch das
EB-Pooling (Overall-Known-claims-Abdeckung 95 % in der Sicht `claims` 0,600 Baseline vs. 0,600
`eb_point` bzw. 0,601 `eb_uncertainty`, in der Sicht `gross` 0,574 vs. 0,575; IBNR-Zellen 0,200
Baseline vs. 0,000 `eb_point`/`eb_uncertainty`). Die Weitergabe der Pooling-Unsicherheit
ändert im `full`-Beispiel den mittleren CRPS (62.572 → 78.041), während Coverage/PIT nahezu
gleich bleiben. Die vollständigen Coverage-, Ranking-, Gruppen-, Pool- und Metadatentabellen
stehen unter
`ergebnisse/methode_m4_eb_{coverage,ranking,groups,pool_summary,metadata}_<datensatz>.csv`.
Das ist ein Prototyp auf kleinen Beispieldaten; im FR/Proxy-only-Lauf auf CASdatasets wurde
EB-Punkt/EB-Unsicherheit mitgeprüft ([`Realdaten.md`](Realdaten.md)), die Prüfung auf deutschen
Realbeständen bleibt zurückgestellt. Keine Variante wird Default, und eine fachliche Bewertung,
ob das EB-Pooling gegenüber der festen Bündelung überhaupt Mehrwert bietet, steht aus.

### Gekürzte Historien nach 3.2.7

`skripte/methode_m4.R` schreibt den Beitrag gekürzter Historien nach
`ergebnisse/methode_m4_history_<datensatz>.csv`: Im `minimal`-Beispiel stammen 40 von 171
Poolzeilen (4 Schäden), im `full`-Beispiel 1.488 von 8.510 Poolzeilen (150 Schäden) aus
Anfalljahren vor `first_orig_year = 1989`. `sicr` berücksichtigt diese Alt-Schäden bereits in den
Pretail-/Nachlaufpools und schätzt ihr `Large_since` über `expected_year_of_growing_large` (in
allen Fällen `Origin_year + 2`); in `generate_claims_list()` (Originjahr `>= first_orig_year`)
und damit in den bekannten Schäden sowie den IBNR-Pools kommen sie nicht vor. Eine eigene
Historien-Erweiterung ist für die Poolnutzung daher nicht nötig. Der Owner hat am 2026-12-16
Option (A) bestätigt: Der Ausschluss aus bekannten Schäden/IBNR-Pools bleibt paperkonformer
Default; Optionen, Vor-/Nachteile und Messbelege stehen in
[`M4_AltSchaeden.md`](M4_AltSchaeden.md).

### Schätzung des Jahres des Großwerdens aus vollen Jahrgängen (3.2.7)

`prepare_data_growing_large()` schätzt das Jahr des Großwerdens aus den vollständigen
Jahrgängen statt über den festen Parameter `expected_year_of_growing_large = 3` und speist die
geschätzte `Large_since` nur für gekürzte Historien ein. Der Messlauf schreibt
`ergebnisse/methode_m4_growing_large_<datensatz>.csv` und
`ergebnisse/methode_m4_growing_large_distribution_<datensatz>.csv` sowie die Wirkung als
Variante `estimate_growing_large_median` in `ergebnisse/methode_m4_effect_<datensatz>.csv`.

Schätzung auf den Beispielbeständen (`first_orig_year = 1989`):

| Datensatz | Schäden volle Historie | Mittel | Median | Modus | Min / Max | Schätzung Median (Default) | Mittel gerundet | Modus | Schäden gekürzt |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `minimal` | 15 | 4,27 | 2 | 1 | 1 / 26 | 2 | 4 | 1 | 4 (169 Zeilen) |
| `full` | 788 | 2,79 | 2 | 1 | 1 / 27 | 2 | 3 | 1 | 150 (6.209 Zeilen) |

Die Verteilung ist stark rechtsschief (in `full` entfallen 349 von 788 Schäden auf
Abwicklungsjahr 1 und 196 auf Jahr 2; ein einzelner Ausreißer mit Jahr 26 prägt im `minimal`
das Mittel). Deshalb ist der Median der Default; Mittel und Modus werden nur ausgewiesen. Die
Schätzung ändert nur die Poolzugehörigkeit der gekürzten Historien (im `minimal` liegen alle
vier, im `full` alle 150 Alt-Schäden im Nachlauf; die Pretail-Pools bleiben in `minimal`
unverändert); bekannte Schäden, Historie und IBNR-Pools sind identisch. Das ist eine
Illustration auf kleinen Beispieldaten; die Übertragung auf deutsche Realbestände und die
Rechtszensierung junger Jahrgänge (`Origin_year` nahe `last_orig_year`) bleiben zurückgestellt
([`Realdaten.md`](Realdaten.md)); der FR/Proxy-only-Lauf auf CASdatasets ist dort dokumentiert.

Wirkung auf Best Estimate und Verteilung (brutto; IBNR-Anteil separat; gleiche Seeds
`12345 .. 12345 + n - 1`; `minimal` n = 10, `full` n = 5):

| Datensatz | Variante | Brutto-Mittel | IBNR-Mittel | Brutto-SD | VaR 95 % | TVaR 95 % | Netto-Mittel |
|---|---|---:|---:|---:|---:|---:|---:|
| `minimal` | Baseline (`expected_year = 3`) | 3.124.023 | 1.261.701 | 891.284 | 4.348.515 | 4.677.048 | 2.249.773 |
| `minimal` | Schätzung Median (`2`) | 3.158.967 | 1.271.639 | 911.196 | 4.420.815 | 4.752.327 | 2.274.495 |
| `full` | Baseline (`expected_year = 3`) | 122.492.403 | 18.474.783 | 3.037.492 | 125.618.826 | 125.967.667 | 75.546.092 |
| `full` | Schätzung Median (`2`) | 121.361.612 | 18.616.181 | 2.799.328 | 124.266.886 | 124.690.700 | 74.807.789 |

Die adaptiven Schwellen (`adaptive_target_rel_se`, `adaptive_max_pool_size`,
`adaptive_pool_threshold()`) und ihre M3-Validierung im Vignettenbeispiel sind umgesetzt;
Defaults bleiben paperkonform, die Baseline bleibt ohne Bündelung. Die optionale
hierarchische/empirische-Bayes-Variante mit ausgewiesener Pooling-Unsicherheit (Punkt 8) ist
über `eb_pool_shrinkage()` und `eb_pooling` als Prototyp umgesetzt und auf Beispieldaten
gemessen; sie bleibt optional und ohne Default-Wirkung. Der Owner hat den
Alt-Schäden-Ausschluss am 2026-12-16 als Option A bestätigt
([`M4_AltSchaeden.md`](M4_AltSchaeden.md)). Die Prüfung/Kalibrierung des 3.2.7-Schätzers, der
Schwellen und des EB-Poolings auf deutschen Realbeständen (inklusive junger, rechtszensierter
Jahrgänge) bleibt zurückgestellt ([`Realdaten.md`](Realdaten.md)); der FR/Proxy-only-Lauf auf
CASdatasets steht dort.

## M5 — Nachlauf, Renten-Nachlauf und Langlebigkeit

`source("methode/M5.R")` lädt die Tail-Faktor- und Szenariofunktionen aufbauend auf
`M2.R`:

- **`tail_factor_form(dev_year, start_of_tail, end_of_tail, form = c("linear", "power",
  "exponential"), shape = 1, rate = 1)`** verallgemeinert den linearen Tail-Faktor aus `sicr`
  1.1.1 mit `u = (dev_year - start_of_tail) / (end_of_tail - start_of_tail + 1)`: linear
  `1 - u` (Default, identisch zu `sicr::tail_factor()`), Power `(1 - u)^shape` und Exponential
  `(exp(-rate * u) - exp(-rate)) / (1 - exp(-rate))` (Grenzfall `rate = 0` linear). Für
  `dev_year <= start_of_tail` gilt 1, oberhalb von `end_of_tail` 0. `shape > 1` bzw.
  `rate > 0` fällt früher ab (kleinere Faktoren im Inneren), `shape < 1` bzw. `rate < 0`
  später; der Default bleibt paperkonform linear.
- **`stress_mortality(mortality = NULL, age_shift = NULL, age_shift_delta = 0,
  mortality_factor = 1)`** erzeugt Sterblichkeits- und Altersverschiebungsszenarien über die
  vorhandenen `mortality`-/`age_shift`-Strukturen. Sterbewahrscheinlichkeiten werden mit
  `mortality_factor` skaliert und auf [0, 1] gekappt; das Terminalalter je Geschlecht bleibt
  bei 1, damit die Eingaben für `sicr()` gültig bleiben. `age_shift_delta` verschiebt alle
  `Age_shift`-Werte ganzzahlig (negativ bedeutet jüngeres Alter, also längere Rentenlaufzeit).
  Zurückgegeben werden die geänderten Dataframes `mortality` und `age_shift`.
- **`generation_table(mortality = NULL, age_shift = NULL, cohort_trend = 0,
  reference_year = NULL)`** erzeugt eine optionale Generationstafel als kohortenspezifische
  Altersverschiebung über die vorhandene `age_shift`-Struktur:
  `Age_shift_neu = round(Age_shift + cohort_trend * (Birth_year - reference_year))`
  (ganzzahlig, weil `sicr` `Age_shift` intern als ganze Zahl verwendet). `cohort_trend` ist
  die Änderung der Altersverschiebung je Geburtsjahrgang; negativ bedeutet niedrigere
  Mortalität/längere Rentenlaufzeit für jüngere Jahrgänge, positiv den umgekehrten Stress.
  `reference_year` ist default die abgerundete Mitte des `Birth_year`-Bereichs der Tafel;
  `cohort_trend = 0` gibt `mortality` und `age_shift` unverändert zurück. `mortality` wird
  validiert und unverändert durchgereicht: Da `sicr` die Sterbetafel nur nach Geschlecht und
  Alter führt, entsteht die Generationstafel über die vorhandene Kohortenstruktur von
  `age_shift`, ohne `mortality` oder `sicr` zu ändern.
- **`sicr_tail_scenario_run(base, overrides = list(), n = 1, seed = 12345, level = 0.95,
  progress = FALSE, cache = NULL)`** ist die Szenario-Hülle um `sicr()` für alle M2-Konfigurationsfelder
  plus `tail_form`, `tail_shape`, `tail_rate` und `annuity_tail` (`"shared"` Default oder
  `"none"`); `age_shift`/`mortality` werden als normale Overrides übergeben. Die lineare Form
  ruft `sicr()` und `generate_pools()` unverändert auf; nichtlineare Formen setzen `tail_factor`
  nur in einer lokalen Kind-Umgebung für Poolbau und Simulation (kein Eingriff in den
  Paket-Namespace). Bei `annuity_tail = "none"` ersetzt nur eine lokale Kopie von `sicr()` den
  Tail-Faktor-Aufruf der künftigen Rentenzahlungen durch `1`; Schadenzahlungen und Pools bleiben
  unverändert, die Rente läuft mit ihrer eigenen Sterblichkeit und ihrem Auszahlungsverlauf.
  Realisationen laufen gebatcht (`sicr_batch()`, je Realisation exakt `sicr(n = 1)`)
  mit denselben gekoppelten Seeds `seed .. seed + n - 1`, der
  Sitzungs-Zufallsseed wird wiederhergestellt. Zurückgegeben werden je Realisation `gross`,
  `ceded`, `net`, `claim_payments`, `active_annuities`, `future_annuities`, `ibnr`,
  `rv_share = ceded / gross` sowie Kennzahlen (Mittel, SD, Median, VaR, TVaR; `rv_share_mean`
  ist der Mittelwert des Anteils je Realisation, nicht der Quotient der Mittel).
- **`sicr_tail_scenarios(base, scenarios, n, seed, include_baseline = TRUE, level, progress,
  cache = NULL)`**
  wertet eine benannte Liste von Overrides mit gekoppelten Seeds aus und liefert die
  Szenariotabelle mit Attributen (`seed_range`, `overrides`, `realisations`); `sicr_tornado()`
  aus `M2.R` sortiert sie für `gross_mean`, `rv_share_mean`, `net_mean` usw. Ohne `cache`
  teilt der Aufruf die vorbereiteten Fälle zwischen den Szenarien.
- **`sicr_tail_scenario_grid(base, age_shift_step = 2, mortality_factors = c(0.8, 1.2),
  generation_trends = c(-0.05, 0.05))`**
  erzeugt die Standardvarianten `M_low`/`M_high` (`start_of_tail` ±2), `T_low`/`T_high`
  (`end_of_tail` ∓10/±10), `tail_fast`/`tail_slow` (Power `shape = 2`/`0.5`),
  `tail_exponential` (`rate = 1`), `annuity_tail_separate` (`annuity_tail = "none"`),
  `age_shift_longevity`/`age_shift_adverse` (`age_shift_delta = -/+2`),
  `generation_longevity`/`generation_adverse` (Generationstafel mit `cohort_trend = -/+0.05`
  Altersverschiebungsjahren je Geburtsjahr, sofern `base$age_shift` vorhanden ist) sowie
  `mortality_longevity`/`mortality_adverse` (`mortality_factor = 0.8`/`1.2`). Die Szenarien
  sind optionale Sensitivitäten; ohne Overrides bleibt alles wie in `sicr` 1.1.1.
- **`sicr_tail_scenario_calibration(base, scenarios = NULL, n = 10, seed = 12345,
  valuation_year = NULL, levels = c(0.5, 0.9, 0.95), views = c("claims", "annuities",
  "gross", "rv"), groups = c("reserve_class", "origin_year", "dev_year"),
  paid = NULL, reserved = NULL, benchmarks = NULL, include_baseline = TRUE,
  progress = FALSE, horizons = 1, cache = NULL)`**
  wertet die M5-Szenarien im Vignettenbeispiel aus: `base` wird auf `valuation_year`
  (Default `last_orig_year - 1`, im Beispiel 2022) gekürzt, Ist-Zahlungen der
  Folgejahre (`valuation_year + 1 .. valuation_year + horizons`, Default ein Jahr;
  `horizons` und optional `cache` werden als letzte Argumente angehängt) werden wie in `skripte/methode_m3.R` aus
  `claims_data`, `An_payment_cal` und über `xl_cashflow()` für den RV-Anteil gebildet;
  die Serien laufen wie dort ohne Exposure/IBNR-Zeilen und werten die bekannten Schäden
  gegen die Ist-Zahlungen über alle Horizonte aus. Je Szenario laufen `sicr_series`-artige
  Realisationen mit denselben gekoppelten Seeds `seed .. seed + n - 1` durch die
  M5-Tail-/Sterblichkeits-/Rentenhülle (gebatcht mit `sicr_batch()`, je Realisation
  exakt `sicr(n = 1)` für alle Sichten);
  `distribution_coverage()` aus `M3.R` liefert Abdeckung, PIT und CRPS je Sicht (Zellen
  über alle Horizonte) sowie `delta_*` gegen die Baseline. Optional wird `ultimate_backtest()`
  aus `M3.R` auf die übergebenen historischen Dreiecke angewandt und als
  `ultimate`/`ultimate_summary` mitgeführt; das Ultimate-Backtesting hängt nicht vom
  Szenario ab und dient als historischer Abgleich. Defaults bleiben unverändert
  paperkonform; `coverage_detail` hält die vollen Gruppentabellen; `backtest_years` und
  `horizons` stehen im Ergebnis und als Attribute. Der Sitzungs-Zufallsseed wird
  wiederhergestellt.
- **`sicr_tail_calibration_diagnostic(base, scenarios = NULL, n = 10, seed = 12345,
  valuation_year = NULL, horizons = 1, levels = c(0.5, 0.9, 0.95), views = c("claims",
  "annuities", "gross", "rv"), groups = c("reserve_class", "origin_year", "dev_year"),
  paid = NULL, reserved = NULL, benchmarks = NULL, include_baseline = TRUE,
  data_origin = NULL, portfolio_label = NULL, progress = FALSE, cache = NULL)`**
  baut auf `sicr_tail_scenario_calibration()` auf und macht die Diagnose als
  Empfehlung/Entscheidungsvorlage lesbar. `data_origin` muss ausdrücklich `"synthetic"`,
  `"example"` oder `"real"` sein; `portfolio_label` benennt den Bestand. Zurückgegeben
  werden zusätzlich `ranking`/`ranking_by_view` (`coverage_error + pit_error` als
  illustrativer Score, `mean_crps`, `mean_delta_crps`, `delta_score_vs_baseline`),
  `recommended_scenario`, `topic_evidence` für `tail_m_t_form`, `annuity_tail` und
  `mortality_generation`, `recommendation`, `decision_template` mit Optionen A/B/C
  (`status = "owner_decision_required"`), `limitations`, `metadata`
  (`default_changed = FALSE`, Herkunft und Horizonte) und die vollständige Kalibrierung
  in `calibration`. Es wird kein Default geändert; auf Beispiel-/synthetischen Daten ist
  die Ausgabe ausdrücklich `illustrativ`, auf `"real"` `diagnose_realbestand`. Die
  Entscheidungsvorlage steht in [`M5_Entscheidung.md`](M5_Entscheidung.md).
- **`sicr_tail_scenario_timeseries(base, specs, scenarios = NULL, n = 10,
  seed = 12345, levels = c(0.5, 0.9, 0.95), views = c("claims", "annuities",
  "gross", "rv"), groups = c("reserve_class", "origin_year", "dev_year"),
  paid = NULL, reserved = NULL, benchmarks = NULL, include_baseline = TRUE,
  drift_tolerance = 0.05, progress = FALSE, cache = NULL)`** führt eine benannte Liste von
  Versionssätzen (`specs`) durch `sicr_tail_scenario_calibration()`. Jeder Eintrag nennt
  `valuation_year` und optional `base`/`base_overrides`, ein `package_version`-Label
  (Default: installierte `sicr`-Version) und eigene `scenarios`. Die Reihenfolge von `specs`
  bestimmt die Driftrichtung; derselbe Seed koppelt die Realisationen über die Stichtage.
  `coverage` enthält je Zeile `version_set`, `package_version`, `valuation_year`,
  `backtest_year`, `prev_version_set`, `drift_*` und `drift_hint`/`drift_detail` gegen den
  vorherigen Eintrag (Abdeckung/PIT absolut, CRPS relativ, Schwelle `drift_tolerance`);
  `ultimate` enthält je Eintrag die Ultimate-Kennzahl am Stichtag samt Drift-Hinweis und
  nutzt dafür die gemeinsam übergebenen Dreiecke `paid`/`reserved` (per-spec
  `base`/`base_overrides` ändern nur die Coverage, nicht das Ultimate); `runs`
  protokolliert Stichtag, Paketversions-Label, Szenariozahl und Seed-Bereich (die Laufzeit
  steht im R-Objekt, nicht in der versionierten CSV). Fehlt die passende Szenario-/Sicht-
  bzw. Portfoliozeile im vorherigen Eintrag (z. B. bei eigenen `scenarios` je Eintrag),
  bleiben `prev_version_set`, `drift_*` und `drift_hint` NA. Der Drift-Hinweis ist eine
  Schwellenmarkierung, keine Signifikanzaussage; Defaults bleiben paperkonform.

Beispiel aus der Repo-Wurzel:

```r
source("methode/M5.R")
base <- list(claims_data = minimal_claims_data_xmpl, historic_indices = historic_indices_xmpl,
             first_orig_year = 1989L, last_orig_year = 2023L, threshold = 400000,
             reserve_classes = c(1, 200001, 400001, 700001, 1400001),
             pool_of_annuities = minimal_pool_of_annuities_xmpl, index_year = 2022L,
             index_gross_future = 0.03, index_re_future = 0.02,
             years_for_pools = 2014:2023, years_for_ibnr_pools = 2014:2023,
             start_of_tail = 17, end_of_tail = 50,
             lower_outlier_limit = -Inf, upper_outlier_limit = Inf,
             exposure = exposure_xmpl, active_annuities = minimal_active_annuities_xmpl,
             age_shift = age_shift_xmpl, mortality = mortality_xmpl,
             reinsurance = reinsurance_xmpl)
grid <- sicr_tail_scenario_grid(base)
res <- sicr_tail_scenarios(base, grid, n = 10, seed = 12345L)
sicr_tornado(res, metric = "gross_mean")
sicr_tornado(res, metric = "rv_share_mean")
```

### Renten-Nachlauf: belegter Verdacht

`tests/methode/test-M5.R` prüft den bisher unbelegten Verdacht aus
[`analyse/A_kernsimulation.md`](../analyse/A_kernsimulation.md) mit einem vollständigen
Rentenbeispiel (Schadendaten, Pool, `pool_of_annuities`, `mortality`, `age_shift`).
Schaden A tritt 2010 in den Nachlauf (`start_of_tail = 5`, `end_of_tail = 10`); 2011 wird aus
dem Nachlaufpool der Klasse 2 eine neue Rente über 1.000 p.a. (Eintritt 2009, Aktivierung im
Nachlaufjahr `Dev = 6`) gezogen. Mit `q(85) = 1` und Geburtsjahr 1940 läuft der vereinbarte
Strom 17 Jahre (Spalten 1–17), also auch nach dem Nachlaufende (`Dev = 10` entspricht
Spalte 5). `sicr` 1.1.1 multipliziert den gesamten 130-Jahres-Cashflow mit dem einen
`tail_factor(6, 5, 10) = 5/6`: die Summe sinkt von 17.000 auf 14.166,67, und jede Spalte -
auch die Spalten 6–17 nach `T` - ist exakt `5/6` des unskalierten Pfads; die Schadenzahlung
im Ziehjahr ist ebenfalls `5/6` (83,33 statt 100). Das belegt die zu starke Kürzung
länger laufender vereinbarter Renten. Die getrennte Behandlung ist als optionale
Sensitivitätsvariante `annuity_tail = "none"` umgesetzt: künftige Rentenzahlungen werden
nicht mit dem Schadentail-Faktor des Entstehungsjahres skaliert, sondern laufen mit ihrer
eigenen Sterblichkeit und ihrem Auszahlungsverlauf; Schadenzahlungen, Pools und der Default
(`annuity_tail = "shared"`) bleiben unverändert paperkonform.

Messung im vollständigen Rentenbeispiel (deterministisch, Seed 1, `tail_factor(6, 5, 10) = 5/6`):

| Variante | Schadenzahlung Ziehjahr | künftige Rente | aktive Renten | Brutto |
|---|---:|---:|---:|---:|
| `shared` (Default) | 83,33 | 14.166,67 | 0 | 14.250,00 |
| `none` (getrennter Rentenpfad) | 83,33 | 17.000,00 | 0 | 17.083,33 |

Die künftige Rente steigt damit um 2.833,33 (+20,0 %), das Brutto um 2.833,33 (+19,9 %);
die Schadenzahlung im Ziehjahr bleibt in beiden Varianten `100 × 5/6`, und die Renten-
Komponente wird in den Realisationen/Kennzahlen getrennt von `claim_payments` und
`active_annuities` ausgewiesen. Eine Default-Änderung ist bewusst nicht eingebaut.

### Messung auf den Beispieldaten

Aufruf aus der Repo-Wurzel (Seed 12345, gekoppelte Realisationsseeds `seed .. seed + n - 1`,
R 4.3.3, sicr 1.1.1, 2026-12-15 UTC; Laufzeit inklusive Neuaufbau je Szenario):

```sh
Rscript skripte/methode_m5.R minimal 5
Rscript skripte/methode_m5.R full 2
```

Baseline (`linear`, unveränderte Sterbetafel/Altersverschiebung):

| Datensatz | n | Brutto-Mittel | IBNR-Mittel | Schadenzahlungen | aktive Renten | künftige Renten | RV-Mittel | RV-Anteil | Netto-Mittel | Laufzeit |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `minimal` | 5 | 3.255.043 | 1.318.945 | 1.830.530 | 105.567 | 0 | 911.516 | 0,2815 | 2.343.527 | 8,13 s |
| `full` | 2 | 123.934.642 | 18.827.782 | 90.865.194 | 9.932.776 | 4.308.891 | 47.794.663 | 0,3857 | 76.139.979 | 20,09 s |

Wirkung der Szenarien auf Best Estimate (brutto), RV-Anteil und Netto (Werte gerundet;
Δ gegen Baseline; RV-Anteil = Mittel des Anteils zediert/brutto je Realisation):

| Datensatz | Szenario | Brutto-Mittel | Δ Brutto | RV-Anteil | Δ RV-Anteil | Netto-Mittel |
|---|---|---:|---:|---:|---:|---:|
| `minimal` | `M_high` | 2.398.447 | −26,32 % | 0,2679 | −4,82 % | 1.754.523 |
| `minimal` | `T_low` | 2.604.500 | −19,99 % | 0,2687 | −4,52 % | 1.905.224 |
| `minimal` | `M_low` | 2.717.182 | −16,52 % | 0,2808 | −0,24 % | 1.950.990 |
| `minimal` | `T_high` | 3.525.197 | +8,30 % | 0,2902 | +3,09 % | 2.509.667 |
| `minimal` | `tail_slow` | 3.494.608 | +7,36 % | 0,2881 | +2,37 % | 2.494.719 |
| `minimal` | `tail_fast` | 3.095.598 | −4,90 % | 0,2752 | −2,22 % | 2.247.031 |
| `minimal` | `tail_exponential` | 3.166.428 | −2,72 % | 0,2787 | −0,98 % | 2.287.912 |
| `minimal` | `mortality_longevity` | 3.294.128 | +1,20 % | 0,2828 | +0,47 % | 2.367.108 |
| `minimal` | `mortality_adverse` | 3.233.211 | −0,67 % | 0,2806 | −0,30 % | 2.330.606 |
| `minimal` | `age_shift_longevity` | 3.257.621 | +0,08 % | 0,2814 | −0,00 % | 2.345.332 |
| `minimal` | `age_shift_adverse` | 3.255.043 | +0,00 % | 0,2815 | +0,00 % | 2.343.527 |
| `minimal` | `generation_longevity` | 3.257.621 | +0,08 % | 0,2814 | −0,00 % | 2.345.332 |
| `minimal` | `generation_adverse` | 3.255.043 | +0,00 % | 0,2815 | +0,00 % | 2.343.527 |
| `full` | `tail_fast` | 165.559.989 | +33,59 % | 0,4146 | +7,50 % | 96.872.000 |
| `full` | `T_low` | 139.161.130 | +12,29 % | 0,4256 | +10,36 % | 79.614.544 |
| `full` | `tail_slow` | 128.456.635 | +3,65 % | 0,3900 | +1,13 % | 78.364.341 |
| `full` | `M_low` | 128.223.949 | +3,46 % | 0,3891 | +0,90 % | 78.327.556 |
| `full` | `M_high` | 127.861.140 | +3,17 % | 0,3752 | −2,72 % | 79.881.904 |
| `full` | `mortality_longevity` | 126.929.628 | +2,42 % | 0,3914 | +1,49 % | 77.252.036 |
| `full` | `T_high` | 126.319.000 | +1,92 % | 0,3829 | −0,73 % | 77.983.069 |
| `full` | `mortality_adverse` | 121.769.116 | −1,75 % | 0,3817 | −1,03 % | 75.292.078 |
| `full` | `annuity_tail_separate` | 124.643.224 | +0,57 % | 0,3854 | −0,08 % | 76.613.527 |
| `full` | `age_shift_adverse` | 123.315.357 | −0,50 % | 0,3848 | −0,23 % | 75.869.045 |
| `full` | `age_shift_longevity` | 124.477.418 | +0,44 % | 0,3868 | +0,30 % | 76.329.470 |
| `full` | `generation_adverse` | 123.641.963 | −0,24 % | 0,3851 | −0,13 % | 76.022.751 |
| `full` | `generation_longevity` | 124.169.519 | +0,19 % | 0,3861 | +0,11 % | 76.230.148 |
| `full` | `tail_exponential` | 124.137.580 | +0,16 % | 0,3837 | −0,50 % | 76.491.341 |

Die vollständigen Szenariotabellen und Tornados stehen unter
`ergebnisse/methode_m5_scenarios_<datensatz>.csv` und
`ergebnisse/methode_m5_tornado_{gross,rv,net}_<datensatz>.csv`. Die nichtlineare Tail-Form
wirkt in den Beispielen teils stärker als M/T, weil sie die Hochskalierung der historischen
Nachlaufpools auf `M+1` verändert (nicht nur die Abzinsung späterer Jahre); das ist eine
Modellwahl und muss an Nachlaufdiagnosen/Backtesting kalibriert werden, nicht als Default
dienen. `minimal` ist mit `n = 5` stark verrauscht (`age_shift_adverse` trifft zufällig
denselben Draw wie die Baseline); `full` zeigt die erwartete Richtung: Langlebigkeit
(negativer Age-Shift bzw. `mortality_factor < 1`) erhöht Best Estimate und RV-Anteil,
höhere Sterblichkeit senkt beide. Die Generationstafel wirkt im `full`-Beispiel ebenfalls in
die erwartete Richtung, aber schwächer als der parallele Age-Shift-Stress ±2: bei
`cohort_trend = -0,05` (jüngere Jahrgänge leben länger) steigen aktive Renten von 9.932.776
auf 10.101.585 (+1,70 %), Brutto-Mittel auf 124.169.519 (+0,19 %) und RV-Anteil auf 0,3861
(+0,11 % relativ); bei `+0,05` sinken aktive Renten auf 9.786.282 (−1,46 %), Brutto auf
123.641.963 (−0,24 %) und RV-Anteil auf 0,3851 (−0,13 % relativ). Das ist eine
Sensitivitätsannahme je Geburtsjahr (±0,05 Altersverschiebungsjahre, Bezugsjahr 1966 aus der
Mitte der `age_shift_xmpl`-Tafel), keine kalibrierte Generationenstereblichkeit; im
`minimal`-Beispiel mit `n = 5` wirkt sie nur über die wenigen aktiven Renten und fällt dort
mit dem Age-Shift-Stress zusammen. Die getrennte Renten-Sensitivität wirkt im `full`-
Datensatz erwartungsgemäß: die künftigen Renten steigen von 4.308.891 auf 5.010.519
(+16,3 %), Schadenzahlungen und aktive Renten bleiben unverändert, Brutto steigt um
708.582 (+0,57 %) und der RV-Anteil sinkt leicht um 0,076 % relativ (rund 0,03
Prozentpunkte); im `minimal`-
Datensatz werden in den 5 Realisationen keine künftigen Renten gezogen, daher ist die
Wirkung dort 0.

### Kalibrierungs-/Diagnoseauswertung (erster Schritt)

Aufruf aus der Repo-Wurzel (Seed 12345, gekoppelte Realisationsseeds, Reservierung 2022, Ist
2023, Benchmark 10 % illustrativ; R 4.3.3, sicr 1.1.1, 2026-12-15 UTC):

```sh
Rscript skripte/methode_m5_backtest.R minimal 5
Rscript skripte/methode_m5_backtest.R full 2
```

Die Baseline-Abdeckung entspricht bei gleichem `n` der M3-Messung (die M3-CSV nutzt für
`minimal` `n = 10`, hier `n = 5`, daher weichen die minimal-Werte dort ab; `full` mit `n = 2`
stimmt mit der M3-CSV überein); `delta_*` ist die Abweichung eines Szenarios von der
paperkonformen Baseline. Auszug der
Abweichungen (vollständige Tabellen unter
`ergebnisse/methode_m5_backtest_coverage_<datensatz>.csv` und
`ergebnisse/methode_m5_backtest_groups_<datensatz>.csv`):

| Datensatz | n | Sicht | Baseline Abdeckung 50/90/95 % | PIT | CRPS | stärkste Δ CRPS gegen Baseline |
|---|---:|---|---|---:|---:|---|
| `minimal` | 5 | Schadenzahlungen | 0,733 / 0,733 / 0,733 | 0,533 | 11.191,1 | `M_high` −1.092,5; `M_low` −620,0; `tail_slow` +7,4 |
| `minimal` | 5 | Renten | 0,867 / 0,867 / 0,867 | 0,567 | 279,5 | keine (alle 0,0) |
| `minimal` | 5 | brutto | 0,667 / 0,667 / 0,667 | 0,560 | 11.418,9 | `M_high` −1.092,5; `M_low` −671,6; `tail_fast` +6,9 |
| `minimal` | 5 | RV-Anteil | 0,800 / 0,800 / 0,800 | 0,373 | 1.287,8 | `M_high` +113,1; `M_low` +27,9; `T_low` −12,7 |
| `full` | 2 | Schadenzahlungen | 0,550 / 0,595 / 0,600 | 0,501 | 13.140,4 | `M_high` −291,3; `T_low` −257,1; `tail_fast` +676,8 |
| `full` | 2 | Renten | 0,874 / 0,875 / 0,875 | 0,491 | 664,9 | `M_low` −7,0; `M_high` −2,9; `annuity_tail_separate` +0,4 |
| `full` | 2 | brutto | 0,524 / 0,568 / 0,574 | 0,494 | 13.462,0 | `M_high` −308,3; `T_low` −248,5; `tail_fast` +665,3 |
| `full` | 2 | RV-Anteil | 0,543 / 0,546 / 0,548 | 0,335 | 3.791,0 | `M_high` −222,5; `T_low` −56,1; `M_low` +302,4 |

Das historische Ultimate-Backtesting auf den Beispieldreiecken bleibt unverändert zum
M3-Befund (`claims`: Mittel 0,363, 33/34 Jahre über Benchmark 10 %, 0 über eigener Historie;
`annuities`: Mittel 0,101, 8/29 über Benchmark, 3 über eigener Historie; Datei
`ergebnisse/methode_m5_backtest_ultimate_<datensatz>.csv`). Es ist szenariounabhängig, weil die
Dreiecke historische Ist-/Reservewerte enthalten; die szenarioabhängige Evidenz liefert die
Verteilungsabdeckung im Vignettenbeispiel. Die Abweichungen sind klein und nicht einheitlich:
`M_high`/`T_low` verbessern die CRPS der Schadenzahlungen leicht, `tail_fast` verschlechtert
sie im `full`-Beispiel; die Abdeckung selbst ändert sich kaum, die PIT-Werte bleiben um 0,5
bzw. beim RV-Anteil um 0,33–0,38. Der einjährige Horizont (2023) erfasst Sterblichkeits-,
Age-Shift- und Generationstafel-Szenarien sowie die getrennte Renten-Tail-Behandlung kaum (in
der Tabelle 0,0 bzw. kleine Änderungen), obwohl ihre langfristige Best-Estimate-Wirkung in der
M5-Szenariotabelle sichtbar ist; für deren Kalibrierung braucht es mehrere Horizonte und
Realbestände. Daher wird kein Default geändert: M, T, Tail-Form, gemeinsamer Renten-Tail-Faktor
und unveränderte Sterbetafel/Altersverschiebung bleiben paperkonform; der Owner hat am
2026-12-16 für alle drei Themen Option A bestätigt, die Kalibrierung auf deutschen Realbeständen
ist zurückgestellt ([`Realdaten.md`](Realdaten.md)); die FR/Proxy-only-Diagnose ohne Renten/
Sterblichkeit und mit Ein-Jahres-Horizont steht dort. Das Diagnosewerkzeug mit
Mehrjahres-Horizont und die Entscheidungsvorlage stehen in [`M5_Entscheidung.md`](M5_Entscheidung.md).

### Kalibrierungsdiagnose, Empfehlung und Entscheidungsvorlage (Punkt 6)

Aufruf aus der Repo-Wurzel (Seed 12345, gekoppelte Realisationsseeds, Bewertung
2020, drei Ist-Horizonte 2021–2023, Szenario-Raster mit 15 Szenarien inklusive
Baseline, Benchmark 10 % illustrativ; R 4.3.3, sicr 1.1.1, 2026-12-15 UTC):

```sh
Rscript skripte/methode_m5_kalibrierung.R minimal 5
Rscript skripte/methode_m5_kalibrierung.R full 2
```

`skripte/methode_m5_kalibrierung.R` ruft `sicr_tail_calibration_diagnostic()`
mit `data_origin = "example"` auf. Alle Werte sind wegen der Beispiel-/Dummy-Daten,
der kurzen Historie und des kleinen `n` nur illustrativ; die
Entscheidungsvorlage mit Optionen A/B/C und den Grenzen steht in
[`M5_Entscheidung.md`](M5_Entscheidung.md). Auszug (Overall über alle drei
Horizonte; vollständige Tabellen unter
`ergebnisse/methode_m5_kalibrierung_<datensatz>_*.csv`):

| Datensatz | n | Zellen | Baseline-Abdeckung 50/90/95 % (`claims`) | PIT | CRPS | bester Score | Baseline-Score | Themenbester `tail_m_t_form` | `annuity_tail` | `mortality_generation` |
|---|---:|---:|---|---:|---:|---|---:|---|---|---|
| `minimal` | 5 | 39 | 0,744 / 0,744 / 0,744 | 0,490 | 8.521,1 | `M_high` 0,2412 | 0,2472 | `M_high` (−0,0060) | `annuity_tail_separate` (0,0000) | `age_shift_adverse` (−0,0009) |
| `full` | 2 | 2.034 | 0,508 / 0,547 / 0,556 | 0,499 | 11.884,9 | `T_low` 0,2832 | 0,2878 | `T_low` (−0,0046) | `annuity_tail_separate` (0,0000) | `mortality_adverse` (−0,0011) |

Die Score-Unterschiede sind klein und nicht einheitlich (im `full`-Beispiel hat
`T_low` den niedrigsten Abdeckungs-/PIT-Score, aber einen um 55,8 höheren
mittleren CRPS als die Baseline); die getrennte Renten-Nachlauf-Behandlung und
Sterblichkeits-/Generationstafel-Effekte werden auf drei Jahren kaum sichtbar.
Der Owner hat am 2026-12-16 für alle drei Themen Option (A) bestätigt:
paperkonforme Defaults beibehalten, keine Default-Änderung ohne
Realbestand-Validierung und neue Owner-Freigabe. Für reale Bestände wird
derselbe Aufruf mit `data_origin = "real"`, `portfolio_label`, passenden
`base`-Daten, Dreiecken und `horizons` verwendet; die deutsche Realkalibrierung
ist zurückgestellt, der FR/Proxy-only-Lauf auf CASdatasets ist in
[`Realdaten.md`](Realdaten.md) dokumentiert.

### Zeitreihe über Bewertungsstichtage und Versionssätze (M5-M3)

Ergänzend zur Einzelstichtagsauswertung führt `sicr_tail_scenario_timeseries()` mehrere
Bewertungsstichtage und/oder Versionssätze durch dieselbe M3-Abdeckungs- und
Ultimate-Auswertung und weist Abweichungen samt Drift-Hinweis gegen den vorherigen Eintrag
aus. Das ergänzende Beispiel in `skripte/methode_m5_backtest.R` nutzt drei Stichtage
2020–2022 (Indexjahresgrenze je Stichtag auf das Bewertungsjahr gesetzt, Paketversion
1.1.1), dieselben gekoppelten Seeds und die Szenarien `tail_fast`, `M_high`,
`annuity_tail_separate` und `generation_longevity` (plus Baseline):

```sh
Rscript skripte/methode_m5_backtest.R minimal 5
Rscript skripte/methode_m5_backtest.R full 2
```

Messung (2026-12-15 UTC, R 4.3.3, sicr 1.1.1, Toleranz 0,05):

| Datensatz | n | Stichtag | Abdeckung 50/90/95 % `claims` | PIT `claims` | CRPS `claims` | Δ CRPS `claims` ggü. Vorstichtag | Laufzeit Zeitreihe |
|---|---:|---:|---|---:|---:|---:|---:|
| `minimal` | 5 | 2020 | 0,769 / 0,769 / 0,769 | 0,400 | 11.485,1 | – | 13,84 s |
| `minimal` | 5 | 2021 | 0,692 / 0,692 / 0,692 | 0,508 | 4.557,3 | −60,3 % | |
| `minimal` | 5 | 2022 | 0,733 / 0,733 / 0,733 | 0,533 | 11.191,1 | +145,6 % | |
| `full` | 2 | 2020 | 0,497 / 0,549 / 0,556 | 0,492 | 12.478,5 | – | 29,65 s |
| `full` | 2 | 2021 | 0,496 / 0,536 / 0,546 | 0,510 | 11.079,9 | −11,2 % | |
| `full` | 2 | 2022 | 0,550 / 0,595 / 0,600 | 0,501 | 13.140,4 | +18,6 % | |

Drift-Hinweise (Toleranz 0,05, Abdeckung/PIT absolut, CRPS relativ): `minimal` 35 von 40
vergleichbaren Zeilen, `full` 40 von 40; im `full`-Beispiel ändern sich alle vier Sichten
zwischen den Stichtagen um mehr als die CRPS-Schwelle, im `minimal`-Beispiel bleiben einige
Zeilen (u. a. Renten-Abdeckung) unverändert. Die Ultimate-Kennzahl `claims` steigt über die
Stichtage 0,052 (2020), 0,104 (2021) und 0,117 (2022) (Drift +0,052 bzw. +0,013; nur der
erste Sprung überschreitet die Schwelle), `annuities` fällt 0,069, 0,044, 0,016 (Drift
−0,025 bzw. −0,028, unterhalb der Schwelle). Die Zeitreihe macht damit sichtbar, dass die
Abdeckungskennzahlen vom Stichtag, der gekürzten Historie und dem Ist-Jahr abhängen; wegen der
kleinen `n` und des Beispielbestands sind die Hinweise Illustration und keine Kalibrierung.
Für echte Paketversions-Drift wird je Lauf in der jeweiligen `sicr`-Umgebung gearbeitet und
das `package_version`-Label gesetzt; die übrigen Ergebnisse stehen unter
`ergebnisse/methode_m5_timeseries_{coverage,ultimate,runs}_<datensatz>.csv`.
Dieselbe Zeitreihe ist über das optionale Argument `backtest` Teil des Standardlaufs
(`sicr_standard_report()`/`skripte/methode_standard.R`): Der Standardbericht führt Coverage,
Drift-Hinweis und Ultimate-Backtesting in `backtest` und schreibt
`methode_standard_backtest_{coverage,ultimate,ultimate_series,ultimate_summary,runs}_<datensatz>.csv`
sowie die Abgrenzung `backtest_note` in der Metadatentabelle; an den Ergebnissen und Defaults
ändert sich dadurch nichts.

## M6 — Spätgroßschadenzahlen stochastisch modellieren

`source("methode/M6.R")` lädt die Zählschicht aufbauend auf `M2.R`; `sicr` 1.1.1 bleibt
unverändert und die deterministische Erwartung bleibt Vergleichsfall:

- **`ibnr_count_model(large_claims_list, first_orig_year, last_orig_year, exposure = NULL,
  years_for_ibnr_pools = NULL, method = c("auto", "poisson", "negbin", "deterministic",
  "bootstrap"), dispersion_alpha = 0.05, alpha_method = c("moments", "mle"),
  cell_pooling = c("none", "origin_cohort"), cell_pool_width = 2L)`** legt die Zählschicht um
  die additive Erwartungsmatrix aus `sicr::get_additive_ibnr_model()` und
  `sicr::get_expected_ibnr_numbers()`. Die Exposure wird vor dem Aufruf nach Anfalljahr sortiert
  (behebt die Positionszuordnung C-F03 an dieser Stelle); `round_expected_ibnr_numbers()` und
  `ibnr_transform2dataframe()` bleiben als deterministische Fassung (`deterministic`,
  `deterministic_claims`) erhalten. Die Überdispersion wird je historischer Zelle (Anfalljahr ×
  `Dev_year_of_growing_large`) mit `Expected = Exposure * Factor` geprüft: Pearson-`chi2 =
  sum((O - E)^2 / E)`, `df = Schätzellen - Abwicklungsjahre`, `Dispersion = chi2 / df`, oberer
  `p`-Wert der Chi-Quadrat-Verteilung. Standardmäßig sind die Schätzellen die positiven
  historischen Zellen (`cell_pooling = "none"`, dann wird `cell_pool_width` als 1 zurückgegeben
  und ist ohne Wirkung); mit `cell_pooling = "origin_cohort"` werden je
  Abwicklungsjahr aufeinanderfolgende positive Anfalljahrszellen in Blöcken der Breite `cell_pool_width`
  gebündelt (Summe von `Observed` und `Expected` je Block). Der `alpha`-Schätzer ist optional
  der Momentenschätzer `max(0, sum((O - E)^2 - E) / sum(E^2))` (`alpha_method = "moments"`,
  Default) oder die Maximum-Likelihood-Schätzung der NB2-Loglikelihood
  (`alpha_method = "mle"`, bei nicht verbesserter Loglikelihood gegenüber Poisson `alpha = 0`);
  in beiden Fällen `size = 1 / alpha`. `"auto"` wählt `"deterministic"` bei `df <= 0`,
  `"negbin"` bei signifikanter Überdispersion (`Dispersion > 1`, `p < dispersion_alpha` und
  `alpha > 0`) und sonst `"poisson"`; `"poisson"`, `"negbin"` (nur bei `alpha > 0`),
  `"deterministic"` und `"bootstrap"` (nur mit historischen Zellen positiver Erwartung) sind
  explizit wählbar; `"bootstrap"` ändert die `"auto"`-Wahl nicht. Der nichtparametrische
  `"bootstrap"` zieht je Abwicklungsjahr die historischen Zellen (Anfalljahr × Abwicklungsjahr)
  mit Zurücklegen und Gewicht `Expected = Exposure * Factor` (proportional zur Exposure je
  Abwicklungsjahr) und multipliziert die Zielerwartung mit dem beobachteten Verhältnis `O/E` der
  gezogenen Zelle; das `Expected`-gewichtete mittlere `O/E`-Verhältnis ist `sum(O)/sum(E)` (in den
  Beispieldaten 1), sodass der Mittelwert nahe der Erwartungsmatrix bleibt, und die empirische
  Verteilung der `O/E`-Verhältnisse liefert die Streuung (inklusive Nullzellen und
  Mehrfachschäden). Jedes Ziel-Abwicklungsjahr mit positiver Erwartung muss mindestens eine
  positive historische Zelle haben, sonst bricht `"bootstrap"` mit klarer Meldung ab.
  Zurückgegeben werden `expected`,
  `deterministic`, `deterministic_claims`, `alpha_method`, `cell_pooling`, `cell_pool_width`,
  `overdispersion` (Zellen `cells`, Schätzellen `estimation_cells`, `chi2`, `df`, `dispersion`,
  `p_value`, `alpha_moments_raw`, `alpha_moments`, `alpha_mle`, `alpha_raw`, `alpha`, `size`,
  `loglik_poisson`, `loglik_mle`), `bootstrap` (positive Zellen `cells`, `n_cells`,
  `n_dev_years`, `ratios` = `O/E`, `weights` = `Expected`, `ratio_mean`, `ratio_sd`,
  `missing_dev_years`), gewählte Methode mit Begründung sowie `expected_total`,
  `deterministic_total`, `rounding_difference`.
- **`draw_ibnr_counts(model, n = 1L, seed = 12345L, method = NULL)`** zieht `n`
  Zählmatrizen `[Anfalljahr, Abwicklungsjahr, Realisation]` mit Zellmittel `expected`:
  Poisson über `rpois(mu)` oder NB2 über `rnbinom(mu, size = 1 / alpha)`; Zellen mit
  `expected <= 0` bleiben 0; `"deterministic"` kopiert die gerundete Matrix; `"bootstrap"` zieht
  je Zielzelle und Abwicklungsjahr ein historisches `O/E`-Verhältnis `Expected`-gewichtet mit
  Zurücklegen, multipliziert damit die Erwartung und rundet stochastisch (`floor(x + U)`), sodass
  der Mittelwert ganzzahlig erhalten bleibt. Die Ziehung ist über `seed` reproduzierbar und stellt
  den Sitzungs-Zufallsseed wieder her.
- **`sicr_count_layer_run(base, overrides = list(), n = 10L, seed = 12345L,
  count_method = c("auto", "poisson", "negbin", "deterministic", "bootstrap"),
  count_seed = NULL,
  dispersion_alpha = 0.05, level = 0.95, progress = FALSE,
  alpha_method = c("moments", "mle"), cell_pooling = c("none", "origin_cohort"),
  cell_pool_width = 2L, collect_year = NULL)`** baut den Fall über `sicr_scenario_build()` aus M2, schätzt
  `ibnr_count_model()` mit den übergebenen `alpha_method`-/`cell_pooling`-Varianten auf
  `case$large_claims_list` und zieht die Anzahlen mit `count_seed` (Default `seed + 100000`).
  Je Realisation wird die gezogene Zählmatrix über `ibnr_transform2dataframe()` als
  `ibnr_list` in unverändertes `sicr()` eingespeist (gebatcht über `sicr_batch()` mit
  `ibnr_prepared_list`; lokale Kind-Umgebung ersetzt nur `prepare_ibnr`, kein Eingriff in
  den Paket-Namespace oder `sicr()`-Quelltext);
  die Höhen werden wie bisher aus den `sicr::prepare_ibnr()`-Pools gesampelt. Bekannte Schäden,
  Renten und Rückversicherung laufen mit denselben Seeds `seed .. seed + n - 1`; die
  Zählschicht ist methodenübergreifend über `count_seed` gekoppelt. Zurückgegeben werden
  `realisations` (brutto, bekannt/IBNR, zediert, netto, RV-Anteil, Schadenzahl),
  `metrics` (Mittel, SD, Median, VaR 95 % als `*_var`, TVaR 95 % als `*_tvar`, IBNR- und
  Zählkennzahlen, `bootstrap_n_cells`, `bootstrap_ratio_mean`, `bootstrap_ratio_sd`),
  `alpha_method`, `cell_pooling`, `cell_pool_width`, `count_model`, `counts`,
  `config`, `large_claims_list` und Laufzeit. Mit gesetztem `collect_year` liefert
  der Lauf zusätzlich `ibnr_cohorts`: je IBNR-Zelle (`Origin_year` ×
  `Dev_year_of_growing_large`), die in diesem Kalenderjahr groß wird, die
  Realisationen von Anzahl, Bruttoschaden (`Gross_sum`) und zediertem Anteil
  (`Reinsurance_sum`) im Simulationsjahr.
- **`sicr_count_layer_calibration(base, valuation_year = NULL, n = 10L,
  seed = 12345L, methods = NULL, count_seed = NULL, dispersion_alpha = 0.05,
  alpha_method = c("moments", "mle"), cell_pooling = c("none", "origin_cohort"),
  cell_pool_width = 2L, levels = c(0.5, 0.9, 0.95),
  groups = c("origin_year", "dev_year"), views = c("count", "gross"),
  progress = FALSE)`** validiert die Zählschicht mit der M3-Auswertung im
  Vignetten-/Beispielszenario (Bewertung `valuation_year`, Ist-Daten des
  Folgejahres `backtest_year`). Je Zählmethode werden die IBNR-Zellen
  ausgewertet, die im `backtest_year` groß werden: aktive Zellen sind die
  Diagonalzellen mit `expected > 0` oder Ist-Schäden; je Zelle werden Anzahl
  (`count`, `counts`-Werte) und Bruttoschaden im Ist-Jahr (`gross`, `Gross_sum`)
  als Pseudo-Schaden geführt und über `distribution_coverage()` aus M3
  ausgewertet (Intervallüberdeckung 50/90/95 %, PIT, CRPS; Gruppen
  `origin_year` und `dev_year`, ohne `reserve_class`, weil simulierte
  IBNR-Schäden vor dem Großwerden keine Reserveklasse tragen). Ist-Schäden sind
  die im `backtest_year` neu groß gewordenen Schäden mit
  `Origin_year <= valuation_year` aus den Ist-Daten; neue Anfalljahre
  (`Origin_year > valuation_year`) gehören nicht zum IBNR-Modell dieser
  Bewertung. `methods = NULL` wählt `deterministic`, `poisson`, `bootstrap` und
  nimmt `negbin` nur bei positivem `alpha` auf; `"negbin"` ist explizit wählbar,
  wenn `alpha > 0`, sonst klarer Fehler. Zurückgegeben werden `coverage`
  (Overall-Tabelle je Methode und Sicht mit `coverage_*`, `pit_*`, `crps_mean`,
  `actual_total`, `sim_mean_total`), `coverage_detail` (vollständige
  `distribution_coverage()`-Tabellen), `cells` (Zellen mit `expected`,
  `deterministic`, `actual_claims`, `actual_gross`, `active`), `actual`,
  `auto_method`, `count_model`, `methods`, `views`, `levels`, `groups`, `note`
  und Laufzeit. Die Zählmethoden werden über denselben `seed`/`count_seed`
  gekoppelt; Defaults von Zählschicht und `sicr()` bleiben unverändert.
- **`sicr_count_calibration_diagnostic(base, valuation_year = NULL, n = 5L,
  seed = 12345L, count_seed = NULL, variants = NULL,
  levels = c(0.5, 0.9, 0.95), groups = c("origin_year", "dev_year"),
  views = c("count", "gross"), data_origin = NULL,
  portfolio_label = NULL, progress = FALSE)`** führt
  `sicr_count_layer_calibration()` für ein Variantenraster aus
  `alpha_method`, `cell_pooling`, `cell_pool_width` und `dispersion_alpha`
  aus (Default sechs Varianten: Baseline `moments`/`none`/1/0,05,
  `alpha_mle`, `dispersion_alpha_0_10`, `pooling_w2`, `pooling_w3`,
  `mle_pooling_w2`) und ordnet die M3-Abdeckung als Diagnosebericht ein.
  **`data_origin` muss ausdrücklich `"synthetic"`, `"example"` oder
  `"real"` sein**, `portfolio_label` ist optional. `"negbin"` erscheint in
  einer Variante nur bei positivem `alpha`; der nichtparametrische
  O/E-Bootstrap wird wie die übrigen Methoden validiert, ändert aber die
  `"auto"`-Wahl nicht. Zurückgegeben werden `coverage`/`coverage_detail`,
  `ranking` und `ranking_method` (illustrativer Score
  `coverage_error + pit_error`, `mean_crps`, `delta_score_vs_baseline`),
  `models` (Dispersion, p-Wert, `alpha`-Momente/MLE, `"auto"`-Methode,
  Bootstrap-Zellen), `topic_evidence` und `recommendation` für
  `overdispersion_check`, `cell_pooling`, `alpha_estimator` und
  `count_layer_method`, `decision_template` mit Optionen A/B/C
  (`status = "owner_decision_required"`, Default-Wirkung nur bei C),
  `limitations`, `metadata` (`default_changed = FALSE`,
  `calibration_status = "illustrativ"` bzw. `"diagnose_realbestand"`) und
  die vollständigen Kalibrierungsläufe in `calibrations`.
- **`sicr_m6_synthetic_calibration(alpha_values = c(0, 0.05, 0.1, 0.2),
  n_sim = 100L, n_orig = 6L, n_dev = 4L, exposure = 1000,
  factors = NULL, dispersion_levels = c(0.05, 0.10),
  cell_pool_widths = c(1L, 2L, 3L),
  alpha_methods = c("moments", "mle"), levels = c(0.5, 0.9, 0.95),
  n_predict = 100L, seed = 12345L)`** kalibriert die Zählschicht auf
  synthetischen NB2-/Poisson-Daten mit bekanntem `alpha`: je Simulation
  werden Zellen (`n_orig × n_dev`) mit Erwartung `exposure * factors[dev]`
  gezogen, der Abwicklungsjahresfaktor wie in `ibnr_count_model()` aus den
  historischen Zellen geschätzt und die Pearson-Statistik sowie die
  `alpha`-Schätzer berechnet. `overdispersion` enthält Größe/Power je
  `alpha`-Wahrheit, `dispersion_level` und Zellbündelung; `alpha_estimates`
  enthält Bias, RMSE und Nullanteil je Schätzer/Bündelung;
  `m3_coverage` wertet die prädiktive Verteilung von Poisson und NB2 mit
  den geschätzten `alpha`-Werten über `distribution_coverage()` gegen eine
  bekannte NB2-/Poisson-Wahrheit aus. Reproduzierbar über `seed`, stellt
  den Sitzungs-Zufallsseed wieder her; keine Default-Änderung.

Beispiel aus der Repo-Wurzel:

```r
source("methode/M6.R")
base <- list(claims_data = minimal_claims_data_xmpl, historic_indices = historic_indices_xmpl,
             first_orig_year = 1989L, last_orig_year = 2023L, threshold = 400000,
             expected_year_of_growing_large = 3,
             reserve_classes = c(1, 200001, 400001, 700001, 1400001),
             pool_of_annuities = minimal_pool_of_annuities_xmpl, index_year = 2022L,
             index_gross_future = 0.03, index_re_future = 0.02,
             years_for_pools = 2014:2023, years_for_ibnr_pools = 2014:2023,
             start_of_tail = 17, end_of_tail = 50,
             lower_outlier_limit = -Inf, upper_outlier_limit = Inf,
             exposure = exposure_xmpl, active_annuities = minimal_active_annuities_xmpl,
             age_shift = age_shift_xmpl, mortality = mortality_xmpl,
             reinsurance = reinsurance_xmpl)
modell <- ibnr_count_model(base$large_claims_list, 1989L, 2023L,
                           exposure = base$exposure,
                           years_for_ibnr_pools = base$years_for_ibnr_pools)
modell_mle <- ibnr_count_model(base$large_claims_list, 1989L, 2023L,
                               exposure = base$exposure,
                               years_for_ibnr_pools = base$years_for_ibnr_pools,
                               alpha_method = "mle",
                               cell_pooling = "origin_cohort",
                               cell_pool_width = 3L)
lauf <- sicr_count_layer_run(base, n = 10, seed = 12345L, count_method = "poisson")
lauf_boot <- sicr_count_layer_run(base, n = 10, seed = 12345L,
                                  count_method = "bootstrap")
```

### Messung auf den Beispieldaten

Aufruf aus der Repo-Wurzel (R 4.3.3, `sicr` 1.1.1, 2026-12-15 UTC; Realisationsseeds
`12345 .. 12345 + n - 1`, Zählseed `112345`, RV-Priorität 500 Tsd. wie in der Empfehlung
vorgesehen; Laufzeit je Methode ohne Modellaufbau):

```sh
Rscript skripte/methode_m6.R minimal 200
Rscript skripte/methode_m6.R full 50
Rscript skripte/methode_m6.R vignette 20
```

Zählmodell und Überdispersion (Baseline: `alpha_method = "moments"`, `cell_pooling = "none"`):

| Datensatz | n | erwartete Schäden | determ. gerundet | Rundungsdifferenz | positive Zellen | df | Pearson χ² | Dispersion | p-Wert | α roh | Auto-Methode |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `minimal` | 200 | 4,701 | 1 | 3,701 | 30 | 27 | 27,85 | 1,032 | 0,419 | −0,961 | `poisson` |
| `full` | 50 | 44,081 | 43 | 1,081 | 149 | 134 | 138,95 | 1,037 | 0,367 | −0,030 | `poisson` |
| `vignette` (2022) | 20 | 46,571 | 49 | −2,429 | 134 | 119 | 121,53 | 1,021 | 0,418 | −0,025 | `poisson` |

In allen drei Fällen ist keine signifikante Überdispersion nachweisbar; `alpha` wird auf 0
gesetzt und `"auto"` wählt Poisson. Die Negativ-Binomial-Alternative wird über einen
synthetischen überdispersen Testfall abgedeckt (Dispersion 9,33, p < 0,001, Momentenschätzer
`alpha = 5,33`, `size = 0,1875`, MLE `alpha = 20,38`) und ist nur bei signifikanter
Überdispersion automatisch aktiv. Für den multiplikativen O/E-Bootstrap stehen in allen drei
Datensätzen positive historische Zellen bereit (`minimal` 30, `full` 149, `vignette` 134); das
`Expected`-gewichtete mittlere `O/E`-Verhältnis `sum(O)/sum(E)` ist in den Beispieldaten jeweils
1, die gewichtete Streuung `ratio_sd` beträgt 2,639 (`minimal`), 1,191 (`full`) und 1,156
(`vignette`).

Variantenvergleich von `alpha`-Schätzer und Zellbündelung (`vignette`: Reservierung 2022;
Werte gerundet; Schätzellen sind die positiven historischen Zellen nach der Bündelung):

| Datensatz | `alpha_method` | `cell_pooling` | Breite | Schätzellen | df | Dispersion | p-Wert | α Momente | α MLE | Auto |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| `minimal` | `moments` | `none` | 1 | 30 | 27 | 1,0316 | 0,4186 | 0,0000 | 0,0000 | `poisson` |
| `minimal` | `mle` | `none` | 1 | 30 | 27 | 1,0316 | 0,4186 | 0,0000 | 0,0000 | `poisson` |
| `minimal` | `moments` | `origin_cohort` | 2 | 15 | 12 | 0,9848 | 0,4605 | 0,0000 | 0,0000 | `poisson` |
| `minimal` | `mle` | `origin_cohort` | 2 | 15 | 12 | 0,9848 | 0,4605 | 0,0000 | 0,0000 | `poisson` |
| `minimal` | `moments` | `origin_cohort` | 3 | 12 | 9 | 0,7104 | 0,7000 | 0,0000 | 0,0000 | `poisson` |
| `minimal` | `mle` | `origin_cohort` | 3 | 12 | 9 | 0,7104 | 0,7000 | 0,0000 | 0,0000 | `poisson` |
| `minimal` | `moments` | `origin_cohort` | 5 | 6 | 3 | 0,7254 | 0,5366 | 0,0000 | 0,0000 | `poisson` |
| `minimal` | `mle` | `origin_cohort` | 5 | 6 | 3 | 0,7254 | 0,5366 | 0,0000 | 0,0000 | `poisson` |
| `full` | `moments` | `none` | 1 | 149 | 134 | 1,0370 | 0,3671 | 0,0000 | 0,0000 | `poisson` |
| `full` | `mle` | `none` | 1 | 149 | 134 | 1,0370 | 0,3671 | 0,0000 | 0,0000 | `poisson` |
| `full` | `moments` | `origin_cohort` | 2 | 75 | 60 | 1,0934 | 0,2888 | 0,0006 | 0,0000 | `poisson` |
| `full` | `mle` | `origin_cohort` | 2 | 75 | 60 | 1,0934 | 0,2888 | 0,0006 | 0,0000 | `poisson` |
| `full` | `moments` | `origin_cohort` | 3 | 59 | 44 | 1,0182 | 0,4380 | 0,0176 | 0,0122 | `poisson` |
| `full` | `mle` | `origin_cohort` | 3 | 59 | 44 | 1,0182 | 0,4380 | 0,0176 | 0,0122 | `poisson` |
| `full` | `moments` | `origin_cohort` | 5 | 30 | 15 | 1,4105 | 0,1319 | 0,0133 | 0,0093 | `poisson` |
| `full` | `mle` | `origin_cohort` | 5 | 30 | 15 | 1,4105 | 0,1319 | 0,0133 | 0,0093 | `poisson` |
| `vignette` | `moments` | `none` | 1 | 134 | 119 | 1,0213 | 0,4184 | 0,0000 | 0,0000 | `poisson` |
| `vignette` | `mle` | `none` | 1 | 134 | 119 | 1,0213 | 0,4184 | 0,0000 | 0,0000 | `poisson` |
| `vignette` | `moments` | `origin_cohort` | 2 | 74 | 59 | 0,9626 | 0,5572 | 0,0000 | 0,0000 | `poisson` |
| `vignette` | `mle` | `origin_cohort` | 2 | 74 | 59 | 0,9626 | 0,5572 | 0,0000 | 0,0000 | `poisson` |
| `vignette` | `moments` | `origin_cohort` | 3 | 45 | 30 | 1,1878 | 0,2203 | 0,0182 | 0,0133 | `poisson` |
| `vignette` | `mle` | `origin_cohort` | 3 | 45 | 30 | 1,1878 | 0,2203 | 0,0182 | 0,0133 | `poisson` |
| `vignette` | `moments` | `origin_cohort` | 5 | 30 | 15 | 1,1034 | 0,3464 | 0,0000 | 0,0000 | `poisson` |
| `vignette` | `mle` | `origin_cohort` | 5 | 30 | 15 | 1,1034 | 0,3464 | 0,0000 | 0,0000 | `poisson` |

Die Zellbündelung senkt die Schätzellenzahl und die Freiheitsgrade; auf den dünnen
Beispieldaten bleibt die Dispersion nahe 1, die p-Werte bleiben über 0,05, und `"auto"` wählt
in allen Varianten Poisson. Wo `alpha` positiv wird (`full`/`vignette` mit Bündelung), liegt
der MLE-Schätzer unter dem Momentenschätzer; im synthetischen überdispersen Testfall ist er
dagegen höher (20,38 vs. 5,33) und die Tests prüfen, dass die MLE-Loglikelihood mindestens der
Momenten-Loglikelihood entspricht. Der Vergleich auf deutschen Realbeständen bleibt zurückgestellt
([`Realdaten.md`](Realdaten.md)); der FR/Proxy-only-Lauf auf CASdatasets validiert die Verteilung
mit M3 dort. Die vollständigen
Variantentabellen stehen unter
`ergebnisse/methode_m6_variants_{minimal,full,vignette}.csv`.

Wirkung der Zählschicht auf die Verteilung (Werte gerundet; VaR/TVaR jeweils 95 % empirisches
Quantil bzw. Mittel der Werte `>= VaR`; `n` mit gekoppelten Seeds):

| Datensatz | Zählmethode | n | Brutto-Mittel | Brutto-SD | VaR 95 % | TVaR 95 % | IBNR-Mittel | IBNR-SD | Netto-Mittel | Netto-TVaR |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `minimal` | `deterministic` | 200 | 2.958.101 | 833.172 | 4.516.156 | 5.120.892 | 1.170.959 | 506.214 | 1.631.657 | 2.374.515 |
| `minimal` | `poisson` | 200 | 4.996.918 | 2.298.918 | 9.856.535 | 11.635.571 | 3.209.776 | 2.109.625 | 3.116.268 | 6.487.559 |
| `minimal` | `bootstrap` | 200 | 5.199.588 | 2.773.612 | 10.751.268 | 13.202.253 | 3.412.446 | 2.603.549 | 3.278.250 | 7.307.091 |
| `full` | `deterministic` | 50 | 125.038.143 | 7.210.113 | 136.237.550 | 139.762.010 | 18.562.898 | 3.766.207 | 60.296.309 | 65.621.464 |
| `full` | `poisson` | 50 | 124.550.365 | 9.075.741 | 137.090.872 | 144.121.202 | 18.075.120 | 4.786.670 | 60.008.824 | 66.744.672 |
| `full` | `bootstrap` | 50 | 125.652.101 | 8.537.381 | 140.209.316 | 145.822.620 | 19.176.857 | 5.545.990 | 60.696.929 | 69.614.557 |

RV-Anteil und Schadenzahl je Realisation:

| Datensatz | Zählmethode | RV-Anteil Mittel | RV-Anteil VaR 95 % | RV-Anteil TVaR 95 % | Schäden Mittel | Schäden SD | Schäden VaR 95 % | Schäden min/max |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `minimal` | `deterministic` | 0,4346 | 0,5490 | 0,5752 | 1,000 | 0,000 | 1 | 1 / 1 |
| `minimal` | `poisson` | 0,3640 | 0,4792 | 0,5096 | 4,505 | 2,127 | 8 | 0 / 10 |
| `minimal` | `bootstrap` | 0,3594 | 0,4633 | 0,5055 | 4,915 | 2,648 | 10 | 0 / 16 |
| `full` | `deterministic` | 0,5171 | 0,5501 | 0,5551 | 43,000 | 0,000 | 43 | 43 / 43 |
| `full` | `poisson` | 0,5172 | 0,5545 | 0,5582 | 42,840 | 6,744 | 57 | 30 / 58 |
| `full` | `bootstrap` | 0,5164 | 0,5539 | 0,5636 | 44,240 | 7,829 | 58 | 29 / 63 |

Im `minimal`-Beispiel verliert die zeilenweise Rundung von `sicr` 3,701 der 4,701 erwarteten
Schäden (die deterministische Fassung setzt nur einen Schaden an), weil Reste am Zeilenende
nicht über Anfalljahre übertragen werden. Die Poisson-Zählschicht zieht im Mittel 4,505 Schäden
und trifft damit die Erwartungsmatrix; Brutto-TVaR 95 % steigt von 5,12 Mio. auf 11,64 Mio.
(+127 %), das Brutto-SD von 0,83 Mio. auf 2,30 Mio. (+176 %). Im `full`-Beispiel liegt die
deterministische Rundung mit 43 nahe an 44,081 Schäden; die Zählschicht verbreitert dennoch
das Brutto-SD um 25,9 %, das IBNR-SD um 27,1 % und den Brutto-TVaR um 3,1 %, während sich der
Mittelwert innerhalb der Monte-Carlo-Streuung kaum verschiebt (Brutto −0,4 %, IBNR −2,6 %).
Der RV-Anteil bleibt im `full`-Beispiel nahezu unverändert (Mittel 0,5171 vs. 0,5172); im
`minimal`-Beispiel sinkt er, weil die höhere Bruttolast bei fester XL-Priorität den zedierten
Anteil relativ verringert. Der nichtparametrische multiplikative O/E-Bootstrap bleibt
mittelwertstabil: die mittlere Schadenzahl liegt bei 4,915 (`minimal`, Erwartung 4,701) bzw.
44,240 (`full`, Erwartung 44,081, deterministisch 43); die Zählstreuung ist mit SD 2,648 bzw.
7,829 größer als bei Poisson (2,127 bzw. 6,744). Im `minimal`-Beispiel steigt der Brutto-TVaR
95 % auf 13,20 Mio. (Poisson 11,64 Mio., +13,4 %), das Brutto-SD auf 2,77 Mio. (Poisson 2,30 Mio.,
+20,6 %); im `full`-Beispiel liegt das IBNR-SD bei 5,55 Mio. (Poisson 4,79 Mio., +15,8 %) und
der Brutto-TVaR 95 % bei 145,82 Mio. (Poisson 144,12 Mio., +1,2 %). Im Vignettenbeispiel
(Reservierung 2022, `n = 20`) liegen die Brutto-Mittel bei 124,37 Mio. (`deterministic`),
121,30 Mio. (`poisson`) bzw. 123,86 Mio. (`bootstrap`), die Brutto-SD bei 9,36 Mio., 8,88 Mio.
bzw. 9,72 Mio. und die IBNR-Mittel bei 20,90 Mio., 17,83 Mio. bzw. 20,39 Mio. Die vollständigen
Tabellen stehen unter `ergebnisse/methode_m6_model_{minimal,full,vignette}.csv`,
`ergebnisse/methode_m6_variants_{minimal,full,vignette}.csv` und
`ergebnisse/methode_m6_effect_{minimal,full,vignette}.csv` (`*_var`-Spalten sind VaR 95 %).

Die optionalen Varianten `alpha_method = "mle"`, `cell_pooling = "origin_cohort"` und der
multiplikative O/E-Bootstrap (`method = "bootstrap"`) sind umgesetzt und auf Beispieldaten und
Vignette verglichen; die Validierung mit M3 (Intervallüberdeckung, PIT/CRPS der Zählschicht)
ist in `sicr_count_layer_calibration()` umgesetzt. Die Kalibrierungsdiagnose
(`sicr_count_calibration_diagnostic()`, `skripte/methode_m6_kalibrierung.R`) und die
synthetische Kalibrierung (`sicr_m6_synthetic_calibration()`) dokumentieren
Überdispersionsprüfung, Zellbündelung, `alpha`-Schätzer und Bootstrap mit M3-Abdeckung; die
Empfehlung/Entscheidungsvorlage steht in [`M6_Kalibrierung.md`](M6_Kalibrierung.md). Der Owner
hat am 2026-12-16 für alle vier Themen Option A bestätigt; die Kalibrierung auf deutschen
Realbeständen ist zurückgestellt ([`Realdaten.md`](Realdaten.md)), die FR/Proxy-only-Kalibrierung
auf CASdatasets steht dort. Die
Zählschicht bleibt eine optionale Hülle um unverändertes `sicr`; die hohen Befunde
(insbesondere C-F03 in `sicr` selbst und C-F05 zum letzten beobachtbaren Abwicklungsjahr) sind
damit nicht behoben.

### Validierung der Zählschicht mit M3

Aufruf aus der Repo-Wurzel (R 4.3.3, `sicr` 1.1.1, 2026-12-15 UTC; Realisationsseeds
`12345 .. 12345 + n - 1`, Zählseed `112345`, Bewertung 2022, Ist 2023):

```sh
Rscript skripte/methode_m6_backtest.R minimal 10
Rscript skripte/methode_m6_backtest.R full 10
```

Ausgewertet werden die IBNR-Zellen, die 2023 groß werden (`Origin_year +
Dev_year_of_growing_large - 1 = 2023`), als Pseudo-Schäden je Zelle (Anzahl und
Bruttoschaden im Ist-Jahr). Im `full`-Beispiel sind 15 Zellen aktiv (erwartete Anzahl > 0 oder
Ist-Schaden), mit 7 im Jahr 2023 neu groß gewordenen Ist-Schäden (Brutto 513.877,3); im
`minimal`-Beispiel gibt es 2023 keine neu groß gewordenen Ist-Schäden (3 aktive Zellen, Ist 0),
die Abdeckung prüft dort nur Nullen. Wegen `alpha = 0` ist die Negativ-Binomial-Variante auf
den Beispieldaten nicht wählbar (`"auto"` wählt Poisson); sie wird mit einem synthetischen
überdispersen Testfall in `tests/methode/test-M6.R` abgedeckt (Default nimmt `negbin` dort
automatisch auf, Poisson/NB-CRPS unterscheiden sich). Overall-Abdeckung (Werte gerundet):

| Datensatz | Zählmethode | Sicht | Abdeckung 50/90/95 % | PIT | CRPS | Ist gesamt | Simulationsmittel |
|---|---|---|---:|---:|---:|---:|---:|
| `full` | `deterministic` | Anzahl | 0,733 / 0,733 / 0,733 | 0,433 | 0,33 | 7 | 10,00 |
| `full` | `deterministic` | brutto | 0,733 / 0,867 / 0,867 | 0,467 | 16.099,8 | 513.877,3 | 662.400,7 |
| `full` | `poisson` | Anzahl | 0,800 / 1,000 / 1,000 | 0,423 | 0,25 | 7 | 10,00 |
| `full` | `poisson` | brutto | 1,000 / 1,000 / 1,000 | 0,433 | 13.447,8 | 513.877,3 | 646.639,4 |
| `full` | `bootstrap` | Anzahl | 0,867 / 1,000 / 1,000 | 0,437 | 0,25 | 7 | 10,00 |
| `full` | `bootstrap` | brutto | 0,933 / 1,000 / 1,000 | 0,460 | 14.216,4 | 513.877,3 | 587.742,9 |
| `minimal` | `deterministic` | Anzahl/brutto | 1,000 / 1,000 / 1,000 | 0,500 | 0,00 | 0 | 0,00 |
| `minimal` | `poisson` | Anzahl | 1,000 / 1,000 / 1,000 | 0,467 | 0,01 | 0 | 0,20 |
| `minimal` | `poisson` | brutto | 1,000 / 1,000 / 1,000 | 0,467 | 2.682,2 | 0 | 40.233,3 |
| `minimal` | `bootstrap` | Anzahl | 1,000 / 1,000 / 1,000 | 0,467 | 0,01 | 0 | 0,20 |
| `minimal` | `bootstrap` | brutto | 1,000 / 1,000 / 1,000 | 0,467 | 930,6 | 0 | 27.918,3 |

Auf dem `full`-Beispiel liegt die Intervallüberdeckung der Zählschicht bei kleinen `n = 10`
durchweg höher als bei der deterministischen Fassung, während der PIT nahe 0,5 bleibt und der
CRPS für Bruttoschäden bei Poisson am niedrigsten ist (Bootstrap dazwischen); die
Zufallsstreuung der Zählschicht trifft die 7 Ist-Schäden besser als die feste deterministische
Anzahl 10. Das sind Illustrationswerte auf kleinen Beispieldaten, keine Kalibrierung auf
Realbeständen. Die vollständigen Tabellen (Overall, Gruppen nach `origin_year`/`dev_year`,
Zellen) stehen unter `ergebnisse/methode_m6_backtest_{coverage,groups,cells}_{minimal,full}.csv`.

### Kalibrierung von Überdispersion, Zellbündelung, `alpha`-Schätzer und Bootstrap

Aufruf aus der Repo-Wurzel (R 4.3.3, `sicr` 1.1.1, 2026-12-15 UTC; Bewertung 2022, Ist 2023,
Realisationsseeds `12345 .. 12345 + n - 1`, Zählseed `112345`, `data_origin = "example"`,
synthetische Kalibrierung `n_sim = 50` je `alpha`, `6 × 4` Zellen, `n_predict = 100`, Seed
12345):

```sh
Rscript skripte/methode_m6_kalibrierung.R minimal 2
Rscript skripte/methode_m6_kalibrierung.R full 2
```

`sicr_count_calibration_diagnostic()` vergleicht auf den Beispieldaten sechs Varianten
(`baseline`, `alpha_mle`, `dispersion_alpha_0_10`, `pooling_w2`, `pooling_w3`,
`mle_pooling_w2`) mit der M3-Abdeckung und liefert `ranking`, `ranking_method`, `models`,
`topic_evidence`, `recommendation` und `decision_template` (Option A jeweils paperkonformer
Default; keine Default-Änderung). Auf beiden Beispieldaten ist die Überdispersion in allen
Varianten nicht signifikant (`minimal`: Dispersion 1,0184, p = 0,4366; `full`: 1,0213,
p = 0,4184; `alpha = 0`), deshalb sind die M3-Abdeckungskennzahlen über die Varianten
identisch. Im `full`-Beispiel erzeugt nur `pooling_w3` einen positiven `alpha`-Wert (Momente
0,0182, MLE 0,0133, `auto` bleibt wegen p = 0,2203 bei Poisson) und verschlechtert den
illustrativen Score von 0,3333 auf 0,3472 (Δ +0,0139). Baseline-Abdeckung 50/90/95 % im
`full`-Beispiel (`n = 2`, 15 aktive Zellen, 7 Ist-Schäden): deterministisch Anzahl
0,733/0,733/0,733 und brutto 0,667/0,733/0,733, Poisson 0,467/0,467/0,467 bzw.
0,667/0,667/0,667, Bootstrap 0,400/0,400/0,400 bzw. 0,467/0,467/0,467; PIT 0,367–0,500,
CRPS brutto rund 23,8 / 37,2 / 28,6 Tsd.

Die synthetische Kalibrierung trennt Größe/Power, `alpha`-Güte und M3-Abdeckung gegen bekannte
Wahrheit (50 Simulationen je `alpha`; Auszug):

| `alpha` wahr | Zellbreite | Dispersion Ø | Ablehnung bei 0,05 | `alpha` Momente Bias / RMSE | `alpha` MLE Bias / RMSE | M3-Abdeckung 50/90/95 % (Poisson / NB2 Momente) |
|---:|---:|---:|---:|---:|---:|---|
| 0,00 | 1 | 1,051 | 0,04 | 0,0001 / 0,0001 | 0,0001 / 0,0001 | 0,503/0,907/0,948 · 0,523/0,914/0,953 |
| 0,00 | 2 | 1,097 | 0,00 | 0,0000 / 0,0001 | 0,0000 / 0,0000 | 0,503/0,907/0,948 · 0,508/0,907/0,942 |
| 0,20 | 1 | 181,31 | 1,00 | −0,0502 / 0,0743 | −0,0324 / 0,0574 | 0,038/0,090/0,107 · 0,420/0,814/0,862 |
| 0,20 | 2 | 199,17 | 1,00 | −0,1346 / 0,1401 | −0,1282 / 0,1340 | 0,038/0,090/0,107 · 0,276/0,585/0,650 |

Die Prüfung hält ihr Niveau unter Poisson-Wahrheit nahe `dispersion_level` (Ablehnung
0,00–0,06 bei 0,05; 0,08–0,14 bei 0,10) und hat bei `alpha >= 0,05` Power 1,00. Zellbündelung
dämpft `alpha` systematisch (bei `alpha = 0,20` Momente-Bias −0,135 bei Breite 2, −0,167 bei Breite 3; MLE −0,128 bzw. −0,168);
Poisson unterdeckt bei NB2-Wahrheit (95 %-Abdeckung 0,107), ungepooltes NB2 stellt die
Abdeckung weitgehend wieder her (0,862–0,883, CRPS rund 252), gebündeltes NB2 unterdeckt
(0,650–0,689, CRPS rund 266–270). Die vollständigen Tabellen stehen unter
`ergebnisse/methode_m6_kalibrierung_{minimal,full}_{coverage,ranking,ranking_method,models,topics,recommendation,decision_template,metadata}.csv`
und `ergebnisse/methode_m6_synthetisch_{overdispersion,alpha,m3_coverage,metadata}.csv`.
Empfehlung und Optionen A/B/C je Thema stehen in [`M6_Kalibrierung.md`](M6_Kalibrierung.md).

## M8 — Evidenzprüfung gemeinsame Kalenderjahr-Effekte

`source("methode/M8.R")` lädt die dünne Evidenzprüfung auf unverändertem `sicr` 1.1.1 und
`M3.R`; sie implementiert keine gemeinsamen Schocks und ändert keine Defaults. Methode,
Ergebnisse, Grenzen und die Schlussfolgerung zu Issue #25 Punkten 9–11 stehen in
[`M8_Evidenz.md`](M8_Evidenz.md).

- **`sicr_m3_cell_residuals(sim, actual, years = NULL)`** liefert je Schaden und
  Kalenderjahr `claim_id`, `calendar_year`, `n_sim`, `actual`, `sim_mean`, `sim_sd`, `pit`
  (Mid-Rank), `pit_residual = PIT - 0.5`, `normal_score = qnorm(PIT)` (gekappt) und
  `informative` (Ist-Wert oder mindestens eine Simulationszahl ungleich null) aus
  `sicr_series()` gegen die Ist-Matrix auf derselben nominalen Preisbasis.
- **`sicr_m3_residual_matrix(cells, residual = c("pit_residual", "normal_score"),
  active_claims = FALSE)`** baut das balancierte Schaden-Kalenderjahr-Panel; mit
  `active_claims = TRUE` bleiben nur Schäden mit mindestens einer informativen Zelle.
- **`sicr_calendar_year_test(residuals, n_perm = 999L, seed = 12345L)`** testet ein
  balanciertes Panel (Matrix Einheiten × Jahre oder `data.frame` mit `claim_id`,
  `calendar_year`, `residual`) auf gemeinsame Kalenderjahr-Effekte: nach Zentrierung je
  Einheit ist `T = n * sum_t (Mittel_t)^2`; die Kalenderjahre werden innerhalb jeder Einheit
  permutiert (Sitzungs-Zufallsseed wird wiederhergestellt). Rückgabe mit Klasse
  `sicr_calendar_year_test`: `statistic`, `p_value`, `n_perm`, `seed`, `n_units`, `n_years`,
  `years`, `between_year_sd`, `max_abs_year_mean`, `null_mean`, `null_quantile_95`,
  `year_summary` und Abgrenzungs-`note`.
- **`sicr_m8_synthetic_panel(...)`** erzeugt reproduzierbare Panels mit bekanntem
  Kalenderjahr-Effekt `year_sd` zur Größen-/Power-Kontrolle.
- **`sicr_m8_backtest_panel(backtest, residual = c("benchmark_diff", "own_history_diff"))`**
  baut das Residualpanel aus `ultimate_backtest()` für mehrere Bestände und gemeinsame
  Bewertungsjahre (im Beispiel nur zwei Bestände, daher deskriptiv).

Messlauf aus der Repo-Wurzel (Beispielbestände, Bewertung 2018, Ist 2019–2023, `n = 100`,
Seed 12345; R 4.3.3, `sicr` 1.1.1, 2026-12-16 UTC):

```sh
Rscript skripte/methode_m8.R minimal 100
Rscript skripte/methode_m8.R full 100
```

| Datensatz | Test | Schäden | T | p (999 Perm.) | 95 %-Nullquantil von T |
|---|---|---|---:|---:|---:|
| `full` | `pit_residual` alle | 644 | 0,0443 | 0,671 | 0,187 |
| `full` | `pit_residual` informativ | 559 | 0,0510 | 0,715 | 0,231 |
| `full` | `normal_score` alle | 644 | 0,8606 | 0,513 | 2,599 |
| `full` | `normal_score` informativ | 559 | 0,9915 | 0,563 | 3,222 |
| `minimal` | `pit_residual` alle | 12 | 0,1208 | 0,540 | 0,308 |
| `minimal` | `pit_residual` informativ | 9 | 0,1611 | 0,471 | 0,378 |
| `minimal` | `normal_score` alle | 12 | 3,1928 | 0,359 | 6,334 |
| `minimal` | `normal_score` informativ | 9 | 4,2571 | 0,340 | 8,080 |

Die synthetische Kontrolle (100 Schäden × 4 Jahre, 100 Wiederholungen, `n_perm = 199`)
hält das Niveau (Ablehnungsrate 0,04 bei `year_sd = 0`) und hat bei gemeinsamer
Jahresstreuung `year_sd = 0,1` Power 0,83 (`0,2`: 0,96; `0,4`: 1,00). Die
Ultimate-Backtest-Sicht der Beispieldreiecke (2 Bestände, 29 bzw. 28 gemeinsame Jahre) ist
mit p = 0,007/0,009 wegen des ausgeprägten Frühjahres-Verlaufs und der nur zwei verbundenen
Bestände ausdrücklich deskriptiv und nicht als Evidenz verwendbar. Auf den vorhandenen
Beispiel-/synthetischen Daten gibt es daher keine belastbare Evidenz für gemeinsame
Kalenderjahr-Effekte; Punkte 9–11 aus Issue #25 bleiben ohne Default-Änderung zurückgestellt.
Die Tabellen stehen unter `ergebnisse/methode_m8_{cells,tests,year_summary,metadata}_{minimal,full}.csv`,
`ergebnisse/methode_m8_ultimate_{residuals,summary}.csv` und
`ergebnisse/methode_m8_synthetic.csv`.

## Tests

`tests/methode/test-M1.R` prüft die Übereinstimmung von `sicr_realisations()` mit `sicr(n = 1)` je
Realisation, die Summen je Anfall- und Kalenderjahr, Reproduzierbarkeit über den Seed sowie
`risk_measures()` und `sicr_risk_report()` mit analytisch nachrechenbaren Werten.
`tests/methode/test-Batch.R` prüft die bitgleiche Übereinstimmung von `sicr_batch()` mit
`sicr(n = 1)` je Realisation (inklusive `detailed_export` und RNG-Zustand) sowie des
Standardlaufs (Prozess, M1b-Bootstrap, Szenarien, M3/M5-Backtest) und von M4-EB, M5-Varianten,
M6-Zählschicht und E2E gegen die ungebatchte Referenz auf `minimal` und `full`.
`tests/methode/test-Kernschleifen.R` prüft die Lookup-Tabellen gegen `get_matrix_info()`,
das optimierte `xl_cashflow()` per `expect_identical` auf `minimal`/`full` (inklusive
Null-/Einzelzeilen, Cache und `history`/`total`) sowie die bitgleiche `sicr_batch()`-
Ausgabe und den exakten RNG-Zustand mit Wiederholung und ohne Rückversicherung; ergänzend
deckt es den Schritt-4-Schnellpfad von `inc2cum()`/`xl_cashflow()` auf Streufällen
(inklusive Dimnamen und benutzerdefinierter `inc2cum`/`cum2inc`-Hooks im Elternscope),
Tailfaktor-Cache inklusive Overrides und `end_of_tail`-Invalidierung sowie die
`sample_ibnr()`-Cache-Invalidierung bei wechselnder IBNR-Liste, geänderten `indices`
und fehlenden Kalenderjahren sowie deaktivierte Renten bzw. einen deaktivierten
Future-Rentenpool (`age_shift = NULL`, `pools[[3]] = NULL`) ab; seit Schritt 6 prüft es
zusätzlich, dass die gebaute `sicr_batch()`-Hülle keine 12-Ebenen-Arrays mehr enthält und
`sample_ibnr()` seinen RNG-Zustand bei Cache-Nutzung exakt erhält.
`tests/methode/test-Kernschleifen-2D.R` prüft die 2D-Matrix-Realisation aus Issue #63,
Schritt 6, per `identical()` und exaktem RNG-Zustand für `minimal`/`full`,
`detailed_export = TRUE/FALSE` sowie mit/ohne IBNR und mit/ohne Renten (inklusive
Ebenenzahl 7/15) und die RNG-exakte Leading-Zero-Maske des `sample_ibnr()`-Scans.
`tests/methode/test-XL-Umbau.R` prüft den XL-Umbau aus Issue #63, Schritt 7, in drei Blöcken
(28 Erwartungen im Quelltext): `.xl_prepare_state()`/`.xl_cashflow_internal()` bitgleich für
`future`/`history`/`total` auf synthetischen Dimnamen-/Formfällen (NULL-Spaltennamen,
`n = 1`, `h = 1`, `f = 1`, Nullzahlungen, eine aktive Zeile, trailing-zero-Spalten) und
`minimal`/`full` inklusive `indices`-Pfad, die einmalige Zustandsvorbereitung und
`.xl_state`-Injektion der gebauten `sicr_batch()`-Hülle samt Bitgleichheit/RNG-Zustand zu
`sicr(n = 1)`, sowie Referenz-Fallback, Sonderwerte, eigene `inc2cum`/`cum2inc`-Hooks und
einen unpassenden geteilten Zustand.
`tests/methode/test-Effizienz.R` prüft die Methoden-Layer-Nachbauten für
`ibnr_transform2dataframe()`/`prepare_ibnr()` und `generate_annuity_payments()` per
`expect_identical` gegen die Paketfunktionen auf `minimal`/`full`, synthetischen Randfällen
und dem Rückfallpfad sowie die Einbindung in `sicr_batch()` ohne Überschreiben eigener
`prepare_ibnr`-Hooks.
`tests/methode/test-Memo.R` prüft die leichten Optimierungen aus Issue #63: unkomprimierte
Case-Cache-Schlüssel (exakt `serialize(..., version = 2L)`), memoisierte Validierung mit
identischer Ausgabe für ungültige Eingaben und Nicht-Speicherung von Fehlern, die Gleichheit
von `sicr_prepare_data()` mit `sicr::prepare_data()`, die memoisierten Setup-Helfer
(`prepare_ibnr()`, `pools2matrix()`, `generate_annuity_probabilities()`) inklusive
Warnungs-/Fehlerverhalten und Custom-Hook-Erhalt in `sicr_batch()`.
`tests/methode/test-Bootstrap-Vorbereitung.R` prüft die Bootstrap-Vorbereitung aus Issue #63:
aktiver Fast-Pfad und `expect_identical` zu Boot/Config/Case auf `minimal` und `full`,
Plan/Draw und `calendar_year`-Einheit samt Zufallsseed, Fallback bei Warnung, leerem
`extended` und fehlendem Basiskalenderjahr sowie die bitgleiche `sicr_bootstrap()`-Ausgabe
gegen den bisherigen Pfad.
`tests/methode/test-Hotspots.R` prüft die gezielten `prepare_data()`/`generate_pools()`-
Hotspots aus Issue #63: `sicr_add_missing_years()` und `sicr_generate_pools()` per
`expect_identical` gegen die Paketfunktionen auf `minimal`/`full`, unsortierten/NA-/leeren/
doppelten/Zusatzspalten-Eingaben (inklusive mehrerer `Origin_year`-Werte je `Claim_id` und
dplyr-Attributreihenfolge), Ausreißer-/Jahres-/Tail-Varianten, leerem `extended` und
Rückfallfällen sowie die Einbindung in `sicr_prepare_data()` und `sicr_scenario_build()`.
`tests/methode/test-Base-R-Prepare.R` prüft die vollständige Base-R-Neufassung der übrigen
`prepare_data()`-Schritte aus Issue #63, Schritt 8, in fünf Blöcken (87 Erwartungen im
Quelltext): `sicr_reduce_data()`, `sicr_add_missing_years()`, `sicr_add_columns()`,
`sicr_add_indexed_columns()`, `sicr_filter_large_claims()`, `sicr_add_classes()` und
`sicr_attach_future_annuities()` per `expect_identical()` und bitgleicher
`serialize(..., version = 2L)`-Ausgabe gegen die Paketfunktionen auf `minimal`/`full`, alle
sechs Kern-Attributreihenfolgen inklusive permutiertem Pool, Zusatzattribute hinter den
Kernattributen, Permutationen, mehrere `Origin_year`-Werte je `Claim_id`, Alt-Schaden-Regel,
leere/NA-/Zusatzspalten-Fälle, Klassen-Fehlerfall, `> 5`-Rentenwarnung samt RNG-Erhalt,
geänderte/leere Rentenpools, vorhandene `New_annuity_6`/`New_annuity_7`-Spalten, die
tatsächlichen Paket-Proben und den Paket-Fallback bei fehlgeschlagener Probe sowie die
Einbindung in `.sicr_prepare_data_clone()`, `sicr_scenario_build()` und den
Bootstrap-Schnellpfad.
`tests/methode/test-Leichte-Helfer.R` prüft die leichten Paket-Helfer aus Issue #63, Schritt 9,
in sechs Blöcken (41 Erwartungen im Quelltext): `sicr_get_additive_ibnr_model()`,
`sicr_round_expected_ibnr_numbers()`, `sicr_generate_ibnr_pools()`,
`sicr_ibnr_transform2dataframe()`, vektorisierte `sicr_generate_xl_indices_per_claim()` und
`sicr_pools2matrix()` per `expect_identical()` und bitgleicher
`serialize(..., version = 2L)`-Ausgabe gegen die Paketfunktionen auf `minimal`/`full`,
inklusive Randfälle (leere/ungültige/NA-/fraktionale/außerhalb liegende Eingaben,
Integer-Exposure, negative/NA/Inf-/leere Rundungsmatrizen, doppelte/fehlende/alte
Reinsurance-Zeilen, unbekannte Margin-Typen, nicht-aufeinanderfolgende/doppelte
Kalenderjahre, nicht zusammenhängende Typ/Base_year/Margin-Schlüssel, Margins beiderseits
einer `cumprod`-Schwelle mit kollidierendem `%.15g`-Format, classed/character/zero-row
Poolblöcke, ungültige Pool-Listen), Warnungs-/Fehler-/Attribut-/Dimnames- und RNG-Erhalt,
den wirksamen `pools2matrix()`-Memo-Schlüssel ohne äußere Pool-Attribute sowie die
Einbindung in `sicr_prepare_ibnr()`, `ibnr_count_model()`, die Memo-Wrapper und
`.sicr_kern_env()`.
`tests/methode/test-Batch-Cache.R` prüft den Body-/Formals-Template-Cache aus Issue #63,
Schritt 10, in sechs Blöcken (77 Erwartungen im Quelltext): Standardbericht, Szenarien und
Backtest auf `minimal`/`full` bitgleich (`ohne_zeiten`, `serialize(..., version = 2L)`,
RNG-Zustand) zwischen kaltem und warmem Template-Cache, exakte Cache-Schlüssel über Body und
Formals (inklusive `detailed_export`-Default), Hit-/Miss-/Eintragszähler, Begrenzung auf 32
Einträge mit Verdrängung des ältesten und `Reset`, gleicher Body mit verschiedener
`tail_factor`-/`annuity_tail_factor`-Umgebung und Custom-Hooks abwechselnd ohne
Vermischung, Tail-Formen linear/power/exponential mit `annuity_tail` shared/none,
Body-/Formals-Invalidierung, `detailed_export` TRUE/FALSE, `n = 1`/`n > 1`,
`.m5_variant_series()` und `sicr_tail_scenario_run()`, Fehler-/Warnungsverhalten sowie
Nicht-Cachen von fehlerhaften Templates oder Ausführungsfehlern. Die Can-fail-Mutanten
(Scratch-Kopie) werden alle erkannt: Template-Cache deaktiviert → FAIL 10; Schlüssel ohne
Body → FAIL 11; Schlüssel ohne Formals → FAIL 4; geteilte Custom-Umgebung → FAIL 19;
Verdrängung des neuesten statt ältesten Eintrags → FAIL 1; Eintrag vor dem Fehler in
`.sicr_batch_build()` gespeichert → FAIL 13.
`tests/methode/test-Setup-Sharing.R` prüft das Setup-Sharing aus Issue #63:
`expect_identical` der lokalen Nachbauten `sicr_generate_annuity_probabilities()` und
`sicr_generate_history_per_claim()` gegen die Paketfunktionen auf `minimal`/`full` samt
Grenzwarnungen, `min_age`-Erweiterung, Randfällen und Rückfallpfaden, tatsächliche Nutzung
der Schnellpfade, Memo-Treffer und wirksame Schlüssel über `sicr_tail_scenario_run()`,
Wiederverwendung der Standard-`sicr_batch()`-Hülle samt Bitgleichheit zu `sicr(n = 1)` sowie
den Erhalt eigener Hooks.
`tests/methode/test-Series.R` prüft den lokalen `sicr_series()`-Wrapper aus Issue #63,
Schritt 11, in sieben Blöcken (74 Erwartungen im Quelltext): Bitgleichheit zu
`sicr::sicr_series()` per `identical()`/`serialize(version = 2L)` auf `minimal`/`full` mit
`n = 1`/`n > 1`, Spaltenauswahl, allen 15 Ebenen, `drop_ibnr_claims` TRUE/FALSE, Dimnames,
Attributen und RNG; Setup-Sharing-Cache/Reset und wiederholte Aufrufe; Warnungen (Attribut und
`generate_annuity_probabilities()` mit `conditionCall`-Deparse), Setup-/Spalten-/
Pflichtargumentfehler samt serialisierter Bedingung; `progress = TRUE`, Paket-Default und
nicht-ganzzahliges `n`; JIT-Wiederherstellung und Paket-Fallback bei Hüllenfehler;
Umgebungs-Hooks sowie die Erreichbarkeit über `M3.R`/`Simulation.R` in den Skriptpfaden:
AST-Prüfung der drei Skripte auf aktive `source`-Aufrufe von `M3.R` und zwei frische
R-Kindprozesse, die nur `M3.R` bzw. `M3.R` + `M8.R` laden und den lokalen Wrapper prüfen.
`tests/methode/test-M1b.R` prüft das Schaden-Resampling mit seinen Renten (Schadenjahre bleiben
zusammen, neue eindeutige `Claim_id`s, Reproduzierbarkeit, unveränderte Sitzungs-Zufallsseed) und
die optionale Kalenderjahr-Kohortenziehung (`unit = "calendar_year"`: alle Schäden eines
Anfalljahres gemeinsam, mehrjährige Historie und Renten zusammen, `Claim_id` neu,
Eingabeprüfungen), `sicr_bootstrap()` (neu gebaute Pools/Anzahlen, Seed-Kopplung, unveränderte
Ziehungsseeds bei anderem Prozessseed, Reproduzierbarkeit, Kalenderjahr-Einheit) sowie die getrennte
Ausweisung der Komponenten und `metadata$unit` in `sicr_uncertainty_report()`.
`tests/methode/test-M2.R` prüft die Dummy-/Leer-/Dünn-Kennzeichnung und Zusammensetzung an
einem synthetischen Pool, den Abgleich mit den Pools und IBNR-Daten des Beispiels, die
Seed-Kopplung und Wiederherstellung der Sitzungs-Zufallsseed in `sicr_scenario_run()` sowie
Tornado und Standardraster. `tests/methode/test-M3.R` prüft die Ultimate-Kennzahl und
ihre Benchmark-/Historienvergleiche an einem analytischen Dreieck und den Beispieldreiecken,
`actual_payments_matrix()`, Intervallüberdeckung/PIT/CRPS an einem synthetischen Ensemble
sowie die Verteilungsabdeckung im Vignettenbeispiel (Reservierung 2022, Ist 2023).
`tests/methode/test-M4.R` prüft die Gruppierung nach `group_from` und `min_pool_size`, die
adaptive Schwelle `adaptive_pool_threshold()` und die adaptive IBNR-/Pretail-/Nachlauf-Bündelung
inklusive Obergrenze, die Anfalljahrsgrenze beim Pooling, die Pretail-/Nachlauf-Gruppierung mit
Dummy-Entfernung und Erhalt leerer Restgruppen, die Gleichheit von `sicr_pool_stability()` ohne
Optionen mit `sicr()` und die Wirkung der gruppierten Pools im Beispiel; außerdem
`estimate_year_of_growing_large()` (Verteilung, Mittel/Median/Modus, Mehrzeiligkeit,
Eingabeprüfungen, fehlende volle Jahrgänge), `prepare_data_growing_large()` (unveränderte volle
Jahrgänge, geschätzte `Large_since` für gekürzte Historien, Methodenwahl, geänderte
Nachlauf-Pools im Beispiel), `eb_pool_shrinkage()` (Zell-/Gruppentabellen mit
Schrumpfungsgewicht und Posterior-Unsicherheit, Punkt-Pools und Gruppenleihe, IBNR-Mixtur und
Skalentabelle, Eingabeprüfungen) und `sicr_pool_threshold_calibration()` (M3-Abdeckung bekannter
Schäden und im Ist-Jahr groß werdender IBNR-Zellen, Ranking, Delta-Spalten, EB-Variante samt
Kombinationsausschluss und Zusatzspalten, Varianten- und Eingabeprüfungen, Wiederherstellung des
Sitzungs-Zufallsseeds); außerdem `sicr_pool_stability(..., eb_pooling = ...)` (EB-Punkt vs.
Unsicherheitsweitergabe, Reproduzierbarkeit, Attribute, Kombinationsausschluss).
`tests/methode/test-M5.R` prüft `tail_factor_form()` (lineare Gleichheit mit `sicr::tail_factor()`,
Grenzen, nichtlineare Formen), `stress_mortality()`, den vollständigen Renten-Nachlauf-Beleg
samt optionaler Variante `annuity_tail = "none"` (getrennte Renten-Komponente, Schadenzahlung
und nichtlineare Tail-Form unverändert), die Gleichheit der linearen Szenario-Hülle mit
`sicr_scenario_run()` sowie Szenario-Raster, Seed-Kopplung und Tornados; für
`sicr_tail_scenario_calibration()` prüft es die Sichten/Delta-Spalten gegen Baseline,
die Übereinstimmung der linearen Serie mit `sicr_series()` für `n = 2`, die Ist-Matrizen
(Schadenzahlungen, Renten, brutto, RV) des Vignettenfalls, die Einbindung von
`ultimate_backtest()`, die Wirkung eines starken Overrides und die Eingabeprüfungen;
`sicr_tail_calibration_diagnostic()` prüft zusätzlich Ranking, Themenbelege,
Empfehlung, Entscheidungsvorlage, Herkunfts-/Grenzenausweis (`example` vs. `real`),
Mehrjahres-Horizont, fehlende Themen und die Eingabeprüfungen. `tests/methode/test-M6.R` prüft `ibnr_count_model()` (Erwartungsmatrix
und deterministische Rundung aus `sicr`, Unabhängigkeit von der Exposure-Reihenfolge,
Überdispersionskennzahlen und Methodenwahl Poissons/Negativ-Binomial/deterministisch,
Eingabeprüfungen und Rückfall auf deterministisch bei zu wenigen Zellen), die optionalen
Varianten `alpha_method = "mle"` (positive Schätzung, Loglikelihood mindestens wie Momente,
Draw-Varianz) und `cell_pooling = "origin_cohort"` (Summenerhalt, Blockbreite, df, Rückfall
bei df = 0), `draw_ibnr_counts()`
(Dimensionsnamen, Reproduzierbarkeit, Unveränderlichkeit von `expected == 0`, Wiederherstellung
des Sitzungs-Zufallsseeds, Mittelwertstabilität, höhere NB-Varianz) sowie
`sicr_count_layer_run()` (Gleichheit der deterministischen Fassung mit `sicr()`, eigener Seed
`seed + i - 1` je Realisation, Kopplung von bekannten Schäden und Rentenpfaden über Seeds,
abweichende Zählschicht bei Poisson, Metriken, optionale `ibnr_cohorts` mit `collect_year`)
sowie `sicr_count_layer_calibration()` (IBNR-Zellen und Ist-Schäden im Vignettenbeispiel,
`distribution_coverage()`-Kennzahlen je Methode/Sicht, Unterschiede zwischen deterministisch,
Poisson und Bootstrap, `negbin` nur bei Überdispersion, Wiederherstellung des
Sitzungs-Zufallsseeds, Eingabeprüfungen), `sicr_count_calibration_diagnostic()` (Varianten
aus `alpha_method`/`cell_pooling`/`dispersion_alpha` mit M3-Abdeckung, Ranking, Themenbelege,
Empfehlung, Entscheidungsvorlage, Herkunfts-/Grenzenausweis `example`/`real`,
`default_changed = FALSE`, Eingabeprüfungen) und `sicr_m6_synthetic_calibration()`
(synthetische NB2-/Poisson-Wahrheit, Größe/Power der Überdispersionsprüfung, `alpha`-Bias/RMSE
und Zellbündelungseffekt, M3-Abdeckung gegen bekannte Wahrheit, Reproduzierbarkeit,
Wiederherstellung des Sitzungs-Zufallsseeds, Eingabeprüfungen).
`tests/methode/test-Standard.R` prüft den Standardlauf in fünf Blöcken
(159 Erwartungen): die getrennte Zusammenführung der M1/M1b-Komponenten und der
M2-Diagnose gegen die Einzelfunktionen bei identischen Seeds (inklusive
gekoppelter Baseline, wiederhergestelltem Sitzungsseed und ohne
`total`/`combined`), das Schreiben und Zurücklesen der CSV-Tabellen über
`sicr_standard_write()` samt Eingabeprüfungen, die Durchreichung von `unit`,
Szenarien und `thin_below`, die optionale Integration von M3/M5-Backtest und
Zeitreihe (Coverage-/Drift-Spalten, Ultimate-Historie und -Zusammenfassung gegen
`ultimate_backtest()`, `backtest_runs` ohne Laufzeit, Metadaten-Abgrenzung zur
Signifikanz, Writer-Tabellen mit und ohne Dreiecke, wiederhergestellter
Sitzungsseed) sowie die Ablehnung ungültiger `backtest`-Konfigurationen; seit
Punkt 4 zusätzlich die Validierungsfelder im Standardbericht, die
`validation`-CSV und die `validation_*`-Metadaten.
`tests/methode/test-Validierung.R` prüft `sicr_validate()` in sieben Blöcken
(166 Erwartungen): den maschinenlesbaren Gesamtbericht samt unverändertem
`base`, Jahreszuordnungsfehler (unsortierte, lückenhafte, doppelte und falsch
zugeordnete Jahre), Exposure-Vollständigkeit und -Werte, G gegen RV-Priorität
inklusive inaktiver XL-Jahre und fehlender `Priority`/`Limit`/AAD-Spalten,
M/T-Konsistenz und Annahme-Horizont, alle bestehenden `sicr`-Eingabeprüfungen,
die Reconciliation-Identitäten inklusive Toleranz- und Fehlerfällen sowie
Standardlauf-Abbruch, Writer-Rundlauf und Eingabeprüfungen der Writer-Funktionen.
`tests/methode/test-E2E.R` prüft den synthetischen DGP (bekannte Wahrheit, Sichten brutto/zediert/
netto, Reproduzierbarkeit, wiederhergestellter Sitzungsseed, Eingabeprüfungen), die Normalisierung
und die Permutationsprüfung (zeilenweise gemischte Tabellen ergeben denselben Bericht), die
Failure-Injection (alle elf Fälle erwartet erkannt, Zeilenabgleich `matched` gegen `grepl()`,
absichtlich falsche Erwartung schlägt fehl, kürzbare Fehlermeldungen) sowie den
Kalibrierungslauf (Bias-, Abdeckungs- und SBC-Kennzahlen stimmen mit den Replikaten überein,
Reproduzierbarkeit, wiederhergestellter Sitzungsseed in `sicr_e2e_process()`, getrennte
Komponenten, Eingabeprüfungen).
`tests/methode/test-M8.R` prüft die M3-Zellresiduen und Residualmatrix (PIT/Normal-Score,
informative Filterung, balanciertes Panel, Eingabeprüfungen), den Permutationstest
(Statistik, data.frame-/Matrix-Eingabe, Reproduzierbarkeit, Seed-Wiederherstellung,
Nullhypothese vs. starke gemeinsame Wirkung, Eingabeprüfungen), das synthetische Panel
(Reproduzierbarkeit, Effekte, Seed-Wiederherstellung), das Ultimate-Backtest-Panel sowie die
M8-Evidenzdoku und ihre Verlinkung.
Der Testlauf ist in `skripte/tests_ausfuehren.R` eingebunden.
