# M5 — Kalibrierung und Default-Entscheidungen (Empfehlung / Entscheidungsvorlage, Owner bestätigt)

Diese Vorlage hält das Kalibrierungs-/Diagnosewerkzeug für M5 (M/T/Tail-Form,
Renten-Nachlauf, Sterblichkeitstrend/Generationstafel), seine Messung auf den
Beispieldaten und die daraus folgende Empfehlung an den Owner fest. Sie ändert
weder Code noch Defaults: `sicr` 1.1.1 bleibt unberührt; lineare Tail-Form,
gemeinsamer Renten-Tail-Faktor (`annuity_tail = "shared"`) und die feste
Sterbetafel/Altersverschiebung aus `base` bleiben paperkonforme Defaults. Der
Owner hat am 2026-12-16 für alle drei Themen **Option (A)** bestätigt
(„1-4 sounds good“); reale Bestände sind zurückgestellt ([`Realdaten.md`](Realdaten.md)).

## Werkzeug und Datenherkunft

`sicr_tail_calibration_diagnostic()` in [`M5.R`](M5.R) führt
`sicr_tail_scenario_calibration()` aus und ordnet das Ergebnis als
maschinenlesbare Empfehlung und Entscheidungsvorlage ein:

- **Eingaben:** `base` wie in den übrigen M5-Funktionen (mindestens
  `claims_data`, `historic_indices`, `first_orig_year`, `last_orig_year`,
  `threshold`, `reserve_classes`, `pool_of_annuities`, `index_year`,
  `years_for_pools`, `start_of_tail`, `end_of_tail`; optional `exposure`,
  `active_annuities`, `age_shift`, `mortality`, `reinsurance` usw.),
  optional `paid`/`reserved`-Dreiecke, `benchmarks`, `scenarios`,
  `valuation_year`, **`horizons`** (aufeinanderfolgende Ist-Jahre ab
  `valuation_year + 1`), `n`, `seed`, `levels`, `views`, `groups`.
  **`data_origin` muss ausdrücklich `"synthetic"`, `"example"` oder `"real"`
  sein**; `portfolio_label` dokumentiert den Bestand. Die gewählte Herkunft
  landet in `metadata` und in der Grenzen-Ausgabe; ein fehlendes oder falsches
  `data_origin` bricht ab.
- **Ergebnis:** `coverage`/`coverage_detail` (M3-Verteilungsabdeckung über
  alle Horizonte, `delta_*` gegen Baseline), `ultimate`/`ultimate_summary`
  (optionales historisches Ultimate-Backtesting), `ranking` und
  `ranking_by_view` (illustrativer Score `coverage_error + pit_error`, daneben
  `mean_crps`, `mean_delta_crps`, `delta_score_vs_baseline`),
  `recommended_scenario`, `topic_evidence` für die drei Themen
  `tail_m_t_form`, `annuity_tail`, `mortality_generation`, `recommendation`
  je Thema, `decision_template` mit Optionen A/B/C je Thema,
  `limitations`, `metadata` (`default_changed = FALSE`,
  `calibration_status = "illustrativ"` bzw. `"diagnose_realbestand"`) und die
  vollständige Kalibrierungsausgabe in `calibration`.
- **Keine Default-Änderung:** `recommendation` und `decision_template` setzen
  keinen Default; jede Option mit Default-Wirkung (C) oder optionaler Variante
  (B) ist als „Owner-Entscheidung erforderlich“ und „Realbestand-Validierung
  erforderlich“ markiert. Empfohlen (A) ist jeweils der paperkonforme Default
  mit optionale Sensitivitäten daneben.

**Auf einem Realbestand** wird derselbe Aufruf mit den Daten des Bestands und
`data_origin = "real"` verwendet:

```r
source("methode/M5.R")
diag <- sicr_tail_calibration_diagnostic(
   real_base,                                  # Liste wie in M5/M2, Indexjahr <= valuation_year
   scenarios = sicr_tail_scenario_grid(real_base),
   n = 10L, seed = 12345L,
   valuation_year = 2022L,
   horizons = 3L,                              # Ist-Jahre 2023..2025 in real_base$claims_data
   paid = list(claims = real_paid, annuities = real_annuities_paid),
   reserved = list(claims = real_reserved, annuities = real_annuities_reserved),
   benchmarks = c(claims = 0.10, annuities = 0.10),
   data_origin = "real",
   portfolio_label = "Bestand XY"
)
diag$metadata
diag$ranking
diag$topic_evidence
diag$recommendation
diag$decision_template
diag$limitations
```

Der Bestand muss dieselbe Preisbasis für Prognose und Ist-Zahlungen haben, die
bekannten Schäden und die Dreiecke für die Bewertungsstichtage enthalten und
lange genug beobachtet sein, dass `horizons` die zu prüfenden Nachlauf- und
Rentenjahre abdeckt. Die Vorgaben für Statistik/Fenster und die Freigabe einer
Default-Änderung liegen beim Owner; die hohen Befunde und C-F05/D-F01 bleiben
Voraussetzung für belastbare Aussagen. Solange keine Realbestände im Repository
liegen, ist die unten dokumentierte Messung auf Beispieldaten nur illustrativ.

## Messung auf den Beispieldaten (dokumentierte Grenze)

Aufruf aus der Repo-Wurzel (R 4.3.3, `sicr` 1.1.1, 2026-12-15 UTC; gekoppelte
Realisationsseeds `12345 .. 12345 + n - 1`, Bewertung 2020, drei
Ist-Horizonte 2021–2023, Szenario-Raster `sicr_tail_scenario_grid()` mit 15
Szenarien inklusive Baseline, Benchmark 10 % illustrativ):

```sh
Rscript skripte/methode_m5_kalibrierung.R minimal 5
Rscript skripte/methode_m5_kalibrierung.R full 2
```

Die Daten sind die Beispiel-/Dummy-Datensätze des Repositories
(`data_origin = "example"`); sie sind keine Realbestände. Die verkürzte
Historie bis 2020 lässt nur 13 (`minimal`) bzw. 678 (`full`) bekannte Schäden
und drei Horizonte zu; `n = 5` bzw. `2` ist klein und die Kennzahlen sind
verrauscht. Die vollständigen Tabellen stehen unter
`ergebnisse/methode_m5_kalibrierung_<datensatz>_{coverage,ranking,ranking_view,topics,recommendation,decision_template,metadata,ultimate}.csv`.

Baseline-Abdeckung über alle drei Horizonte (Zellen = Schaden × Kalenderjahr;
Overall der vier Sichten):

| Datensatz | n | Zellen | Sicht | Abdeckung 50/90/95 % | PIT | CRPS |
|---|---:|---:|---|---|---:|---:|
| `minimal` | 5 | 39 | Schadenzahlungen | 0,744 / 0,744 / 0,744 | 0,490 | 8.521,1 |
| `minimal` | 5 | 39 | Renten | 0,846 / 0,846 / 0,846 | 0,577 | 446,5 |
| `minimal` | 5 | 39 | brutto | 0,718 / 0,744 / 0,744 | 0,518 | 8.852,8 |
| `minimal` | 5 | 39 | RV-Anteil | 0,821 / 0,821 / 0,821 | 0,356 | 2.309,5 |
| `full` | 2 | 2.034 | Schadenzahlungen | 0,508 / 0,547 / 0,556 | 0,499 | 11.884,9 |
| `full` | 2 | 2.034 | Renten | 0,863 / 0,866 / 0,867 | 0,493 | 937,4 |
| `full` | 2 | 2.034 | brutto | 0,489 / 0,533 / 0,541 | 0,485 | 12.312,3 |
| `full` | 2 | 2.034 | RV-Anteil | 0,510 / 0,515 / 0,518 | 0,322 | 3.336,2 |

Illustratives Ranking und Themenbelege (Score = `coverage_error + pit_error`;
kleiner ist besser; `Δ Score` gegen Baseline):

| Datensatz | n | bester Score | Baseline-Score | Δ Score | Themenbester `tail_m_t_form` (Δ) | Themenbester `annuity_tail` (Δ) | Themenbester `mortality_generation` (Δ) |
|---|---:|---|---:|---:|---|---|---|
| `minimal` | 5 | `M_high` 0,2412 | 0,2472 | −0,0060 | `M_high` (−0,0060) | `annuity_tail_separate` (0,0000) | `age_shift_adverse` (−0,0009) |
| `full` | 2 | `T_low` 0,2832 | 0,2878 | −0,0046 | `T_low` (−0,0046) | `annuity_tail_separate` (0,0000) | `mortality_adverse` (−0,0011) |

Einordnung: Die Unterschiede zwischen Baseline und Szenarien sind klein und
nicht einheitlich; im `full`-Beispiel hat `T_low` zwar den niedrigsten
Abdeckungs-/PIT-Score, aber einen um 55,8 höheren mittleren CRPS, während
`tail_fast` den CRPS um 122,0 verschlechtert. Die getrennte
Renten-Nachlauf-Behandlung ändert den Score (und CRPS mit +0,01) in den
dreijährigen Ist-Daten praktisch nicht, obwohl sie im vollständigen
Rentenbeispiel die künftige Rente um 20 % erhöht und im `full`-Szenariolauf
das Brutto-Mittel um 0,57 % verschiebt; Sterblichkeits- und
Generationstafel-Effekte werden auf drei Jahren kaum sichtbar. Deshalb ist
weder ein bester Score noch der kurze Horizont eine Default-Evidenz.

## Entscheidungsvorlage (Owner)

Der Owner hat am 2026-12-16 für alle drei Themen Option **(A)** bestätigt („1-4 sounds good“).
Die Optionen und Begründungen bleiben zur Nachvollziehbarkeit stehen.

### Optionen

**Thema 1 — M/T/Tail-Form (`tail_m_t_form`)**

- **(A, empfohlen) Paperkonforme Form beibehalten; M/T/Tail-Form je Bestand nur
  über die Diagnose kalibrieren (keine globale Default-Änderung).**
  `linear` (Paper 2.4.4) und `start_of_tail`/`end_of_tail` aus `base` bleiben
  Default; Power-/Exponential-Formen und M/T-Varianten bleiben optionale
  Szenarien. *Vorteile:* keine Änderung an `sicr` 1.1.1 oder Paper-Defaults,
  bestehende Reserven/Tests unverändert, Diagnose ist verfügbar. *Nachteile:*
  ein Bestand mit nachweisbar anderer Nachlaufform nutzt sie nicht
  automatisch; die nichtlineare Variante bleibt als Option verfügbar.
- **(B) Nichtlineare Tail-Form als optionale Variante je Bestand zulassen,
  Default linear.** *Vorteile:* mehr Flexibilität für lange Nachläufe.
  *Nachteile:* zusätzliche Modellwahl und Parameter; braucht
  Realbestand-Validierung, mehrere Horizonte und Owner-Freigabe; ohne Evidenz
  nur Komplexität.
- **(C) Globale Defaults für M/T/Tail-Form ändern.** *Vorteile:* ein
  vorgegebener neuer Standard. *Nachteile:* verlässt die Paper-Grundlage ohne
  Realbestand-Validierung und Owner-Freigabe; wird nicht empfohlen.

**Thema 2 — Renten-Nachlauf (`annuity_tail`)**

- **(A, empfohlen) `annuity_tail = "shared"` als Default beibehalten;
  `"none"` bleibt optionale Sensitivität.** *Vorteile:* paperkonform, der
  belegte Verdacht und die getrennte Variante bleiben sichtbar und messbar;
  keine stille Änderung von Best Estimate oder RV-Anteil. *Nachteile:* neue
  Renten werden weiterhin mit dem Schadentail-Faktor des Entstehungsjahres
  skaliert; die Kalibrierung/Validierung auf Realbeständen und längeren
  Horizonten ist zurückgestellt, der Default bleibt `"shared"`.
- **(B) `annuity_tail = "none"` in der Standard-/Diagnoseausgabe prominenter
  führen, Default `"shared"` bleibt.** *Vorteile:* macht die Sensitivität
  sichtbarer, ohne Default zu ändern. *Nachteile:* mehr Ausgabe/Erklärung;
  ändert die Kalibrierungslücke nicht.
- **(C) `annuity_tail = "none"` als Default setzen.** *Vorteile:* löst den
  belegten Verdacht der zu starken Rentenkürzung. *Nachteile:* ändert
  Best Estimate und RV-Anteil aller Bestände mit künftigen Renten; verlässt
  die Paper-Grundlage ohne Realbestand-Validierung und Owner-Freigabe; im
  Beispiel ist die Wirkung auf die kurzen Ist-Horizonte nicht nachweisbar;
  wird nicht empfohlen.

**Thema 3 — Sterblichkeitstrend/Generationstafel (`mortality_generation`)**

- **(A, empfohlen) Feste Sterbetafel/Altersverschiebung aus `base` als Default
  beibehalten; Generationstafel/Age-Shift/Mortalitätsstress bleiben optionale
  Sensitivität.** *Vorteile:* paperkonform, keine zusätzliche
  Sterblichkeitsannahme ohne Validierung; alle Stressvarianten stehen bereit.
  *Nachteile:* die historisch steigende Lebenserwartung ist nicht automatisch
  eingerechnet; die Generationstafel bleibt als optionale Sensitivität verfügbar.
- **(B) Generationstafel als zusätzliche optionale Standard-Sensitivität im
  Diagnoselauf führen (Default unverändert).** *Vorteile:* Langlebigkeit
  wird routinemäßig sichtbar. *Nachteile:* mehr Szenarien/Laufzeit; ersetzt
  keine Kalibrierung der Kohortenneigung.
- **(C) Generationstafel/Generationssterblichkeit als Default setzen.**
  *Vorteile:* eine explizite Langlebigkeitsannahme. *Nachteile:* die
  Kohortenneigung (`cohort_trend`) und das Bezugsjahr sind nicht kalibriert;
  Änderung von Best Estimate/RV-Anteil ohne Realbestand-Validierung und
  Owner-Freigabe; wird nicht empfohlen.

### Empfehlung und Entscheidung

Für alle drei Themen ist **(A)** seit dem 2026-12-16 vom Owner bestätigt: keine
Code- oder Default-Änderung aus dieser Vorlage; die paperkonformen Defaults
bleiben Bestand, die Diagnose ist auf Beispieldaten lauffähig und dokumentiert
ihre Grenze. Sobald reale Bestände/Dreiecke und Vorgaben für Statistik/Fenster
verfügbar sind, kann derselbe Aufruf mit `data_origin = "real"` und mehreren
Horizonten ausgeführt werden; jede Default-Änderung bleibt ein eigener,
ausdrücklich freigegebener und validierter Schritt.

## Offene Punkte und Grenzen

- **Keine Realbestände (zurückgestellt):** Die Messung nutzt Beispiel-/Dummy-Daten
  mit nur drei Ist-Horizonten; alle Rankings und Themenbelege sind illustrativ,
  keine Kalibrierung auf einem Realbestand und keine Signifikanzaussage. Die
  Suche nach frei verfügbaren passenden Realbeständen blieb ohne Ergebnis; die
  Kalibrierung ist bis zur Lieferung geeigneter realer Dreiecke/Bestandsdaten
  (inklusive Renten-/Sterblichkeitsdaten) und Vorgaben für Statistik/Fenster
  zurückgestellt ([`Realdaten.md`](Realdaten.md)).
- **Kurzer Horizont:** Der Score fasst die Overall-Abdeckung und den PIT über
  die beobachteten Zellen zusammen; ein Ranking kann CRPS und Abdeckung
  unterschiedlich gewichten. Für Nachlauf, Renten-Nachlauf und Langlebigkeit
  sind längere Horizonte und mehrere Bewertungsstichtage nötig.
- **Bestehende Entscheidungen unverändert:** Die Owner-Entscheidungen E1–E3 aus
  [`M1_Regeln.md`](M1_Regeln.md) (Option A) und der Alt-Schäden-Ausschluss aus
  [`M4_AltSchaeden.md`](M4_AltSchaeden.md) (Option A) sind bestätigt; die
  getrennte Ausweisung der Unsicherheitsquellen und die paperkonformen Defaults
  werden durch diese Vorlage nicht geändert.
