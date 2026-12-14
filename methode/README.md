# Methodische Weiterentwicklung: Umsetzungen

Dieses Verzeichnis enthält lauffähige Umsetzungen und Prototypen zu den Empfehlungen in
[`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md). Wie die Korrekturen in
[`verbesserungen/`](../verbesserungen/) sind sie kein gepflegter Fork von `sicr`. Die Implementierungen
bauen auf unverändertem `sicr` 1.1.1 auf; für inhaltliche Aussagen zu Beständen bleibt die dort genannte
Voraussetzung bestehen, dass die hohen Befunde behoben oder durch die Korrekturen abgefangen sind.

## Stand

| Empfehlung | Stand | Datei |
|---|---|---|
| M1 Verteilung und Risikomaße | **erster Schritt umgesetzt:** Realisationssummen, Quantile/VaR/TVaR, Unterdeckungswahrscheinlichkeit, Monte-Carlo-Fehler; äußerer Bootstrap und Szenario-Ensemble offen | `M1.R` |
| M2 Pool- und Parameterdiagnostik | Vorschlag, offen | – |
| M3 Backtesting, Ultimate, Verteilungsabdeckung | Vorschlag, offen | – |
| M4 Poolstabilität | Vorschlag, offen | – |
| M5 Nachlauf, Renten-Nachlauf, Langlebigkeit | Vorschlag, offen | – |
| M6 Spätgroßschadenzahlen stochastisch | Vorschlag, offen | – |
| M7 AAD/AAL und weitere RV-Konstrukte | zurückgestellt: nur bei Materialität, sonst Komplexität ohne Nutzen | – |
| M8 Gemeinsame Kalenderjahr-Schocks | zurückgestellt: erst nach M1/M3, nur bei Evidenz in Residuen | – |

## M1 — Verteilung und Risikomaße ausweisen

`source("methode/M1.R")` lädt drei Funktionen:

- **`sicr_realisations()`** ruft `sicr()` je Realisation mit `n = 1` und den Seeds
  `seed, seed + 1, ..., seed + n - 1` auf (entsprechend `sicr_series()`). Zurückgegeben werden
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

**Offen (M1, zweiter Schritt):** Der `risk_measures()`-Fehler ist nur die Monte-Carlo-Unsicherheit
der Simulation bei festen Pools, Parametern und Modell. Die äußere Bootstrap-/Resampling-Schleife
über historische Schäden und das Szenario-Ensemble über G, M, T, Reserveklassen, Indexierung und
Historienfenster sind noch nicht umgesetzt; die Empfehlung sieht sie nach M1/M3 vor.

## Tests

`tests/methode/test-M1.R` prüft die Übereinstimmung von `sicr_realisations()` mit `sicr(n = 1)` je
Realisation, die Summen je Anfall- und Kalenderjahr, Reproduzierbarkeit über den Seed sowie
`risk_measures()` und `sicr_risk_report()` mit analytisch nachrechenbaren Werten. Der Testlauf ist
in `skripte/tests_ausfuehren.R` eingebunden.
