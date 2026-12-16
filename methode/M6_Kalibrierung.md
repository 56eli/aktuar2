# M6 — Kalibrierung, Diagnose und Default-Entscheidungen (Empfehlung / Entscheidungsvorlage, Owner bestätigt)

Diese Vorlage hält das Kalibrierungs-/Diagnosewerkzeug für die M6-Zählschicht
(Überdispersionsprüfung, Zellbündelung, `alpha`-Schätzer sowie die Zählmethoden
einschließlich des nichtparametrischen multiplikativen O/E-Bootstraps), seine
Messung auf Beispiel- und synthetischen Daten und die daraus folgende Empfehlung
an den Owner fest. Sie ändert weder Code noch Defaults: `sicr` 1.1.1 bleibt
unberührt; die deterministische Fassung bleibt der paperkonforme Standard, die
Zählschicht bleibt eine optionale Hülle, und `alpha_method = "moments"`,
`cell_pooling = "none"`, `dispersion_alpha = 0.05` sowie die bestehende
`"auto"`-Regel bleiben unveränderte Defaults. Der Owner hat am 2026-12-16 für
alle vier Themen **Option (A)** bestätigt („1-4 sounds good“); reale Bestände
sind zurückgestellt ([`Realdaten.md`](Realdaten.md)).

## Werkzeuge und Datenherkunft

- **`sicr_count_calibration_diagnostic()`** in [`M6.R`](M6.R) führt
  `sicr_count_layer_calibration()` für ein Variantenraster aus
  `alpha_method` (`"moments"`/`"mle"`), `cell_pooling`
  (`"none"`/`"origin_cohort"`), `cell_pool_width` und `dispersion_alpha` aus
  und validiert jede Variante mit der M3-Verteilungsabdeckung
  (`distribution_coverage()`: Intervallüberdeckung 50/90/95 %, PIT, CRPS) auf
  den im Ist-Jahr groß werdenden IBNR-Zellen. **`data_origin` muss
  ausdrücklich `"synthetic"`, `"example"` oder `"real"` sein**; `portfolio_label`
  dokumentiert den Bestand. Die gewählte Herkunft landet in `metadata` und in
  der Grenzen-Ausgabe; ein fehlendes oder falsches `data_origin` bricht ab.
  Ergebnis: `coverage`/`coverage_detail`, `ranking` und `ranking_method`
  (illustrativer Score `coverage_error + pit_error`, daneben `mean_crps`,
  `delta_score_vs_baseline`), `models` (Dispersion, p-Wert, `alpha`-Schätzer,
  `"auto"`-Methode, Bootstrap-Zellen), `topic_evidence` für die vier Themen
  `overdispersion_check`, `cell_pooling`, `alpha_estimator` und
  `count_layer_method`, `recommendation` je Thema, `decision_template` mit
  Optionen A/B/C je Thema, `limitations`, `metadata` (`default_changed = FALSE`,
  `calibration_status = "illustrativ"` bzw. `"diagnose_realbestand"`) und die
  vollständigen Kalibrierungsläufe in `calibrations`.
- **`sicr_m6_synthetic_calibration()`** in [`M6.R`](M6.R) kalibriert
  Überdispersionsprüfung, Zellbündelung und `alpha`-Schätzer auf synthetischen
  NB2-/Poisson-Daten mit bekanntem `alpha`: je Simulation werden Zellen
  `Anfalljahr × Abwicklungsjahr` mit Poisson (`alpha = 0`) oder NB2
  (`alpha > 0`) gezogen und der Abwicklungsjahresfaktor wie in
  `ibnr_count_model()` aus den historischen Zellen geschätzt, bevor die
  Pearson-Statistik und die `alpha`-Schätzer berechnet werden. Ausgewiesen
  werden `overdispersion` (Größe bzw. Power der Prüfung je `alpha`-Wahrheit,
  Zellbündelung und `dispersion_level`, mittlere Dispersion und
  Ablehnungsrate), `alpha_estimates` (Bias, RMSE und Nullanteil für Momente und
  MLE je Bündelungsbreite) und `m3_coverage` (M3-Abdeckung, PIT und CRPS von
  Poisson und NB2 mit den geschätzten `alpha`-Werten gegen eine bekannte
  NB2-/Poisson-Wahrheit). `metadata` enthält `data_origin = "synthetic"`,
  `default_changed = FALSE` und die Grenzen.
- **Keine Default-Änderung:** `recommendation` und `decision_template` setzen
  keinen Default; Option (A) ist jeweils der paperkonforme Default, Option (B)
  eine optionale Variante je Bestand nach Realbestand-Validierung und Option
  (C) eine globale Default-Änderung, die Realbestand-Validierung und
  Owner-Freigabe braucht.

**Auf einem Realbestand** wird derselbe Aufruf mit den Daten des Bestands und
`data_origin = "real"` verwendet:

```r
source("methode/M6.R")
diag <- sicr_count_calibration_diagnostic(
   real_base,                       # Liste wie in M2/M6, Bewertung und Folgejahr in claims_data
   valuation_year = 2022L,          # backtest_year = valuation_year + 1
   n = 10L, seed = 12345L, count_seed = 112345L,
   data_origin = "real",
   portfolio_label = "Bestand XY"
)
diag$metadata
diag$ranking
diag$models
diag$topic_evidence
diag$recommendation
diag$decision_template
diag$limitations
```

Der Bestand muss dieselbe Preisbasis für Prognose und Ist-Zahlungen haben, die
bekannten Schäden und IBNR-Zellen für Bewertungs- und Ist-Jahr enthalten und
genügend historische Zellen für die gewählte Bündelung besitzen. Die Vorgaben
für Statistik/Fenster und die Freigabe einer Default-Änderung liegen beim
Owner; die hohen Befunde sowie C-F05 und D-F01 bleiben Voraussetzung für
belastbare Aussagen. Solange keine Realbestände im Repository liegen, sind die
Messungen nur illustrativ.

## Messung auf Beispieldaten (dokumentierte Grenze)

Aufruf aus der Repo-Wurzel (R 4.3.3, `sicr` 1.1.1, 2026-12-15 UTC; Bewertung
2022, Ist 2023, Seeds `12345 .. 12345 + n - 1`, Zählseed `112345`,
`data_origin = "example"`, synthetische Kalibrierung `n_sim = 50` je `alpha`,
`6 × 4` Zellen, `n_predict = 100`, Seed 12345):

```sh
Rscript skripte/methode_m6_kalibrierung.R minimal 2
Rscript skripte/methode_m6_kalibrierung.R full 2
```

**Beispieldaten (`n = 2`, sechs Varianten).** Auf den Beispieldaten ist die
Überdispersion in allen Varianten nicht signifikant (`minimal`: Dispersion
1,0184, p = 0,4366, `alpha = 0`; `full`: Dispersion 1,0213, p = 0,4184,
`alpha = 0`; Schätzellen 27 bzw. 134 vor Bündelung). Daher sind die
M3-Abdeckungskennzahlen über alle Varianten identisch; im `full`-Beispiel hat
nur die breiteste Bündelung (`pooling_w3`) einen positiven `alpha`-Wert
(Momente 0,0182, MLE 0,0133, `auto` bleibt wegen p = 0,2203 bei Poisson) und
verschlechtert den illustrativen Score von 0,3333 auf 0,3472 (Δ +0,0139).
Baseline-Abdeckung im `full`-Beispiel (Deterministisch / Poisson / Bootstrap):
Anzahl 50/90/95 % 0,733/0,733/0,733 · 0,467/0,467/0,467 ·
0,400/0,400/0,400, Brutto 0,667/0,733/0,733 · 0,667/0,667/0,667 ·
0,467/0,467/0,467; PIT 0,367–0,500, CRPS brutto rund 23,8 / 37,2 / 28,6 Tsd. Im `minimal`-Beispiel sind 3 Zellen aktiv und 0 Ist-Schäden; die
Deterministische Fassung deckt 1,000, Poisson und Bootstrap 0,667 je Sicht ab.
Die vollständigen Tabellen stehen unter
`ergebnisse/methode_m6_kalibrierung_{minimal,full}_{coverage,ranking,ranking_method,models,topics,recommendation,decision_template,metadata}.csv`.

**Synthetische Kalibrierung.** Die Testergebnisse trennen Größe und Power der
Überdispersionsprüfung, Bias/RMSE der `alpha`-Schätzer und M3-Abdeckung gegen
die bekannte Wahrheit:

| `alpha` wahr | Zellbreite | Dispersion Ø | Ablehnung bei 0,05 | Ablehnung bei 0,10 | `alpha` Momente Bias / RMSE | `alpha` MLE Bias / RMSE |
|---:|---:|---:|---:|---:|---:|---:|
| 0,00 | 1 | 1,051 | 0,04 | 0,10 | 0,0001 / 0,0001 | 0,0001 / 0,0001 |
| 0,00 | 2 | 1,097 | 0,00 | 0,14 | 0,0000 / 0,0001 | 0,0000 / 0,0000 |
| 0,00 | 3 | 1,124 | 0,06 | 0,08 | 0,0000 / 0,0000 | 0,0000 / 0,0000 |
| 0,05 | 1 | 49,71 | 1,00 | 1,00 | −0,0102 / 0,0179 | −0,0101 / 0,0155 |
| 0,05 | 2 | 48,23 | 1,00 | 1,00 | −0,0345 / 0,0361 | −0,0349 / 0,0358 |
| 0,10 | 1 | 104,70 | 1,00 | 1,00 | −0,0133 / 0,0399 | −0,0126 / 0,0308 |
| 0,10 | 2 | 103,96 | 1,00 | 1,00 | −0,0652 / 0,0700 | −0,0665 / 0,0684 |
| 0,20 | 1 | 181,31 | 1,00 | 1,00 | −0,0502 / 0,0743 | −0,0324 / 0,0574 |
| 0,20 | 2 | 199,17 | 1,00 | 1,00 | −0,1346 / 0,1401 | −0,1282 / 0,1340 |
| 0,20 | 3 | 195,03 | 1,00 | 1,00 | −0,1668 / 0,1684 | −0,1680 / 0,1691 |

Die Prüfung hält ihr Niveau unter Poisson-Wahrheit nahe `dispersion_level`
(0,00–0,06 bei 0,05; 0,08–0,14 bei 0,10) und hat bei `alpha >= 0,05` auf
diesen Zellgrößen Power 1,00. Die Momentenschätzung ist ungefähr unverzerrt,
der MLE hat bei positivem `alpha` meist den kleineren RMSE; Zellbündelung
reduziert die Schätzellen und `df` und dämpft `alpha` systematisch (bei
`alpha = 0,20` Bias −0,135 bei Breite 2 und −0,167 bei Breite 3 gegenüber
−0,050 bei Breite 1 für Momente; beim MLE ist der Bias bei Breite 3 −0,168).

M3-Abdeckung gegen die bekannte Wahrheit (50 Simulationen, `n_predict = 100`):

| `alpha` wahr | Modell | `alpha` Mittel | Abdeckung 50/90/95 % | PIT | CRPS |
|---:|---|---:|---|---:|---:|
| 0,00 | Poisson | 0,0000 | 0,503 / 0,907 / 0,948 | 0,494 | 16,9 |
| 0,00 | NB2 Momente, Breite 1 | 0,0001 | 0,523 / 0,914 / 0,953 | 0,495 | 17,0 |
| 0,20 | Poisson | 0,0000 | 0,038 / 0,090 / 0,107 | 0,435 | 337,0 |
| 0,20 | NB2 Momente, Breite 1 | 0,150 | 0,420 / 0,814 / 0,862 | 0,483 | 252,1 |
| 0,20 | NB2 MLE, Breite 1 | 0,168 | 0,449 / 0,832 / 0,883 | 0,487 | 251,6 |
| 0,20 | NB2 Momente, Breite 2 | 0,065 | 0,276 / 0,585 / 0,650 | 0,457 | 269,5 |
| 0,20 | NB2 MLE, Breite 2 | 0,072 | 0,302 / 0,620 / 0,689 | 0,463 | 266,0 |

Poisson unterdeckt bei NB2-Wahrheit klar (95 %-Abdeckung 0,107); NB2 mit
ungepooltem `alpha` stellt die Abdeckung weitgehend wieder her (0,862–0,883)
und senkt den CRPS; gebündelte `alpha`-Schätzer unterdecken wegen der
Dämpfung (0,650–0,689). Die vollständigen Tabellen stehen unter
`ergebnisse/methode_m6_synthetisch_{overdispersion,alpha,m3_coverage,metadata}.csv`.

## Empfehlung und Entscheidungsvorlage (Option A jeweils empfohlen, Owner bestätigt)

Die Messung ändert keinen Default. Auf Beispiel- und synthetischen Daten
empfiehlt oc1, die paperkonformen Defaults beizubehalten und die optionalen
Varianten nur nach Realbestand-Validierung und Owner-Freigabe einzusetzen; der
Owner hat am 2026-12-16 für alle vier Themen Option **(A)** bestätigt
(„1-4 sounds good“). Die Optionen bleiben zur Nachvollziehbarkeit stehen:

- **Überdispersionsprüfung (`overdispersion_check`):**
  - **(A, empfohlen)** Pearson-Prüfung mit `dispersion_alpha = 0.05` und die
    bestehende `"auto"`-Regel beibehalten; Schwellen je Bestand nur über die
    Diagnose kalibrieren. *Pro:* erhält paperkonforme Defaults, geprüfte
    Größe/Power auf synthetischen Daten. *Contra:* bei sehr dünnen Zellen ist
    die Power begrenzt; auf Beispielen ist `alpha = 0`.
  - **(B)** Alternative `dispersion_alpha` (z. B. 0,10) als optionale
    Sensitivität je Bestand zulassen, Default 0,05 unverändert. *Pro:* mehr
    Flexibilität. *Contra:* braucht Realbestand-Validierung.
  - **(C)** Schwelle oder `"auto"`-Regel global als Default ändern. *Pro:*
    keine. *Contra:* ändert alle Bestände ohne Realbestand-Beleg; braucht
    Owner-Freigabe.
- **Zellbündelung (`cell_pooling`):**
  - **(A, empfohlen)** `cell_pooling = "none"`, `cell_pool_width = 1`
    beibehalten. *Pro:* paperkonform, volle Schätzellen, kein
    `alpha`-Dämpfungsbias. *Contra:* dünne Zellen können unruhige Schätzer
    liefern.
  - **(B)** Bündelung (`"origin_cohort"`, Breite 2/3) je Bestand über die
    Diagnose wählen, Default `"none"`. *Pro:* stabilere Zellen bei dünner
    Historie. *Contra:* dämpft `alpha` und senkt die M3-Abdeckung; braucht
    Realbestand-Validierung.
  - **(C)** Bündelung global als Default setzen. *Pro:* keine. *Contra:* senkt
    `alpha`/Abdeckung systematisch; braucht Realbestand-Validierung und
    Owner-Freigabe.
- **`alpha`-Schätzer (`alpha_estimator`):**
  - **(A, empfohlen)** `alpha_method = "moments"` beibehalten. *Pro:*
    paperkonform, ungefähr unverzerrt, robust ohne Optimierung. *Contra:* bei
    positivem `alpha` etwas größerer RMSE als MLE.
  - **(B)** `alpha_method = "mle"` je Bestand über die Diagnose wählen, Default
    `"moments"`. *Pro:* kleinerer RMSE auf synthetischen NB2-Daten. *Contra:*
    braucht Realbestand-Validierung und bleibt optionale Variante.
  - **(C)** MLE global als Default setzen. *Pro:* theoretisch effizienter.
    *Contra:* ändert Defaults ohne Realbestand-Beleg; braucht Owner-Freigabe.
- **Zählmethode einschließlich Bootstrap (`count_layer_method`):**
  - **(A, empfohlen)** Deterministische Fassung als Standard beibehalten;
    Zählschicht (Poisson/NB2/nichtparametrischer O/E-Bootstrap) bleibt
    optionale, explizit gewählte Hülle. *Pro:* `sicr` 1.1.1 und Paper-Defaults
    unverändert, Bootstrap und parametrische Zählschicht sind mit M3-Abdeckung
    vergleichbar. *Contra:* ein stark überdisperser Bestand nutzt die
    Zählschicht nicht automatisch.
  - **(B)** Zählmethode je Bestand über die Diagnose wählen, Default
    unverändert. *Pro:* Bestandsspezifische Wahl zwischen Poisson, NB2 und
    Bootstrap. *Contra:* setzt Realbestand-Daten und Validierung voraus.
  - **(C)** Zählschicht/`"auto"` global als Default setzen. *Pro:* Verbreiterung
    automatisch. *Contra:* ändert die paperkonforme Standardausgabe für alle
    Bestände; braucht Realbestand-Validierung und Owner-Freigabe.

## Grenzen und offene Punkte

- Keine Kalibrierung auf Realbeständen (zurückgestellt): Beispiel- und
  synthetische Daten illustrieren Verfahren, ersetzen aber keine echte Reserve.
  Die Suche nach frei verfügbaren passenden Realbeständen blieb ohne Ergebnis;
  für eine belastbare Kalibrierung braucht oc1 reale Dreiecke/Bestandsdaten
  (einschließlich der IBNR-Zellen und Ist-Schäden des Folgejahres) und
  Vorgaben zu Statistik/Fenstern ([`Realdaten.md`](Realdaten.md)).
- Auf den Beispieldaten ist `alpha = 0` und die Überdispersion nicht
  signifikant; die Varianten unterscheiden sich dort in der M3-Abdeckung
  nicht. Größe/Power und `alpha`-Güte werden deshalb zusätzlich synthetisch
  kalibriert.
- Der nichtparametrische O/E-Bootstrap ist mittelwertstabil, aber
  nichtparametrisch; die M3-Abdeckung auf Beispiel- und synthetischen Daten
  zeigt seine Grenzen gegenüber parametrischer NB2 bei starker
  Überdispersion und ersetzt keine Realbestand-Prüfung.
- Die hohen Befunde und C-F05/D-F01 bleiben Voraussetzung für belastbare
  Aussagen; `sicr` 1.1.1 wird nicht verändert.
