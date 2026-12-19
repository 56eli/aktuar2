[← README](../README.md)

<a id="anhang-aufbau-reproduktion-und-hinweise"></a>
## Anhang: Aufbau, Reproduktion und Hinweise

### Aufbau des Repositories

| Pfad | Inhalt |
|---|---|
| [`bericht/bericht.md`](../bericht/bericht.md) | Konsolidierter Prüfbericht mit Grafiken, gerendert aus `bericht.Rmd` |
| [`artefakt/sicr_methode.html`](../artefakt/sicr_methode.html) | Selbstenthaltene HTML-Präsentation: Methode, Befunde, Wirkung, Empfehlungen |
| [`docs/`](../docs/index.html) | Statische, selbstenthaltene GitHub-Pages-Seite mit interaktivem, vereinfachtem Rechenmodell (M1-/M5-/M6-Motive); Annahmen und Beispiele in [`docs/README.md`](../docs/README.md) |
| [`analyse/`](../analyse/) | Sechs Gruppenanalysen A–F mit je einem Abschnitt pro Funktion, die [Paperabgleich-Matrix](../analyse/paper_abgleich.md) und die [Empfehlungen zur Methode](../analyse/empfehlungen_methode.md) |
| [`befunde/`](../befunde/) | `test-<ID>.R`: ein Test je Fehler; grün heißt, der Fehler besteht in sicr 1.1.1 |
| [`verbesserungen/`](../verbesserungen/) | `<ID>.R`: Korrekturen und Verbesserungen als Funktionen `<name>_v()`; gemeinsame Fassung je Funktion, Laden über `laden.R`, Übersicht in [`README.md`](../verbesserungen/README.md) |
| [`methode/`](../methode/) | Lauffähige Umsetzungen der methodischen Empfehlungen (M1/M1b, M2, Standardlauf, E2E, Validierung, M3–M6, M8-Evidenzprüfung, Realdaten-Status, FR/Proxy-only-Kalibrierung und -Checkliste), Übersicht in [`README.md`](../methode/README.md) |
| [`tests/verbesserungen/`](../tests/verbesserungen/), [`tests/methode/`](../tests/methode/) | Gleichheits-, Kombinations- und Validierungstests gegen das Original; Tests der methodischen Umsetzungen |
| [`bench/`](../bench/) | Benchmarks der Effizienzvorschläge (`bench::mark`) |
| [`gegenpruefung/`](../gegenpruefung/) | Unabhängige Gegenprüfung (Runde 2), Both-ways-Nachweise, Urteile und Handoff `upstream.md` |
| [`nachpruefung/`](../nachpruefung/) | Unabhängige Nachprüfung (Runde 3): Mutanten, Wirkungs- und Benchmark-Spannen |
| [`archiv/`](../archiv/) | Historische Arbeitsdokumente und Protokolle früherer Prüfrunden |
| [`daten/`](../daten/), [`ergebnisse/`](../ergebnisse/) | Zuordnung Befund–Methodenschritt; Testergebnisse, Benchmarks, Mess- und Ergebnis-CSVs (inklusive der kleinen FR/Proxy-only-Kalibrierungs-CSVs) |
| [`skripte/`](../skripte/), [`docker/`](../docker/) | Testlauf, Benchmarks, Metriken, Grafiken, Rendern, Methoden-Messläufe; Image mit R 4.4.2 und sicr 1.1.1 |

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
  Vorher-Werte in [`methode/README.md`](../methode/README.md#geschwindigkeitsmessung-issue-55-schritt-1),
  gebatchte Simulation und Nachher-Werte in
  [`methode/README.md`](../methode/README.md#gebatchte-simulation-issue-55-schritt-2); die
  Kernschleifen-Optimierungen aus Schritt 5 stehen unter
  [`methode/README.md`](../methode/README.md#kernschleifen-optimierungen-issue-55-schritt-5).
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
  [`methode/Realdaten.md`](../methode/Realdaten.md)).

Die vollständigen Befehle für Metriken, Benchmarks, Wirkungs- und Mutantenprüfungen stehen im
Abschnitt [Reproduktion](../bericht/bericht.md#reproduktion) des Berichts, in
[`nachpruefung/README.md`](../nachpruefung/README.md) und in
[`gegenpruefung/reproduktion.md`](../gegenpruefung/reproduktion.md). Die Both-ways-Rohdaten
werden mit `Rscript gegenpruefung/skripte/both_ways_auswerten.R` zu
`gegenpruefung/both_ways.csv` ausgewertet.

### Hinweise

- Der DAV-Bericht liegt aus urheberrechtlichen Gründen nicht im Repository; er ist verlinkt
  und wird mit Seitenzahl zitiert. Die Seitenextrakte
  `gegenpruefung/paper/seite_*.txt` werden nicht eingecheckt (Erzeugung in
  [`gegenpruefung/reproduktion.md`](../gegenpruefung/reproduktion.md)).
- Lizenz: [GPL-3](../LICENSE) wie sicr, weil Korrekturen und Verbesserungen aus dessen Code
  abgeleitet sind.
- Die GitHub-Action [`r-tests.yml`](../.github/workflows/r-tests.yml) führt Tests,
  Wächterprüfungen, das Rendern und die Node-Tests der Methodenseite bei jedem Push aus; das
  Docker-Image nutzt R 4.4.2 und sicr 1.1.1 (Commit `c0ad2ad`).
