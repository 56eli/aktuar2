# Realdaten für die Kalibrierung (Entscheidung und Status)

Die Kalibrierungsdiagnosen aus M3, M4, M5, M6 und dem EB-Pooling sind auf den
Beispiel- und synthetischen Daten des Repositories lauffähig. Zusätzlich liegt
ein reproduzierbarer Kalibrierungslauf auf dem öffentlichen CASdatasets-Feuerbestand
als ausdrücklich gekennzeichneter **FR/Proxy-only**-Test vor (siehe unten).
Für eine belastbare deutsche Realkalibrierung fehlen weiterhin reale deutsche
Bestände/Dreiecke im für `sicr` erforderlichen Schema. Welche Felder, Schemata und
Vorgaben ein realer Bestand mitbringen muss, steht in der
[Datenanforderungs-Checkliste](Realdaten_Anforderung.md).

## Owner-Entscheidung (2026-12-16)

Owner-Antwort in der oc1-Sitzung am 2026-12-16 UTC, verbatim:

> 5 dont know where to get. either acquire them if freely available or defer

## Verfügbarkeitsprüfung (Stand 2026-12-16)

Geprüft wurden öffentlich verfügbare aggregierte Abwicklungsdreiecks-Datensätze,
insbesondere die Datensätze des R-Pakets `ChainLadder` (z. B. `GenIns`/`GenInsLong`,
`AutoBI`). Sie liegen als Dreiecke (Anfalljahr × Abwicklungsjahr) vor und enthalten
nicht die für die Kalibrierung von `sicr` und den `methode/`-Diagnosen nötigen
Strukturen:

- keine schadenebenen Zahlungs- und Reservehistorien (`claims_data` mit
  Kalenderjahren, Reserven, erwarteten Zahlungen),
- keine Rentenbestände (`pool_of_annuities`, `active_annuities`) und keine
  Sterbetafel-/Generationstafel-Daten,
- keine Exposure-, Historienindex- und Rückversicherungsstrukturen,
- keine mehreren Bewertungsstichtage/Versionssätze und Ist-Folgejahre für die
  M3-/M5-/M6-Abdeckungs- und Backtesting-Diagnosen.

Ein künstliches Ergänzen dieser Felder aus aggregierten Dreiecken wäre keine
reale Kalibrierung, sondern eine neue synthetische Konstruktion. Diese Dreiecke
bleiben daher ungeeignet.

### Getesteter öffentlicher Einzelschadenbestand: CASdatasets Feuer-/Damage-Schäden

Im geschützten `/sicr`-Testdienst (botrunner, `docs/SICR.md`) wurde ein frei
verfügbarer, schadenebener Bestand gefunden, auf das `claims_data`-Schema abgebildet
und in einem echten `sicr()`-Lauf im Browser (webR 0.6.1 / R 4.6.0) getestet.
Der ausgelieferte Dienst (Stand 2026-12-16) führt die unveränderte `sicr`-1.1.1-Pipeline
im Browser mit Parametern, CSV-Uploads und -Exporten sowie der optionalen
browser-adaptierten Methodendiagnose (M1/M1b) und Backtest/Zählschicht (M3/M5/M6;
illustrativ, nicht kalibriert, keine Default-Änderung) aus; der Login ist durch HTTP Basic
Auth mit per-IP-Bremse geschützt (10 Fehlversuche in 24 h je IP, 24-h-Bann, vierter Bann
permanent), Realdaten-Uploads nimmt ein separater Empfänger mit 1 GiB Gesamtvolumen an und
bewahrt sie bis zur Löschung durch den Betreiber auf (kein Backup; Uploads stoppen vor
weniger als 1 GiB freiem Speicher).

- **Quelle und Lizenz:** CASdatasets `freclaimset3fire9207` (und unterstützt
  `freclaimset3dam9207`), 58.056 anonymisierte/randomisierte französische
  kommerzielle Feuer-/Damage-Schäden 1992–2007 mit kumulativen Jahreszahlungen
  `paid_Y15..Y0` und erwarteten Zahlungen `inc_Y15..Y0`; CASdatasets 1.2-1
  (Dutang & Charpentier), DOI `10.57745/P0KHAG`, Paketlizenz GPL (>= 2).
  Dokumentation: <https://dutangc.github.io/CASdatasets/reference/freclaimset9207.html>;
  Datei: <https://raw.githubusercontent.com/dutangc/CASdatasets/master/data/freclaimset3fire9207.rda>
  (SHA-256 `4d2ac53791ac47d59060edf9940a1ba76bbcf70c0357253feea123a67ec086e1`).
- **Abbildung auf `claims_data`:** `Claim_id` deterministisch synthetisch,
  `Origin_year` aus `OccurDate`, `Calendar_year` 1992–2007, `Cl_payment_cal` als
  Jahresinkrement aus `paid_Yj`, `Cl_reserve = inc - paid`,
  `An_payment_cal = An_reserve = 0`; Zeilen mit Nullzahlung und Nullreserve werden
  weggelassen. Konverter, Fixture und Teststand liegen im internen
  botrunner-Betriebsrepo (`services/web/tools/convert_freclaimset3.py`,
  `services/web/tests/fixtures/sicr_realdaten/`, `docs/SICR.md`). Das volle
  Konvertat hat 105.579 Zeilen (4,69 MiB, SHA-256
  `46356aa465bbc54b3c712ee8c97e77f5d74b121546407a73f628a5b8519884df`) und bleibt
  unter dem 25-MiB-CSV-Limit der `/sicr`-Seite; es wird nicht committet.
- **Proxy-Indizes und -Exposure:** `historic_indices_1992_2007.csv` (SHA-256
  `7127796f8517862dfc341c9bb2aa9e94a68398be0f1f789ee73a1e0955621ea0`) und
  `exposure_1992_2007.csv` (SHA-256
  `766c7b20c547ea183db8a2addbad0d9c16688d7f1a8188c0f530bcdcf081cf0c`) sind
  reale deutsche Reihen (World-Bank-CPI bzw. GDV-Vertragsbestand), aber nur
  Proxys für französische kommerzielle Feuerdaten und deren Exposure.
- **Testlauf und Proxy-Annahmen:** Der Browserlauf nutzte diese Proxy-Indizes
  und -Exposure; Renten, Sterblichkeit, Age-Shift und Rückversicherung wurden
  deaktiviert und als `NULL` übergeben, weil der Bestand keine Renten-/Sterbedaten
  enthält. Parameter (u. a. `threshold = 400000` auf `index_year = 2007`,
  `first_orig_year = 1992`, `last_orig_year = 2007`, `n = 1`, `seed = 42`) und
  Messwerte (Brutto-/Netto-Best-Estimate rund 224,4 Mio. €, bekannte Schäden rund
  201,8 Mio. €, IBNR rund 22,6 Mio. €; identischer Repeat; abweichende
  `seed = 43`- und `n = 2`-Läufe; Browser-Validierungsfehler) stehen im
  botrunner-Teststand.

### Kalibrierungslauf M3–M6 auf dem CASdatasets-Bestand (FR/Proxy-only, 2026-12-16)

Der öffentliche Bestand wurde mit **M3–M6** als Proxy-Diagnose kalibriert. Die
Ergebnisse sind **eindeutig französisch/Proxy-only** und keine deutsche
Realkalibrierung: französische kommerzielle Feuerdaten, deutsche CPI-/GDV-Reihen
als Indizes/Exposure, keine Renten-, Sterblichkeits-, Age-Shift- oder echten
Rückversicherungsdaten (alle `NULL`/deaktiviert). Keine Defaults von `sicr` oder
`methode/` wurden geändert; die minimale API-Anpassung erlaubt lediglich
`pool_of_annuities = NULL` in `sicr_scenario_build()`/`.m5_build_case()`.

Reproduktion (R 4.4.2, `sicr` 1.1.1, skripte/methode_kalibrierung_casdatasets.R,
`AKTUAR_ROOT` = Repo-Wurzel; Eingaben nicht im Repository):

```sh
Rscript skripte/methode_kalibrierung_casdatasets.R \
  <sicr-claims-fire.csv> <historic_indices_1992_2007.csv> \
  <exposure_1992_2007.csv> ergebnisse 2 42
```

- **Quellen/Hashes:** Claims 105.579 Zeilen, 58.056 Schäden, SHA-256
  `46356aa465bbc54b3c712ee8c97e77f5d74b121546407a73f628a5b8519884df`; Indizes
  `7127796f8517862dfc341c9bb2aa9e94a68398be0f1f789ee73a1e0955621ea0`;
  Exposure `766c7b20c547ea183db8a2addbad0d9c16688d7f1a8188c0f530bcdcf081cf0c`.
  Die Metadaten-CSV hält Quellen, Hashes, Parameter und Grenzen fest.
- **Parameter (Annahmen, keine Owner-Entscheidungen):** `first_orig_year = 1992`,
  `last_orig_year = 2007`, Bewertung `valuation_year = 2006`, Backtest
  `backtest_year = 2007`, `index_year = 2006` (Indexjahr muss für den Backtest
  ≤ Bewertungsjahr sein; die Browser-Messung ohne Backtest nutzte 2007),
  `threshold = 400000`, `expected_year_of_growing_large = 3`,
  `reserve_classes = 1;200001;400001;700001;1400001`,
  `years_for_pools = years_for_ibnr_pools = 1998:2007` (im Bewertungsjahr auf
  1998–2006 gefiltert), `start_of_tail = 17`, `end_of_tail = 50`,
  `index_gross_future = 0.03`, `index_re_future = 0.02`, `n = 2`,
  `seed = 42..43`, M6-`count_seed = 100042`. M5 nutzt sieben Szenarien
  (`M_low`, `M_high`, `T_low`, `T_high`, `tail_fast`, `tail_slow`,
  `tail_exponential`) ohne Sterblichkeits-/Rentenszenarien.
- **Kennzeichnung:** `data_origin = "real"` ist der von der API zugelassene Wert
  für reale öffentliche Beobachtungen; jede Ergebnis-CSV trägt zusätzlich
  `portfolio_label = "CASdatasets freclaimset3fire9207 (FR/Proxy-only:
  DE-CPI/GDV-Proxy-Indizes und -Exposure, Renten/RV deaktiviert)"`,
  `proxy_only = TRUE` und `datensatz = "casdatasets_fire_proxy"`; die Metadaten
  setzen `calibration_status = "public_realdata_proxy_only_fr"` und
  `annuities_enabled = reinsurance_enabled = mortality_enabled = age_shift_enabled = FALSE`.
- **M3 (Ultimate/Abdeckung):** Aus den konvertierten Schadendaten (nominale
  Dreiecke 1992–2007, `Cl_payment_cal`/`Cl_reserve`) ergeben sich 15 Kennzahljahre
  (1993–2007): Mittel 0,8704, Median 0,7819, Min 0,3603, Max 2,1962, 15/15 über
  dem illustrativen 10-%-Benchmark, 1/15 über eigener Historie; die
  Historical-Benchmark-Kalibrierung ist 0,8704. Die Verteilungsabdeckung
  (Bewertung 2006, Ist 2007, 2.460 Zellen) liegt bei 0,8541 / 0,8654 / 0,8671
  (50/90/95 %), PIT 0,5044, CRPS 45.976,4; `claims` und `gross` sind identisch,
  weil Renten deaktiviert sind. Die `n = 2`-Intervalle sind nur Min/Max-Grenzen
  und daher stark illustrativ.
- **M4 (Poolstabilität/Schwellen/EB):** Neun Varianten (Baseline, feste/adaptive
  Schwellen, EB-Punkt/EB-Unsicherheit). Das illustrative Ranking führt
  `adaptive_rel_se_0_5_cap10` (Score 0,28548), `adaptive_rel_se_0_75` (0,28555)
  und `eb_point` (0,28582); die Baseline liegt auf Rang 7 (0,45215). Die
  erwarteten IBNR-Zellen umfassen nur 4 aktive Zellen (Abdeckung 0–0,25), daher
  ist dieser Teil nicht belastbar. Keine Default-Übernahme.
- **M5 (M/T/Tail):** Mit dem Ein-Jahres-Horizont 2006→2007 und
  `start_of_tail = 17` (maximal beobachtetes Abwicklungsjahr 16) sind alle sieben
  Szenarien identisch zur Baseline (Score 0,16155, Abdeckung 0,8541/0,8654/0,8671,
  PIT 0,5044, CRPS 45.976,4); Renten-Nachlauf- und Sterblichkeitsthemen haben
  0 Szenarien, weil die Daten dafür fehlen. Aussagen zu längeren Nachläufen oder
  Langlebigkeit brauchen mehrere Ist-Horizonte und deutsche Renten-/Sterbedaten.
  Keine Default-Übernahme.
- **M6 (Zählschicht):** 58 historische Zellen (alle positiv), Überdispersion
  2,5693 (df 51, Chi² 131,03, p = 5,69e-09, `overdispersed = TRUE`), daher
  `auto_method = negbin`. Baseline `alpha_moments = 0,2966`, `alpha_mle = 0,4389`;
  Zellbündelung w2 reduziert auf 32 Schätzellen (Überdispersion 2,6023,
  `alpha_moments = 0,1828`, `alpha_mle = 0,1974`). Auf 7 aktiven IBNR-Zellen ist
  die Baseline-Abdeckung (deterministisch) count 0,714 / gross 0,429 mit PIT
  0,5 / 0,357; NB2 gross 0,429 / 0,571 / 0,571. Das Varianten-Ranking führt die
  Baseline (Score 0,34583), Zellbündelung verschlechtert den Score (+0,04762);
  der Themenbeleg `count_layer_method` nennt NB2 als beste Methode (−0,10119
  gegenüber deterministisch), auf nur 7 Zellen rein illustrativ. Keine
  Default-Änderung.
- **Ergebnisdateien:** `ergebnisse/methode_kalibrierung_casdatasets_fire_`,
  `m3_ultimate.csv`, `m3_ultimate_summary.csv`, `m3_benchmark_calibration.csv`,
  `m3_coverage.csv`, `m4_coverage.csv`, `m4_ranking.csv`, `m4_pool_summary.csv`,
  `m5_coverage.csv`, `m5_ranking.csv`, `m5_topics.csv`, `m5_recommendation.csv`,
  `m6_coverage.csv`, `m6_ranking.csv`, `m6_ranking_method.csv`, `m6_models.csv`,
  `m6_topics.csv`, `m6_recommendation.csv` und `metadata.csv`. Rohdaten werden
  nicht committet.

### Grenzen des Proxy-Laufs

- französische kommerzielle Feuerdaten statt deutscher Einzelschäden;
- deutsche CPI-/GDV-Reihen als Proxy für Indizes und Exposure;
- keine Renten-, Sterbetafel-, Age-Shift- oder echten Rückversicherungsdaten
  (alle deaktiviert, nicht synthetisch aufgefüllt);
- nur ein Backtest-Jahr (2006→2007), damit sind M5-Mehrjahres- und
  Sterblichkeitsaussagen nicht prüfbar; M4-IBNR und M6-IBNR-Zellen sind klein
  (4 bzw. 7 Zellen) und `n = 2` nur illustrativ;
- alle Empfehlungen/Rankings sind Diagnosevorlagen, keine Default-Änderung.

## Status

Die **deutsche Realkalibrierung** der `methode/`-Diagnosen bleibt zurückgestellt:
Der geprüfte öffentliche CASdatasets-Bestand ist ein realer französischer
Einzelschadenbestand, deckt aber die für deutsche Bestände, Renten/Sterblichkeit
und echte Rückversicherung nötigen Strukturen nicht ab. Auf ihm liegt nun der
oben beschriebene FR/Proxy-only-Kalibrierungslauf für M3–M6 vor. Die
paperkonformen Defaults und die bestätigten Owner-Entscheidungen (Option A für
M1 E1–E3, Alt-Schäden, M5 und M6) bleiben unverändert. Auch die
[M8-Evidenzprüfung](M8_Evidenz.md) auf den Beispiel-/synthetischen Daten findet
keine belastbare gemeinsame Kalenderjahr-Wirkung; Punkte 9–11 aus Issue #25
bleiben ohne Default-Änderung zurückgestellt. Sobald passende deutsche Realdaten
vorliegen, werden dieselben Aufrufe mit `data_origin = "real"`,
`portfolio_label`, passenden `base`-Daten und mehreren Horizonten ausgeführt.

**Wege nach vorn:**

- vom Owner bereitgestellte anonymisierte Bestände (deutsche Einzelschäden
  inklusive Renten/Sterblichkeit und echter Rückversicherung), z. B. über den
  bestehenden „Realdaten hochladen“-Empfänger des `/sicr`-Dienstes;
- anonymisierte Versichererkooperation/NDA für passende deutsche Bestände;
- reale deutsche Sterbetafeln/Indizes mit real abgeleiteten Schadenbeispielen
  kombinieren; rein synthetisches Auffüllen nur ausdrücklich gekennzeichnet.

Die notwendigen Felder, Schemata, Preisbasis- und Statistikvorgaben sowie Lizenz-/
Datenschutzpunkte fasst die
[Datenanforderungs-Checkliste](Realdaten_Anforderung.md) zusammen.
