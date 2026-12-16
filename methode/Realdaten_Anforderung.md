# Datenanforderungs-Checkliste für reale Bestände (Empfehlung 4)

Diese Checkliste beschreibt, welche Daten ein realer Bestand mitbringen muss, damit er ohne
stille Konstruktion mit `data_origin = "real"` in `sicr` 1.1.1 und die Diagnosen in
`methode/` (M1–M6, Validierung, E2E/Backtesting) einspeisbar ist. Sie ist die Vorbereitung
für die in [`Realdaten.md`](Realdaten.md) zurückgestellte Kalibrierung; Defaults und
Methoden ändern sich dadurch nicht. Maßgeblich sind die Prüfungen in
[`Validierung.R`](Validierung.R) (`sicr_validate()`) und die vorhandenen `sicr`-Prüfungen;
die Spaltennamen und Typen sind exakt so zu liefern (keine zusätzlichen Pflichtspalten).
`base` ist eine benannte Liste; unbekannte Felder lehnt `sicr_validate()` ab.

## 1. Pflichtfelder von `base`

| Feld | Typ / Inhalt |
|---|---|
| `claims_data` | `data.frame`, Schaden-Einzeldaten (Abschnitt 2) |
| `historic_indices` | `data.frame`, Inflations-/Indexreihe (Abschnitt 5) |
| `first_orig_year`, `last_orig_year` | ganze Jahre, `first_orig_year <= last_orig_year`; `last_orig_year` ist das letzte beobachtete Kalenderjahr (Datenstand) |
| `threshold` | G > 0, Großschadengrenze (nominal, einheitliche Preisbasis) |
| `reserve_classes` | streng aufsteigende, nichtnegative endliche Klassengrenzen (z. B. `c(1, 200001, 400001, 700001, 1400001)`) |
| `pool_of_annuities` | `data.frame`, alle historischen Rentenanerkennungen (Abschnitt 3) |
| `index_year` | ganzes Jahr im Bereich `min(historic_indices$Calendar_year)` bis `max + 250` (Abschnitt 6) |
| `years_for_pools` | nichtleerer Vektor ganzer Kalenderjahre (Historienfenster für Pools) |
| `start_of_tail`, `end_of_tail` | ganze Jahre, `3 <= start_of_tail <= end_of_tail <= 250`, `M = start_of_tail - 1` (Abschnitt 8) |

Optionale Felder (weglassen heißt: Default gilt; für Realbestände den Wert bewusst festlegen
und dokumentieren): `expected_year_of_growing_large` (ganzzahlig >= 1, Default 3),
`index_gross_future` und `index_re_future` (endliche Zahlen > -1, Default 0),
`lower_outlier_limit`/`upper_outlier_limit` (`lower <= upper`, Default `-Inf`/`Inf`),
`years_for_ibnr_pools` (NULL oder ganze Jahre), `exposure` (Abschnitt 5),
`active_annuities`, `age_shift`, `mortality` (Abschnitt 3–4), `reinsurance` (Abschnitt 5),
`history_column` (Default `"Cl_payment_cal"`).

## 2. Schadendaten (`claims_data`)

Exakt 7 Spalten in diesen Typen:

| Spalte | Typ | Bedeutung |
|---|---|---|
| `Claim_id` | character | eindeutige Schaden-ID (pseudonymisiert, keine Personenbezüge) |
| `Origin_year` | integer | Anfalljahr des Schadens |
| `Calendar_year` | integer | Kalenderjahr der Zeile |
| `Cl_payment_cal` | numeric | Schadenzahlung **ohne Renten** im Kalenderjahr (inkrementell, nominal) |
| `Cl_reserve` | numeric | HGB-Reserve **ohne Renten** am Ende des Kalenderjahres (Bestand, nominal) |
| `An_payment_cal` | numeric | Rentenzahlung im Kalenderjahr (inkrementell, nominal) |
| `An_reserve` | numeric | Rentenreserve am Ende des Kalenderjahres (Bestand, nominal) |

Prüfpunkte:

- [ ] mindestens eine Zeile; keine NA in Schlüssel-/Jahresspalten; Jahre ganzzahlig;
- [ ] je `Claim_id` genau ein `Origin_year`; `Origin_year <= Calendar_year <= last_orig_year`;
- [ ] `(Claim_id, Calendar_year)` eindeutig; Kalenderjahre je Schaden aufsteigend; nach
      Beispielkonvention nur Zeilen mit mindestens einem von null verschiedenem Wert;
- [ ] Zahlungen je Kalenderjahr inkrementell (nicht kumuliert), Reserven als Jahresendbestand
      (nicht Summe der Zahlungen); Schäden und Renten getrennt, keine Doppelzählung;
- [ ] vollständige Historie je Schaden (Lücken sind in `sicr` nicht verboten, machen die
      Historie aber unvollständig); negative Reserven vermeiden, negative Zahlungen nur wenn
      fachlich belegt;
- [ ] Einheit und Preisbasis für alle vier Beträge identisch (Abschnitt 6).

## 3. Renten (`pool_of_annuities`, `active_annuities`)

Beide Tabellen haben exakt 11 Spalten: `Claim_id` (character), `Annuity_id` (character),
`Origin_year`, `Calendar_year`, `Entering_year`, `Annuity_start`, `Annuity_end`,
`Birth_year` (alle integer), `Gender` (character), `Annual_payment` (numeric), `Dynamic`
(numeric).

- [ ] `pool_of_annuities`: eine Zeile je jemals anerkannter Rente (auch beendeter); leere
      Tabelle mit korrekten Spaltentypen ist zulässig, wenn es keine Renten gibt.
- [ ] `active_annuities`: eine Zeile je aktiver Rente; `Calendar_year == last_orig_year` für
      alle Zeilen und `Annuity_end == 0` (offenes Ende) oder `Annuity_end > last_orig_year`.
- [ ] `(Claim_id, Annuity_id)` eindeutig; `Birth_year <= Annuity_start`,
      `Entering_year <= Annuity_start`; `Annuity_start <= Annuity_end`, außer
      `Annuity_end == 0` (offenes Ende); `Gender` in `m`, `f`, `w`;
      `Annual_payment > 0`; `Dynamic` in (-1, 1) (z. B. 0.02 für 2 %).
- [ ] `Claim_id` und `Origin_year` verweisen auf Schäden in `claims_data` (von `sicr` nicht
      erzwungen, aber für Verknüpfung/Bootstrap und konsistente Cashflows nötig).
- [ ] Für Zeitreihen/Mehrstichtagsdaten je Stichtag `valuation_year`: aktive Renten nur mit
      `Entering_year <= valuation_year`, `Annuity_start <= valuation_year` und
      `Annuity_end == 0 | Annuity_end > valuation_year`, `Calendar_year = valuation_year`
      (die M5-/M6-Hülle kürzt und setzt dies, die Eingabe muss aber die nötigen Jahre enthalten).

## 4. Sterbetafel und Altersverschiebung (`mortality`, `age_shift`)

Für Bestände mit Renten (M5/M6, Langlebigkeit, Generationstafel) erforderlich:

- [ ] `mortality`: exakt `Gender` (character, nur `m`/`f`), `Age` (integer),
      `Probability` (numeric); `(Gender, Age)` eindeutig; je Geschlecht lückenlose
      ganzzahlige Altersfolge von Minimum bis Maximum (Beispiel: -10 bis 121);
      `0 <= Probability <= 1`, Maximum je Geschlecht 1. Hinweis: `sicr_validate()` meldet
      über `sicr::mortality_ok()` Struktur, Dubletten, `Gender` und Lücken sowie das Maximum
      nur als Produkt `max(f) * max(m) == 1` (nicht je Geschlecht); die
      Wertebereichsprüfung (`0 <= Probability <= 1`) ist in `sicr` 1.1.1 wegen `E-F06`
      wirkungslos. Die Wertequalität (`Probability` in [0, 1], Maximum 1 je Geschlecht) muss
      daher mit den gelieferten Daten sichergestellt werden.
- [ ] `age_shift`: exakt `Gender` (character, nur `m`/`f`), `Birth_year` (integer),
      `Age_shift` (integer); `(Gender, Birth_year)` eindeutig; je Geschlecht lückenlose
      Geburtsjahresfolge; die Geburtsjahrgänge aller Renten in `pool_of_annuities`/
      `active_annuities` müssen abgedeckt sein.
- [ ] Eine Generationstafel wird optional aus `mortality`/`age_shift` über
      `generation_table()` erzeugt; dafür sind keine zusätzlichen Spalten nötig.

## 5. Exposure, Indizes und Rückversicherung

- [ ] `exposure`: exakt `Origin_year` (integer), `Exposure` (numeric); je Anfalljahr genau
      eine Zeile, genau die Jahre `first_orig_year:last_orig_year`, streng aufsteigend,
      endliche Werte > 0; Bestandsgröße je Anfalljahr in einer einheitlichen Einheit
      (z. B. Beitragsvolumen). `NULL` lässt `sicr` mit konstanter Exposure 1 rechnen — für
      Realbestände nicht geeignet, daher explizit liefern.
- [ ] `historic_indices`: `Calendar_year` (integer), `Index_gross` (numeric), sinnvollerweise
      auch `Index_re` (numeric; fehlt sie, setzt `expand_historic_indices()` sie auf 0, für
      RV-Indexklauseln ist sie nötig). Streng aufsteigend, lückenlos, beginnt spätestens bei
      `first_orig_year` und endet bei `last_orig_year`; Werte sind Jahreswachstumsraten in
      (-1, 1) (z. B. 0.02 für 2 %).
- [ ] `reinsurance` (optional, für RV-Sichten): `Origin_year` (integer), `Priority` (numeric),
      `Limit` (numeric; trotz `E-F07` ausdrücklich liefern), `Base_year` (integer),
      `Margin_type` (character, `APK`/`SIC`/`FIC`/`none`), `Margin` (numeric, [0, 1]),
      `Quota_share` (numeric, [0, 1]); je Anfalljahr genau eine Zeile, genau
      `first_orig_year:last_orig_year`; `Priority`, `Limit` endlich und >= 0; `Base_year <=
      last_orig_year` und in den (erweiterten) Indizes enthalten; keine AAD/AAL-Spalten
      (von `sicr` 1.1.1 nicht angewendet, `sicr_validate()` meldet sie als Fehler).
- [ ] Für aktive XL-Jahre (`Limit > 0`) gilt `G = threshold <` minimale Priorität (Paper
      D.2.2; sonst Warnung in `sicr_validate()`); Jahre ohne XL haben `Limit = 0` und
      `Margin_type = "none"`.

## 6. Gleiche Preisbasis und Indexjahr

- [ ] Alle Beträge in `claims_data`, Dreiecken und Auswertungen stehen auf **derselben
      nominalen Preisbasis** (gleiche Währung, gleicher Kalenderjahrbezug); niemals nominale
      Zahlungen mit indexierten Reserven mischen.
- [ ] `index_year` ist das fest dokumentierte Bezugsjahr der Indexierung; es muss im
      erweiterten Indexbereich liegen und je Bewertungsstichtag `index_year <=
      valuation_year` erfüllen (M5/M6-Vignettenprüfung). Ein Wechsel des Indexjahres ist eine
      bewusste Modellentscheidung und zu begründen (vgl. `D-F07`).
- [ ] `index_gross_future`/`index_re_future` dokumentieren die künftige Indexannahme; sie
      gelten für Jahre nach `last_orig_year`/dem Stichtag.
- [ ] `ultimate_backtest()` erwartet je Bestand zwei numerische Matrizen `paid` und
      `reserved` mit identischen Zeilen-/Spaltennamen (ganzzahlige, streng aufsteigende Jahre;
      Spalten lückenlos aufsteigend), endlichen Werten, mindestens einer Zeile und zwei
      Spalten: Zahlungen **inkrementell** je Kalenderjahr, Reserven am Ende des Spaltenjahres
      — beide auf derselben Preisbasis. Mehrere Bestände als benannte Liste von Matrizen.
- [ ] `actual_payments_matrix()` und die M3/M5/M6-Abdeckung vergleichen Ist-Zahlungen aus
      `claims_data$Cl_payment_cal`/`An_payment_cal` (nominal) mit nominalen Simulationen;
      `sicr` 1.1.1 hat hier den Befund `F-F01` (nominal gegen indexiert), die Korrekturen in
      `verbesserungen/` bzw. die Validierung sind zu beachten.

## 7. Bewertungsstichtage und Mehrstichtagsdaten

- [ ] Ein Einzelstichtag ist `last_orig_year` (Datenstand). Für Backtests/Abdeckung braucht
      die Datenbasis **Ist-Jahre nach dem Bewertungsstichtag**: M5/M6 verlangen
      `valuation_year >= first_orig_year`, `valuation_year < last_orig_year` und mindestens
      eine Zeile in `claims_data` mit `Calendar_year > valuation_year`; `horizons` (1..250,
      Standard 1) darf nicht über die vorhandenen Ist-Jahre hinausreichen.
- [ ] Je Stichtag `valuation_year` wird `base` auf den Stichtag gekürzt: `last_orig_year =
      valuation_year`, `claims_data` und `historic_indices` nur bis `valuation_year`,
      `active_annuities`/`reinsurance` bis `valuation_year`, `years_for_pools`/
      `years_for_ibnr_pools` nur Jahre `<= valuation_year` (mindestens ein Jahr).
- [ ] Für `sicr_tail_scenario_timeseries()` mehrere Versionssätze/Stichtage in `specs`
      liefern (je Eintrag `valuation_year`, optional `base`/`base_overrides`,
      `package_version`-Label, eigene `scenarios`); die Reihenfolge bestimmt die
      Driftrichtung, derselbe Seed koppelt die Stichtage; mindestens zwei Einträge für einen
      Drift-Vergleich. `paid`/`reserved` gelten gemeinsam für alle Einträge.
- [ ] Für die Kalibrierungsdiagnosen `data_origin = "real"` und einen nicht-leeren
      `portfolio_label` (ohne Personenbezug) setzen; `valuation_year`, `horizons`, `levels`,
      `views` und `groups` dokumentieren.
- [ ] Für M6-Zählkalibrierung die historischen Zellen (Anfalljahr × Abwicklungsjahr) mit
      beobachteten Schadenzahlen liefern, die aus `claims_data`/der Historie gebildet werden
      können; `valuation_year` und Ist-Jahr müssen vorhanden sein.

## 8. Vorgaben zu Statistik und Fenstern (vor dem Lauf festzulegen)

Diese Parameter sind Modell-/Fachvorgaben und keine stillen Defaults; sie sind vor der
Realbestands-Kalibrierung zu dokumentieren und zu begründen:

- [ ] Beobachtungsfenster: `first_orig_year`, `last_orig_year`, `years_for_pools`,
      `years_for_ibnr_pools` (welche Kalenderjahre für Pretail-/Nachlauf- und IBNR-Pools
      verwendet werden; sie müssen in den Daten liegen und je Stichtag nicht leer sein).
- [ ] Großschaden-/Klassenparameter: `threshold` G (positiv, mit RV-Priorität abgestimmt),
      `reserve_classes`, `expected_year_of_growing_large` bzw. die Methode des
      3.2.7-Schätzers (`median`/`mean`/`mode` in `prepare_data_growing_large()`),
      `lower_outlier_limit`/`upper_outlier_limit`.
- [ ] Tailparameter: `start_of_tail`/`end_of_tail` (M/T), Begründung der Tail-Form
      (`linear` paperkonform vs. optional `power`/`exponential`), `annuity_tail`
      (`shared`/`none`), Sterblichkeits-/Generationstafelannahmen; bei aktiven künftigen
      Renten warnt `sicr_validate()` bei `end_of_tail > 121` (250-Jahres-Horizont).
- [ ] M3-Benchmark: **offen** ist die Festlegung von Statistik und Fenster
      (`ultimate_history_benchmark(statistic = "mean" | "median", from, to, min_years)`);
      externer Benchmark je Bestand (DAV 9 % KH bzw. 10 % Feuer/Sach) oder eigene Historie;
      für die rollierende Bewertung ohne Look-ahead nur `own_history_mean` (Vorjahre).
      Die Wahl ist vor der Kalibrierung zu treffen und zu dokumentieren.
- [ ] Backtest-/Diagnosefenster: Bewertungsjahre, `horizons`, `levels` (Standard
      0.5/0.9/0.95), `views` (`claims`/`annuities`/`gross`/`rv`), `groups`
      (`reserve_class`/`origin_year`/`dev_year`), `drift_tolerance` (Standard 0.05;
      Schwellenmarkierung, keine Signifikanzaussage), `n`/Seeds, Szenario- oder
      Variantenliste (M4-Schwellen `min_pool_size`, `adaptive_target_rel_se`,
      `adaptive_max_pool_size`; M5/M6-Varianten; M6 `dispersion_alpha`, `alpha_method`,
      `cell_pooling`, `count_seed`, `n`).
- [ ] Kalibrierungs- und Prüfstrategie: getrennte Kalibrierungs-/Validierungszeiträume
      oder rollierende Stichtage, Mindestbesetzung je Zelle/Pool (dünne Pools und
      rechtszensierte junge Jahrgänge offen ausweisen), `data_origin = "real"` und
      `portfolio_label` in jedem Ergebnisbericht; keine automatische Default-Änderung aus
      einer Realbestandsdiagnose ohne neue Owner-Entscheidung.

## 9. Lizenzen, Datenschutz und Ablage

- [ ] Datenquelle, Lizenz/vertragliche Nutzungsrechte, Erhebungsstichtag, Version/Checksumme
      und Ansprechpartner dokumentieren. Die Nutzung muss Analyse, Weitergabe innerhalb des
      Projekts und eine Ablage/einen Verweis im Repository erlauben; das Repository steht
      unter GPL-3 ([`LICENSE`](../LICENSE)) und ist öffentlich — Daten dürfen nur eingecheckt
      werden, wenn ihre Lizenz das erlaubt. Sonst nur Metadaten/Checksumme und einen
      beschriebenen Bezugsweg ablegen, keine Rohdaten.
- [ ] Keine personenbezogenen Daten: pseudonymisierte `Claim_id`/`Annuity_id`, keine Namen,
      Adressen, Geburtsdaten, Vertrags-/Aktenzeichen, Freitextfelder oder seltene
      Einzelmerkmale; nur `Birth_year` und `Gender` wie im Schema. Bei echten Beständen
      Rechtsgrundlage, Zweckbindung, Auftragsverarbeitung/Geheimhaltung, Zugriffsrechte,
      Lösch-/Aufbewahrungsregeln und ggf. Anonymisierung/Schwellenwertbildung für kleine
      Zellen mit der Datenschutz-/Rechtsfunktion klären (Datenschutz-Folgenabschätzung, wenn
      nötig).
- [ ] Keine Zugangsdaten, Schlüssel oder vertraulichen Vertragsbestandteile im Repository,
      in Skripten, Kommandozeilenargumenten oder Ergebnis-CSV.
- [ ] `data_origin = "example"`/`"synthetic"`/`"real"` und `portfolio_label` eindeutig
      setzen; Beispiel-/synthetische Ergebnisse nie als Realbestandsergebnis ausweisen.

## 10. Abnahme vor dem ersten Reallauf

- [ ] `base` vollständig, alle Tabellen in den geforderten Spaltentypen, sortiert und ohne
      Dubletten/NA (bei `sicr` 1.1.1 positionsabhängige Zuordnungen beachten: Tabellen nach
      Schlüsseln sortieren oder `sicr_e2e_normalize_base()` verwenden).
- [ ] `sicr_validate(base)` liefert `valid = TRUE` (keine Fehler; Warnungen dokumentieren,
      insbesondere `G <` minimale XL-Priorität).
- [ ] Stichproben-/Plausibilitätsprüfung: Summen, Jahresendreserven, Renten-Cashflows und
      Dreiecke stimmen mit der Buchhaltung/Backtesting-Grundlage überein; `paid`/`reserved`
      und `claims_data` auf gleicher Preisbasis.
- [ ] Ergebnis- und Metadatentabellen versioniert abgelegt (`data_origin = "real"`,
      `portfolio_label`, Parameter, Seeds, Fenster, Datensatz-Checksumme) und mit
      [`Realdaten.md`](Realdaten.md) sowie dem jeweiligen Diagnoseskript
      (`skripte/methode_m5_kalibrierung.R`, `skripte/methode_m6_kalibrierung.R`,
      `skripte/methode_validierung.R`) ausgeführt.
