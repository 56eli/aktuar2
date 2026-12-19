[← README](../README.md)

<a id="stufe-3-ergänzungen-seit-pr-3"></a>
## Stufe 3: Ergänzungen seit PR #3

### Wie die Methode über die Versionen besser wurde

Die Entwicklung lässt sich in vier Stände fassen. Jeder Stand beantwortet eine andere Frage:
Was rechnet `sicr`? Wo rechnet es falsch? Welche Unsicherheit und Diagnostik fehlt? Was hat
der Owner entschieden, was liefert ein öffentlicher Proxy-Bestand und was braucht weiterhin
reale deutsche Daten?

**1. Ausgangsstand — sicr 1.1.1 (Commit `c0ad2ad`).** Das Paket implementiert die
Skowasch-Methode paperkonform im Kern, aber nur als Punkt- und Realisationsrechnung mit
wenigen Eingabeprüfungen: 83 Funktionen, 76 `test_that`-Blöcke mit 200 Erwartungen im
ersten Stand (PR [#1](https://github.com/56eli/aktuar2/pull/1)), 30 belegte Fehler (8 hoch)
und 12 Verbesserungsvorschläge. Risikomaße, Pooldiagnostik, Ultimate-Backtesting,
Verteilungsabdeckung, Poolstabilität, Nachlaufkalibrierung und stochastische
Spätgroßschadenzahlen fehlen oder sind nur ansatzweise vorhanden.

**2. Befunde und Korrekturen (PRs #3–#9).** Die unabhängige Gegenprüfung (PR
[#3](https://github.com/56eli/aktuar2/pull/3)) und die Nachprüfung (PR
[#4](https://github.com/56eli/aktuar2/pull/4)) machten aus dem Audit einen belastbaren
Befundstand: Both-ways 30/30, unabhängige Mutanten 10/10, Verbesserungsmutanten 12/12. Die
Korrekturen wurden je Funktion zusammengeführt (`verbesserungen/README.md`, `laden.R`, PR
[#8](https://github.com/56eli/aktuar2/pull/8)); die Wirkung der schweren Befunde ist auf
den Beispieldaten beziffert (A-F01 −2,9 bis −5,0 % Poolmasse, D-F01 +1,86 %
Rentenzahlungen, D-F07 −10,6 % künftige Basisrenten, E-F01 −7,04 % zediertes XL / +2,91 %
netto, F-F01 +5,95 %). Die Effizienzvorschläge sparen bei C-V02 8,2–11,4×, E-V01 6,4–6,6×,
D-V01 3,1–4,4× und F-V01 2,2–2,5× Zeit; A-V02 und B-V02 sind langsamer und nur
Lesbarkeitsgewinn. Dazu kamen reproduzierbare CI mit Render-/Wächterprüfungen (PR
[#6](https://github.com/56eli/aktuar2/pull/6)) und die selbstenthaltene Präsentation (PR
[#5](https://github.com/56eli/aktuar2/pull/5)).

**3. M1–M6, Validierung und E2E (PRs #10–#41).** Die Empfehlungsliste (PR
[#10](https://github.com/56eli/aktuar2/pull/10)) wurde schrittweise als optionale Hülle
umgesetzt und gemessen:

- **M1/M1b:** Verteilung und Risikomaße, getrennte Prozess-/Parameter-/Modellunsicherheit;
  Regeln für eine kombinierte Aussage als Entscheidungsvorlage (PRs
  [#11](https://github.com/56eli/aktuar2/pull/11), [#16](https://github.com/56eli/aktuar2/pull/16),
  [#30](https://github.com/56eli/aktuar2/pull/30), [#32](https://github.com/56eli/aktuar2/pull/32)).
- **M2/M3:** Pooldiagnostik und Szenario-Hülle, Ultimate-Backtesting, Verteilungsabdeckung
  und Benchmark-Kalibrierung aus eigener Historie (PRs
  [#13](https://github.com/56eli/aktuar2/pull/13), [#14](https://github.com/56eli/aktuar2/pull/14),
  [#26](https://github.com/56eli/aktuar2/pull/26)).
- **M4:** feste/adaptive Poolschwellen mit M3-Validierung, 3.2.7-Schätzung des Jahres des
  Großwerdens und EB-Pooling mit ausgewiesener Pooling-Unsicherheit (PRs
  [#15](https://github.com/56eli/aktuar2/pull/15), [#19](https://github.com/56eli/aktuar2/pull/19),
  [#29](https://github.com/56eli/aktuar2/pull/29), [#38](https://github.com/56eli/aktuar2/pull/38),
  [#41](https://github.com/56eli/aktuar2/pull/41)). Auf den Beispieldaten ist das EB-Pooling
  im `minimal`-Fall besser als die Baseline, im `full`-Fall bleibt die Baseline vorn; alles
  ist illustrativ, ohne Realbestand-Validierung.
- **M5:** Nachlauf-/Sterblichkeitsszenarien, getrennte Renten-Nachlauf-Sensitivität als
  Option, Generationstafel, Kalibrierungsdiagnose und Zeitreihe über Bewertungsstichtage mit
  Drift-Hinweis (PRs
  [#17](https://github.com/56eli/aktuar2/pull/17), [#21](https://github.com/56eli/aktuar2/pull/21),
  [#22](https://github.com/56eli/aktuar2/pull/22), [#23](https://github.com/56eli/aktuar2/pull/23),
  [#24](https://github.com/56eli/aktuar2/pull/24), [#39](https://github.com/56eli/aktuar2/pull/39)).
  Die Score-Unterschiede auf den Beispieldaten sind klein und verrauscht; kein Default ändert
  sich.
- **M6:** stochastische Zählschicht (Poisson/NB/deterministisch, später multiplikativer
  O/E-Bootstrap), optionale `alpha`-MLE/Zellbündelung, M3-Validierung und Kalibrierungsdiagnose
  samt synthetischer NB2-/Poisson-Kalibrierung (PRs
  [#18](https://github.com/56eli/aktuar2/pull/18), [#20](https://github.com/56eli/aktuar2/pull/20),
  [#27](https://github.com/56eli/aktuar2/pull/27), [#28](https://github.com/56eli/aktuar2/pull/28),
  [#40](https://github.com/56eli/aktuar2/pull/40)). Messbar: Im `minimal`-Beispiel steigt der
  Brutto-TVaR 95 % von 5,12 Mio. (deterministisch) auf 11,64 Mio. (Poisson, +127 %), das
  Brutto-SD im `full`-Beispiel um 25,9 %; die synthetische Kalibrierung hält das Niveau
  (Ablehnung 0,04 bei 0,05) und zeigt die Dämpfung des `alpha`-Schätzers durch Zellbündelung.
- **Standardlauf, Validierung, E2E:** `sicr_standard_report()` führt M1/M1b, M2 und optional
  M3/M5-Backtest maschinenlesbar zusammen; `sicr_validate()` prüft Eingaben und
  Reconciliation (43 bestandene Prüfungen in den Beispieldaten, keine stillen Korrekturen);
  die E2E-Validierung mit synthetischer Wahrheit bestätigt Bias innerhalb der
  Monte-Carlo-Streuung, Überdeckung 0,90 = 0,875 und SBC-Mittelrang 0,434 (PRs
  [#34](https://github.com/56eli/aktuar2/pull/34), [#35](https://github.com/56eli/aktuar2/pull/35),
  [#36](https://github.com/56eli/aktuar2/pull/36), [#37](https://github.com/56eli/aktuar2/pull/37)).
  Die Dokument- und Zitatbereinigung (PRs
  [#31](https://github.com/56eli/aktuar2/pull/31), [#33](https://github.com/56eli/aktuar2/pull/33))
  ersetzte verwaiste Quellcode-Zeilenverweise durch stabile Paketfunktionen.

**4. Owner-Entscheidungen, Realdaten und Kalibrierung (PRs #42–#52).** Am
2026-12-16 bestätigte der Owner die empfohlenen Optionen („1-4 sounds good“) für M1 E1–E3,
den Alt-Schäden-Ausschluss in M4, M5 und M6; die paperkonformen Defaults bleiben unverändert,
eine kombinierte Unsicherheitsausgabe ist nicht implementiert. Auf die Realdatenfrage
antwortete er („5 dont know where to get. either acquire them if freely available or
defer“): Die Prüfung aggregierter öffentlicher Dreiecke ergab kein passendes schadenebenes
Schema; die Checkliste aus PR [#44](https://github.com/56eli/aktuar2/pull/44) beschreibt, was
ein Realbestand mitbringen muss. Ein öffentlicher schadenebener CASdatasets-Feuerbestand
(`freclaimset3fire9207`, 58.056 französische kommerzielle Schäden 1992–2007) wurde im
geschützten `/sicr`-Dienst konvertiert und mit deutschen Proxy-Indizes/-Exposure sowie
deaktivierten Renten/RV getestet; PR [#52](https://github.com/56eli/aktuar2/pull/52)
kalibrierte darauf M3–M6 reproduzierbar als ausdrücklich **FR/Proxy-only** (18 kleine
Ergebnis-CSVs unter `ergebnisse/methode_kalibrierung_casdatasets_fire_*.csv`, keine Rohdaten
im Repository; M3: 15 Kennzahljahre 1993–2007, Mittel 0,8704; M4: Baseline Rang 7 von 9;
M5: Ein-Jahres-Horizont 2006→2007, alle sieben Szenarien wie Baseline; M6: Überdispersion
2,5693, `negbin`, 58 Zellen), ohne Defaults zu ändern. Deutsche Einzelschäden, individuelle
Renten/Sterblichkeit und echte Rückversicherung deckt der Bestand nicht ab; diese deutsche
Realkalibrierung bleibt zurückgestellt ([`methode/Realdaten.md`](../methode/Realdaten.md)). Die
M8-Evidenzprüfung (PR [#45](https://github.com/56eli/aktuar2/pull/45)) findet in den
M3-Residuen der Beispieldaten keine belastbare gemeinsame Kalenderjahr-Wirkung
(p = 0,34–0,72; synthetische Kontrolle hält das Niveau 0,04 und hat bei `year_sd = 0,1`
Power 0,83); Punkte 9–11 aus Issue #25 bleiben ohne Default-Änderung zurückgestellt. Die
Both-ways-Auswertung erfolgt seit PR [#46](https://github.com/56eli/aktuar2/pull/46)
kanonisch in R (`gegenpruefung/skripte/both_ways_auswerten.R`) und reproduziert
`gegenpruefung/both_ways.csv` byte-identisch.

Die Testsuite wuchs von 76 Blöcken/200 Erwartungen am Anfang auf 255 Blöcke/3421 Erwartungen.
PR [#47](https://github.com/56eli/aktuar2/pull/47) gliederte dieses README in die drei Stufen
und ergänzte die vollständige Änderungsliste; PR
[#48](https://github.com/56eli/aktuar2/pull/48) ergänzte die statische, selbstenthaltene
GitHub-Pages-Seite unter [`docs/`](../docs/index.html), die seit PR
[#49](https://github.com/56eli/aktuar2/pull/49) unter
[https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/) live ist (Quelle
`main`/`docs`, byte-identisch ausgeliefert) und lesbare Live-Formulierungen trägt. PR
[#50](https://github.com/56eli/aktuar2/pull/50) machte die drei Oberflächen (öffentlicher
Rechner, geschützter `/sicr`-Dienst, R-Hülle) und den getesteten CASdatasets-Stand explizit;
PR [#52](https://github.com/56eli/aktuar2/pull/52) ergänzte den FR/Proxy-only-Kalibrierungslauf
und die Ergebnis-CSVs; PR [#53](https://github.com/56eli/aktuar2/pull/53) aktualisiert dieses
README auf den Entwicklungsstand durch #49, #50 und #52 (Status, Testzahlen,
Änderungsliste). PR [#54](https://github.com/56eli/aktuar2/pull/54) beschreibt den aktuellen
`/sicr`-Deploy-Stand (CSV-Uploads und -Exporte, optionale browser-adaptierte
Methodendiagnose/Backtest-Schicht, Login-Bremse und Realdaten-Empfänger) in
[`README.md`](../README.md), [`docs/README.md`](../docs/README.md), [`docs/index.html`](../docs/index.html),
[`methode/README.md`](../methode/README.md) und [`methode/Realdaten.md`](../methode/Realdaten.md).

### Vollständige Änderungsliste seit PR #3

Die folgenden Tabellen nennen jeden seit PR #3 gemergten Pull Request und den der
README-Aktualisierung (#53), chronologisch nach Themen gruppiert; die PR-Nummer verlinkt den
Pull Request, die Dateispalte die wichtigsten Belege im Repository (weitere Dateien, Ergebnisse
und Tests stehen im jeweiligen PR).

#### Prüfrunden, Artefakt und Konsolidierung (PR #3–#9)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#3](https://github.com/56eli/aktuar2/pull/3) | Unabhängige Gegenuntersuchung des Audits: Both-ways-Prüfung aller 30 Befunde, Urteile, Upstream-Handoff, Widerlegung „Anhang D“, Reproduktionsbefehle | [`gegenpruefung/bericht.md`](../gegenpruefung/bericht.md), [`gegenpruefung/upstream.md`](../gegenpruefung/upstream.md), [`gegenpruefung/urteile.csv`](../gegenpruefung/urteile.csv), [`gegenpruefung/both_ways.csv`](../gegenpruefung/both_ways.csv), [`gegenpruefung/reproduktion.md`](../gegenpruefung/reproduktion.md) |
| [#4](https://github.com/56eli/aktuar2/pull/4) | Unabhängige Nachprüfung (Runde 3), konsolidierter Bericht und Präsentation: eigene Mutanten, Wirkungs-/Benchmark-Spannen | [`nachpruefung/bericht.md`](../nachpruefung/bericht.md), [`nachpruefung/README.md`](../nachpruefung/README.md), [`bericht/bericht.md`](../bericht/bericht.md), [`artefakt/sicr_methode.html`](../artefakt/sicr_methode.html) |
| [#5](https://github.com/56eli/aktuar2/pull/5) | Selbstenthaltenes HTML-Artefakt, Zuordnung Befund–Methodenschritt, Render-Wächter gegen externe Ressourcen und MathJax | [`artefakt/sicr_methode.html`](../artefakt/sicr_methode.html), [`daten/befunde_methodenschritt.csv`](../daten/befunde_methodenschritt.csv), [`skripte/render.R`](../skripte/render.R) |
| [#6](https://github.com/56eli/aktuar2/pull/6) | Audit-Follow-up: positionssichere Korrekturen D-F02/D-F03, Gleichheitstests, CI mit gepinntem Checkout und Docker-`--user`, testbare Wächter, reproduzierbare Testtabelle | [`verbesserungen/D-F02.R`](../verbesserungen/D-F02.R), [`verbesserungen/D-F03.R`](../verbesserungen/D-F03.R), [`skripte/pruefe_guards.R`](../skripte/pruefe_guards.R), [`skripte/umgebung.R`](../skripte/umgebung.R), [`r-tests.yml`](../.github/workflows/r-tests.yml) |
| [#7](https://github.com/56eli/aktuar2/pull/7) | Konsolidierung: fachliche Kurzfassung und Empfehlungen für Aktuare, Aufräumen der Analysestruktur, Archiv der frühen Gegenprüfungsnotizen | [`bericht/bericht.md`](../bericht/bericht.md), [`archiv/README.md`](../archiv/README.md), [`analyse/paper_abgleich.md`](../analyse/paper_abgleich.md) |
| [#8](https://github.com/56eli/aktuar2/pull/8) | Empfehlungen umgesetzt: Korrekturen je Funktion zusammengeführt, `lade_korrekturen()`, Positionszuordnung/Validierung, AAD/AAL-Abgrenzung, Anwendungshilfe | [`verbesserungen/README.md`](../verbesserungen/README.md), [`verbesserungen/laden.R`](../verbesserungen/laden.R), [`verbesserungen/C-F03.R`](../verbesserungen/C-F03.R), [`tests/verbesserungen/test-kombiniert.R`](../tests/verbesserungen/test-kombiniert.R) |
| [#9](https://github.com/56eli/aktuar2/pull/9) | Aufräumen: Protokolle archiviert, Shell-Schleifen konsolidiert, Korrektur-Shims vereinfacht, LF-Zeilenenden, `.gitignore` ergänzt | [`archiv/README.md`](../archiv/README.md), [`archiv/gegenpruefung_logs.tar.gz`](../archiv/gegenpruefung_logs.tar.gz), [`gegenpruefung/both_ways.csv`](../gegenpruefung/both_ways.csv), [`.gitignore`](../.gitignore) |

#### Empfehlungen und methodische Bausteine M1–M6 (PR #10–#33)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#10](https://github.com/56eli/aktuar2/pull/10) | Priorisierte Empfehlungen zur Weiterentwicklung der Methode (M1–M8, Best Value zuerst) und Einordnung in den Bericht | [`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md), [`bericht/bericht.md`](../bericht/bericht.md) |
| [#11](https://github.com/56eli/aktuar2/pull/11) | M1 erster Schritt: Realisationsausgabe, Quantile/VaR/TVaR, Unterdeckungswahrscheinlichkeit, Monte-Carlo-Fehler | [`methode/M1.R`](../methode/M1.R), [`skripte/methode_m1.R`](../skripte/methode_m1.R), [`tests/methode/test-M1.R`](../tests/methode/test-M1.R) |
| [#13](https://github.com/56eli/aktuar2/pull/13) | M2: Pooldiagnose (Besetzung, Zusammensetzung, Parameter) und Szenario-/Tornado-Hülle mit gekoppelten Seeds | [`methode/M2.R`](../methode/M2.R), [`skripte/methode_m2.R`](../skripte/methode_m2.R), [`tests/methode/test-M2.R`](../tests/methode/test-M2.R) |
| [#14](https://github.com/56eli/aktuar2/pull/14) | M3: Ultimate-Backtesting, Verteilungsabdeckung (Überdeckung, PIT, CRPS), Ist-Zahlungsmatrix | [`methode/M3.R`](../methode/M3.R), [`skripte/methode_m3.R`](../skripte/methode_m3.R), [`tests/methode/test-M3.R`](../tests/methode/test-M3.R) |
| [#15](https://github.com/56eli/aktuar2/pull/15) | M4 erster Schritt: IBNR-Pools nach späten Abwicklungsjahren oder Mindestpoolgröße bündeln, gekürzte Historien prüfen | [`methode/M4.R`](../methode/M4.R), [`skripte/methode_m4.R`](../skripte/methode_m4.R), [`tests/methode/test-M4.R`](../tests/methode/test-M4.R) |
| [#16](https://github.com/56eli/aktuar2/pull/16) | M1 zweiter Schritt: äußerer Schaden-Bootstrap und Szenario-Ensemble, Prozess-/Parameter-/Modellunsicherheit getrennt | [`methode/M1b.R`](../methode/M1b.R), [`skripte/methode_m1b.R`](../skripte/methode_m1b.R), [`tests/methode/test-M1b.R`](../tests/methode/test-M1b.R) |
| [#17](https://github.com/56eli/aktuar2/pull/17) | M5 erster Schritt: Nachlauf-/Sterblichkeitsszenarien, Nachweis des Renten-Nachlauf-Verdachts | [`methode/M5.R`](../methode/M5.R), [`skripte/methode_m5.R`](../skripte/methode_m5.R), [`tests/methode/test-M5.R`](../tests/methode/test-M5.R) |
| [#18](https://github.com/56eli/aktuar2/pull/18) | M6 erster Schritt: stochastische Zählschicht für Spätgroßschadenzahlen mit Überdispersionsprüfung und deterministischem Vergleichsfall | [`methode/M6.R`](../methode/M6.R), [`skripte/methode_m6.R`](../skripte/methode_m6.R), [`tests/methode/test-M6.R`](../tests/methode/test-M6.R) |
| [#19](https://github.com/56eli/aktuar2/pull/19) | M4 zweiter Schritt: dünne Pretail-/Nachlaufklassen fest bündeln, Dummy-Zeilen entfernen | [`methode/M4.R`](../methode/M4.R), [`methode/README.md`](../methode/README.md) |
| [#20](https://github.com/56eli/aktuar2/pull/20) | M6: optionale `alpha`-MLE und Zellbündelung aufeinanderfolgender Anfalljahrszellen, Variantenvergleich | [`methode/M6.R`](../methode/M6.R), [`skripte/methode_m6.R`](../skripte/methode_m6.R), [`tests/methode/test-M6.R`](../tests/methode/test-M6.R) |
| [#21](https://github.com/56eli/aktuar2/pull/21) | M5: optionale getrennte Renten-Nachlauf-Sensitivität `annuity_tail = "none"` (Default bleibt paperkonform) | [`methode/M5.R`](../methode/M5.R), [`tests/methode/test-M5.R`](../tests/methode/test-M5.R) |
| [#22](https://github.com/56eli/aktuar2/pull/22) | M5: Kalibrierungs-/Diagnoseauswertung der Szenarien mit M3-Abdeckung und Ultimate-Backtesting | [`methode/M5.R`](../methode/M5.R), [`skripte/methode_m5_backtest.R`](../skripte/methode_m5_backtest.R), [`tests/methode/test-M5.R`](../tests/methode/test-M5.R) |
| [#23](https://github.com/56eli/aktuar2/pull/23) | M5: optionale Generationstafel als Sterblichkeitssensitivität über die vorhandene `age_shift`-Struktur | [`methode/M5.R`](../methode/M5.R), [`skripte/methode_m5.R`](../skripte/methode_m5.R), [`tests/methode/test-M5.R`](../tests/methode/test-M5.R) |
| [#24](https://github.com/56eli/aktuar2/pull/24) | M5: Zeitreihe über Bewertungsstichtage/Versionssätze mit Drift-Hinweis (Schwellenmarkierung, keine Signifikanzaussage) | [`methode/M5.R`](../methode/M5.R), [`skripte/methode_m5_backtest.R`](../skripte/methode_m5_backtest.R), [`tests/methode/test-M5.R`](../tests/methode/test-M5.R) |
| [#26](https://github.com/56eli/aktuar2/pull/26) | M3: Benchmark je Bestand aus eigener Ultimate-Historie kalibrieren (`ultimate_history_benchmark()`) | [`methode/M3.R`](../methode/M3.R), [`skripte/methode_m3.R`](../skripte/methode_m3.R), [`tests/methode/test-M3.R`](../tests/methode/test-M3.R) |
| [#27](https://github.com/56eli/aktuar2/pull/27) | M6: multiplikativer O/E-Bootstrap der additiven Faktoren/Residuen als explizite Alternative | [`methode/M6.R`](../methode/M6.R), [`skripte/methode_m6.R`](../skripte/methode_m6.R), [`tests/methode/test-M6.R`](../tests/methode/test-M6.R) |
| [#28](https://github.com/56eli/aktuar2/pull/28) | M6: Verteilungsabdeckung der Zählschicht mit M3 validieren, Zellen im Ist-Jahr | [`methode/M6.R`](../methode/M6.R), [`skripte/methode_m6_backtest.R`](../skripte/methode_m6_backtest.R), [`tests/methode/test-M6.R`](../tests/methode/test-M6.R) |
| [#29](https://github.com/56eli/aktuar2/pull/29) | M4: Jahr des Großwerdens aus vollständigen Jahrgängen schätzen; optionale Hülle um `prepare_data()` | [`methode/M4.R`](../methode/M4.R), [`skripte/methode_m4.R`](../skripte/methode_m4.R), [`tests/methode/test-M4.R`](../tests/methode/test-M4.R) |
| [#30](https://github.com/56eli/aktuar2/pull/30) | M1: optionale Kalenderjahr-Kohorten (`unit = "calendar_year"`) im Bootstrap | [`methode/M1b.R`](../methode/M1b.R), [`skripte/methode_m1b.R`](../skripte/methode_m1b.R), [`tests/methode/test-M1b.R`](../tests/methode/test-M1b.R) |
| [#31](https://github.com/56eli/aktuar2/pull/31) | Doku: nicht mehr vorhandene `R/*.R`-Zitate durch sicr-Paketfunktionen ersetzen | [`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md), [`bericht/bericht.md`](../bericht/bericht.md) |
| [#32](https://github.com/56eli/aktuar2/pull/32) | M1: Regeln für eine kombinierte Unsicherheitsaussage als Entscheidungsvorlage (E1–E3), keine stille Addition | [`methode/M1_Regeln.md`](../methode/M1_Regeln.md), [`methode/README.md`](../methode/README.md) |
| [#33](https://github.com/56eli/aktuar2/pull/33) | Doku: `R/*.R`-Verweise in Analysen, Befunden, Handoff und Urteilen auf sicr-Funktionen bereinigen | [`analyse/paper_abgleich.md`](../analyse/paper_abgleich.md), [`gegenpruefung/urteile.csv`](../gegenpruefung/urteile.csv), [`gegenpruefung/upstream.md`](../gegenpruefung/upstream.md) |

#### Issue-#25-Punkte 1–8 und Owner-Entscheidungen (PR #34–#42)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#34](https://github.com/56eli/aktuar2/pull/34) | Punkt 1: gemeinsamer Standardlauf M1 + M2 mit maschinenlesbaren Tabellen und CSV-Writer | [`methode/Standard.R`](../methode/Standard.R), [`skripte/methode_standard.R`](../skripte/methode_standard.R), [`tests/methode/test-Standard.R`](../tests/methode/test-Standard.R) |
| [#35](https://github.com/56eli/aktuar2/pull/35) | Punkt 2: End-to-End-Validierung mit synthetischer Wahrheit (Gamma-DGP, Permutation, Failure-Injection, Bias/Abdeckung/SBC) | [`methode/E2E.R`](../methode/E2E.R), [`skripte/methode_e2e.R`](../skripte/methode_e2e.R), [`tests/methode/test-E2E.R`](../tests/methode/test-E2E.R) |
| [#36](https://github.com/56eli/aktuar2/pull/36) | Punkt 3: M3/M5-Zeitreihe und Ultimate-Backtesting im Standardlauf maschinenlesbar | [`methode/Standard.R`](../methode/Standard.R), [`skripte/methode_standard.R`](../skripte/methode_standard.R), [`tests/methode/test-Standard.R`](../tests/methode/test-Standard.R) |
| [#37](https://github.com/56eli/aktuar2/pull/37) | Punkt 4: zentrale Eingabe-/Annahme-Prüfung und Reconciliation in Standardlauf integriert | [`methode/Validierung.R`](../methode/Validierung.R), [`skripte/methode_validierung.R`](../skripte/methode_validierung.R), [`tests/methode/test-Validierung.R`](../tests/methode/test-Validierung.R) |
| [#38](https://github.com/56eli/aktuar2/pull/38) | Punkt 5: adaptive M4-Poolschwellen mit M3-Validierung und Entscheidungsvorlage zum Alt-Schäden-Ausschluss | [`methode/M4.R`](../methode/M4.R), [`methode/M4_AltSchaeden.md`](../methode/M4_AltSchaeden.md), [`skripte/methode_m4_adaptive.R`](../skripte/methode_m4_adaptive.R), [`tests/methode/test-M4.R`](../tests/methode/test-M4.R) |
| [#39](https://github.com/56eli/aktuar2/pull/39) | Punkt 6: M5-Kalibrierungsdiagnose mit Empfehlung und Entscheidungsvorlage, Mehrjahres-Horizont | [`methode/M5.R`](../methode/M5.R), [`methode/M5_Entscheidung.md`](../methode/M5_Entscheidung.md), [`skripte/methode_m5_kalibrierung.R`](../skripte/methode_m5_kalibrierung.R), [`tests/methode/test-M5.R`](../tests/methode/test-M5.R) |
| [#40](https://github.com/56eli/aktuar2/pull/40) | Punkt 7: M6-Kalibrierungsdiagnose und synthetische NB2-/Poisson-Kalibrierung | [`methode/M6.R`](../methode/M6.R), [`methode/M6_Kalibrierung.md`](../methode/M6_Kalibrierung.md), [`skripte/methode_m6_kalibrierung.R`](../skripte/methode_m6_kalibrierung.R), [`tests/methode/test-M6.R`](../tests/methode/test-M6.R) |
| [#41](https://github.com/56eli/aktuar2/pull/41) | Punkt 8: hierarchisches/empirisches-Bayes-Pooling in M4 mit ausgewiesener Pooling-Unsicherheit | [`methode/M4.R`](../methode/M4.R), [`skripte/methode_m4_eb.R`](../skripte/methode_m4_eb.R), [`tests/methode/test-M4.R`](../tests/methode/test-M4.R) |
| [#42](https://github.com/56eli/aktuar2/pull/42) | Owner-Entscheidungen (Option A) und Realdaten-Status (zurückgestellt) in Vorlagen und Doku festhalten | [`methode/M1_Regeln.md`](../methode/M1_Regeln.md), [`methode/M4_AltSchaeden.md`](../methode/M4_AltSchaeden.md), [`methode/M5_Entscheidung.md`](../methode/M5_Entscheidung.md), [`methode/M6_Kalibrierung.md`](../methode/M6_Kalibrierung.md), [`methode/Realdaten.md`](../methode/Realdaten.md) |

#### Issue-#43-Meilensteine (PR #44–#46)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#44](https://github.com/56eli/aktuar2/pull/44) | Meilenstein 1 / Empfehlung 4: Datenanforderungs-Checkliste für künftige reale Bestände und Test ihrer Verlinkung | [`methode/Realdaten_Anforderung.md`](../methode/Realdaten_Anforderung.md), [`tests/methode/test-Realdaten-Anforderung.R`](../tests/methode/test-Realdaten-Anforderung.R) |
| [#45](https://github.com/56eli/aktuar2/pull/45) | Meilenstein 2 / Empfehlung 3: M8-Evidenzprüfung auf gemeinsame Kalenderjahr-Effekte in M1-/M3-Residuen, Ergebnis-CSVs | [`methode/M8.R`](../methode/M8.R), [`methode/M8_Evidenz.md`](../methode/M8_Evidenz.md), [`skripte/methode_m8.R`](../skripte/methode_m8.R), [`tests/methode/test-M8.R`](../tests/methode/test-M8.R) |
| [#46](https://github.com/56eli/aktuar2/pull/46) | Meilenstein 3: Both-ways-Auswertung kanonisch in R, byte-identisch zu `both_ways.csv`, früheren doppelten Auswerter entfernt | [`gegenpruefung/skripte/both_ways_auswerten.R`](../gegenpruefung/skripte/both_ways_auswerten.R), [`gegenpruefung/reproduktion.md`](../gegenpruefung/reproduktion.md), [`tests/methode/test-Reproduktion.R`](../tests/methode/test-Reproduktion.R) |

#### README und GitHub-Pages-Seite (PR #47–#48)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#47](https://github.com/56eli/aktuar2/pull/47) | README in drei Stufen (Methode, Audits und Befunde, Ergänzungen seit PR #3), vollständige Änderungsliste mit Referenzlinks, Methodenentwicklung, Link-/Anker- und Listen-Test | [`README.md`](../README.md), [`tests/methode/test-README.R`](../tests/methode/test-README.R) |
| [#48](https://github.com/56eli/aktuar2/pull/48) | Statische, selbstenthaltene GitHub-Pages-Seite mit interaktivem, vereinfachtem Rechenmodell (M1-/M5-/M6-Motive), Presets, Abgrenzung zu `sicr`/R und Tests | [`docs/index.html`](../docs/index.html), [`docs/methode.js`](../docs/methode.js), [`docs/README.md`](../docs/README.md), [`tests/methode/test-Seite.R`](../tests/methode/test-Seite.R), [`tests/site/methode.test.cjs`](../tests/site/methode.test.cjs) |

#### Pages-Live-Status, `/sicr`-Dienst und FR/Proxy-only-Kalibrierung (PR #49–#54)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#49](https://github.com/56eli/aktuar2/pull/49) | GitHub Pages live (`https://56eli.github.io/aktuar2/`, Quelle `main`/`docs`, byte-identisch ausgeliefert), Live-Formulierungen in README/Methodendoku/Seitendoku, lesbarere README und `methode/README.md`; Test erwartet PRs #3–#48 | [`README.md`](../README.md), [`docs/README.md`](../docs/README.md), [`methode/README.md`](../methode/README.md), [`tests/methode/test-README.R`](../tests/methode/test-README.R), [`tests/methode/test-Seite.R`](../tests/methode/test-Seite.R) |
| [#50](https://github.com/56eli/aktuar2/pull/50) | Geschützten `/sicr`-Dienst und getesteten CASdatasets-Realdatenstand (`freclaimset3fire9207`) integriert: drei Oberflächen, Proxy-Grenzen, Doku und Guards | [`methode/Realdaten.md`](../methode/Realdaten.md), [`README.md`](../README.md), [`docs/README.md`](../docs/README.md), [`docs/index.html`](../docs/index.html), [`tests/methode/test-README.R`](../tests/methode/test-README.R), [`tests/methode/test-Seite.R`](../tests/methode/test-Seite.R) |
| [#52](https://github.com/56eli/aktuar2/pull/52) | M3–M6 auf CASdatasets-Feuerdaten als FR/Proxy-only kalibriert: Kalibrierungshilfe, reproduzierbarer Lauf, 18 Ergebnis-CSVs mit Provenienz-Labels, `NULL`-Renten in M2/M5/Validierung, Doku und Tests | [`methode/Realdaten_Kalibrierung.R`](../methode/Realdaten_Kalibrierung.R), [`skripte/methode_kalibrierung_casdatasets.R`](../skripte/methode_kalibrierung_casdatasets.R), [`tests/methode/test-Realdaten-Kalibrierung.R`](../tests/methode/test-Realdaten-Kalibrierung.R), [`methode/Realdaten.md`](../methode/Realdaten.md), [`ergebnisse/methode_kalibrierung_casdatasets_fire_metadata.csv`](../ergebnisse/methode_kalibrierung_casdatasets_fire_metadata.csv) |
| [#53](https://github.com/56eli/aktuar2/pull/53) | README-Entwicklungsstand und PR-Trail durch #49, #50 und #52 aktualisiert: FR/Proxy-only-Kalibrierstatus statt zurückgestellter Kalibrierung, Testzahlen, Links und Testwächter | [`README.md`](../README.md), [`tests/methode/test-README.R`](../tests/methode/test-README.R), [`docs/README.md`](../docs/README.md) |
| [#54](https://github.com/56eli/aktuar2/pull/54) | Doku: aktuellen `/sicr`-Deploy-Stand beschrieben (CSV-Uploads mit trennzeichengebundenem Dezimalzeichen, CSV-Exporte inklusive R-Hinweisen, optionale browser-adaptierte Methodendiagnose M1/M1b und Backtest/Zählschicht M3/M5/M6, HTTP-Basic-Auth-Login-Bremse, Realdaten-Empfänger mit 1-GiB-Volumen und Aufbewahrung bis Löschung) | [`README.md`](../README.md), [`docs/README.md`](../docs/README.md), [`docs/index.html`](../docs/index.html), [`methode/README.md`](../methode/README.md), [`methode/Realdaten.md`](../methode/Realdaten.md), [`tests/methode/test-README.R`](../tests/methode/test-README.R), [`tests/methode/test-Seite.R`](../tests/methode/test-Seite.R) |

#### Geschwindigkeitsmessung (Issue #55/63, PR #56–#57, #59–#62, #64–#78)

| PR | Was geändert wurde | Belege im Repository |
|---|---|---|
| [#56](https://github.com/56eli/aktuar2/pull/56) | Schritt 1: reproduzierbare Komponentenzeiten und `Rprof()`-Funktionsprofil für `minimal`/`full` mit festen Seeds, Aufwärmlauf und Vorher-Werten | [`methode/Geschwindigkeit.R`](../methode/Geschwindigkeit.R), [`skripte/methode_geschwindigkeit.R`](../skripte/methode_geschwindigkeit.R), [`tests/methode/test-Geschwindigkeit.R`](../tests/methode/test-Geschwindigkeit.R), [`ergebnisse/methode_geschwindigkeit_komponenten_minimal.csv`](../ergebnisse/methode_geschwindigkeit_komponenten_minimal.csv), [`methode/README.md`](../methode/README.md) |
| [#57](https://github.com/56eli/aktuar2/pull/57) | Schritt 2: `sicr_batch()` (Setup einmal je Aufruf, exakt gekoppelte Seeds `seed - 1 + i`) für M1/M1b/M2/M4-EB/M5/M6/E2E, exakte Gleichheitstests auf `minimal`/`full`, Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M1.R`](../methode/M1.R), [`methode/M2.R`](../methode/M2.R), [`methode/M4.R`](../methode/M4.R), [`methode/M5.R`](../methode/M5.R), [`methode/M6.R`](../methode/M6.R), [`tests/methode/test-Batch.R`](../tests/methode/test-Batch.R), [`methode/README.md`](../methode/README.md) |
| [#59](https://github.com/56eli/aktuar2/pull/59) | Schritt 3: Case-Caching für `prepare_data()`/`generate_pools()` in M2/M5/M1b/Standard (schlüsselbasiert, explizit invalierbar, ohne wirksame Eingaben zu verändern), Gleichheits- und Cache-Tests, Nachher-Messung | [`methode/M2.R`](../methode/M2.R), [`methode/M5.R`](../methode/M5.R), [`methode/M1b.R`](../methode/M1b.R), [`methode/Standard.R`](../methode/Standard.R), [`tests/methode/test-Cache.R`](../tests/methode/test-Cache.R), [`methode/README.md`](../methode/README.md) |
| [#60](https://github.com/56eli/aktuar2/pull/60) | Schritt 4: `distribution_coverage()` vektorisiert (Zellsortierung, Quantile, PIT/CRPS und Gruppenaggregation matrixweise; Mid-Rank-/Intervall-Semantik unverändert), Gleichheitstest per `expect_identical` gegen die skalare Referenz, Nachher-Messung | [`methode/M3.R`](../methode/M3.R), [`tests/methode/test-M3.R`](../tests/methode/test-M3.R), [`methode/README.md`](../methode/README.md) |
| [#61](https://github.com/56eli/aktuar2/pull/61) | Schritt 5: profilgesteuerte Kernschleifen in der lokalen `sicr_batch()`-Kopie (`xl_cashflow()`, `sample_next_year()`/`get_matrix_info()`, `sample_ibnr()`), Lookup-Tabellen und RNG-exakte Gleichheitstests, Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`tests/methode/test-Kernschleifen.R`](../tests/methode/test-Kernschleifen.R), [`methode/README.md`](../methode/README.md) |
| [#62](https://github.com/56eli/aktuar2/pull/62) | Schritt 6: Profilprüfung `C-V02`/`D-V01` nach Schritt 5, Methoden-Layer-Nachbauten für `ibnr_transform2dataframe()`/`prepare_ibnr()` und `generate_annuity_payments()` ohne Namespace-Änderung, Gleichheitstests per `expect_identical`, Rückfallpfade und Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M1b.R`](../methode/M1b.R), [`methode/M2.R`](../methode/M2.R), [`methode/M4.R`](../methode/M4.R), [`methode/M6.R`](../methode/M6.R), [`tests/methode/test-Effizienz.R`](../tests/methode/test-Effizienz.R), [`methode/README.md`](../methode/README.md) |
| [#64](https://github.com/56eli/aktuar2/pull/64) | Issue #63, Schritt 1: unkomprimierte Case-Cache-Schlüssel, exakte Memoisierung erfolgreicher Validierungen und reiner Setup-Helfer (`prepare_ibnr()`, `pools2matrix()`, `generate_annuity_probabilities()`), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/Validierung.R`](../methode/Validierung.R), [`methode/M2.R`](../methode/M2.R), [`methode/M4.R`](../methode/M4.R), [`methode/M5.R`](../methode/M5.R), [`tests/methode/test-Memo.R`](../tests/methode/test-Memo.R), [`methode/README.md`](../methode/README.md) |
| [#65](https://github.com/56eli/aktuar2/pull/65) | Issue #63, Schritt 2: Bootstrap-Vorbereitung optimiert (invariante Basis einmal vorbereiten, Replikat-Setup aus wiederverwendeten Claim-Blöcken bündeln, konservativer Fallback), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/M1b.R`](../methode/M1b.R), [`methode/M2.R`](../methode/M2.R), [`tests/methode/test-Bootstrap-Vorbereitung.R`](../tests/methode/test-Bootstrap-Vorbereitung.R), [`methode/README.md`](../methode/README.md) |
| [#66](https://github.com/56eli/aktuar2/pull/66) | Issue #63, Schritt 3: gezielte `prepare_data()`/`generate_pools()`-Hotspots optimiert (`add_missing_years()` und `generate_pools()` über Integer-Schlüssel/vektorierte Masken mit Paket-Fallback, Einbindung in `M1b`/`M2`/`M5`), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M1b.R`](../methode/M1b.R), [`methode/M2.R`](../methode/M2.R), [`methode/M5.R`](../methode/M5.R), [`tests/methode/test-Hotspots.R`](../tests/methode/test-Hotspots.R), [`methode/README.md`](../methode/README.md) |
| [#67](https://github.com/56eli/aktuar2/pull/67) | Issue #63, Schritt 4: Kernschleifen in der lokalen `sicr_batch()`-Kopie weiter geschärft (`xl_cashflow()`/`inc2cum()`/`cum2inc()` über Nichtnull-Indizes und direkte Spaltendifferenz, `sample_next_year()` mit gecachtem Standard-Tailfaktor, `sample_ibnr()` mit gecachten Metadaten/Faktortabelle und vektorisierter Nullmaske, Future-Renten-Scan auf `end_of_tail` begrenzt und 7-Ebenen-Ausgabe bei `detailed_export = FALSE`), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`tests/methode/test-Kernschleifen.R`](../tests/methode/test-Kernschleifen.R), [`methode/README.md`](../methode/README.md) |
| [#68](https://github.com/56eli/aktuar2/pull/68) | Issue #63, Schritt 5: Setup-Sharing über Szenario-/Backtest-Aufrufe und aktuar3-Audit-Ergänzungen (`generate_annuity_probabilities()` vektorisiert, `generate_history_per_claim()` über Integer-Codes/`xtabs`-Attribute, Annuitätenzahlungs- und XL-Indizes-Memo über wirksame Felder, Wiederverwendung der Standard-`sicr_batch()`-Hülle, `prepare_ibnr()`-Innenschleifen nach Profil beim Paket belassen), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M1b.R`](../methode/M1b.R), [`methode/M2.R`](../methode/M2.R), [`methode/M5.R`](../methode/M5.R), [`tests/methode/test-Setup-Sharing.R`](../tests/methode/test-Setup-Sharing.R), [`methode/README.md`](../methode/README.md) |
| [#69](https://github.com/56eli/aktuar2/pull/69) | Issue #63, Schritt 6: 2D-Matrizen statt 12-/15-Ebenen-Arrays in der lokalen `sicr_batch()`-Kopie, Metadaten nur bei `detailed_export`, Future-Renten-Scan über 2D-Matrizen und `sample_ibnr()`-Scan über lineare Indizes/gecachte Leading-Maske mit unveränderter RNG-Reihenfolge, Transition-Faktor-Vorberechnung, Golden-Tests `detailed_export = TRUE/FALSE` mit/ohne IBNR/Renten, Can-fail, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`tests/methode/test-Kernschleifen.R`](../tests/methode/test-Kernschleifen.R), [`tests/methode/test-Kernschleifen-2D.R`](../tests/methode/test-Kernschleifen-2D.R), [`methode/README.md`](../methode/README.md) |
| [#70](https://github.com/56eli/aktuar2/pull/70) | Issue #63, Schritt 7: XL-Umbau in der lokalen `sicr_batch()`-Kopie (`.xl_prepare_state()` einmal je Aufruf mit geteilter Historie/Indizes/Priorität/Limit/Quote, getrennte `.xl_cashflow_internal()`-Pfade für `future`/`history`/`total` mit Trim der trailing-zero-Zukunftsspalten, exakten Dimnames inklusive NULL-Spaltennamen und einzeiligem `cum2inc()`-Zeilennamen, `.xl_cashflow_reference()`-/Paket-Fallback für Randfälle und eigene Hooks), Gleichheits-/RNG-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`tests/methode/test-XL-Umbau.R`](../tests/methode/test-XL-Umbau.R), [`methode/README.md`](../methode/README.md) |
| [#71](https://github.com/56eli/aktuar2/pull/71) | Issue #63, Schritt 8: vollständige Base-R-Neufassung der übrigen `prepare_data()`-Schritte (`sicr_reduce_data()`, `sicr_add_columns()`, `sicr_add_indexed_columns()`, `sicr_filter_large_claims()`, `sicr_add_classes()`, `sicr_attach_future_annuities()`) mit radix-Sortierung, exakten Gruppen-Cumsummen, Attribut-/Warnungs-/RNG-Erhalt, Paket-Fallback und Einbindung in `.sicr_prepare_data_clone()`/Bootstrap-Schnellpfad, Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M1b.R`](../methode/M1b.R), [`tests/methode/test-Base-R-Prepare.R`](../tests/methode/test-Base-R-Prepare.R), [`methode/README.md`](../methode/README.md) |
| [#72](https://github.com/56eli/aktuar2/pull/72) | Issue #63, Schritt 9: leichte Paket-Helfer als lokale Base-R-Schnellpfade mit Paket-Fallback (`sicr_get_additive_ibnr_model()`, `sicr_round_expected_ibnr_numbers()`, `sicr_generate_ibnr_pools()`, vektorisierte `sicr_generate_xl_indices_per_claim()`, `sicr_pools2matrix()` samt wirksamem Memo-Schlüssel ohne äußere Pool-Attribute) und Einbindung in `prepare_ibnr()`/M4/M5/M6, Gleichheits-/Randfall-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M4.R`](../methode/M4.R), [`methode/M5.R`](../methode/M5.R), [`methode/M6.R`](../methode/M6.R), [`tests/methode/test-Leichte-Helfer.R`](../tests/methode/test-Leichte-Helfer.R), [`methode/README.md`](../methode/README.md) |
| [#73](https://github.com/56eli/aktuar2/pull/73) | Issue #63, Schritt 10: Body-/Formals-Template-Cache für `sicr_batch()`-Custom-Hüllen in `.sicr_batch_cache` (exakte Schlüssel, Limit 32, Statistik/Reset, Fehler nicht gecacht), je Aufruf frische Kern-Umgebung für eigene `sim_fun`/Hooks, Gleichheits-/Randfall-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`tests/methode/test-Batch-Cache.R`](../tests/methode/test-Batch-Cache.R), [`methode/README.md`](../methode/README.md) |
| [#74](https://github.com/56eli/aktuar2/pull/74) | Issue #63, Schritt 11: lokaler `sicr_series()`-Wrapper mit Setup-Sharing über Realisationen (einmaliges `sicr()`-Setup, exakte Seeds `seed - 1 + i`, RNG-/Ausgabe-/Warnungs-/Fehler-/`conditionCall`-Parität, Paket-Fallback, JIT kurzfristig aus und wiederhergestellt), Erreichbarkeit über `M3.R`/`Simulation.R` in den Skriptpfaden, Gleichheits-/Can-fail-Tests und Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M3.R`](../methode/M3.R), [`tests/methode/test-Series.R`](../tests/methode/test-Series.R), [`methode/README.md`](../methode/README.md) |
| [#75](https://github.com/56eli/aktuar2/pull/75) | Issue #63, Schritt 12: Kernschleife `sample_next_year()`/Profilrest geschärft (gemeinsame Cache-Vorbereitung mit exakten Lookup-/Tailfaktor-Tabellen und Paket-Fallback, inline Jahresschleife der lokalen `sicr_batch()`-Kopie ohne 8-Spalten-Allokation je Jahr, `known_claims_reserve`/`known_claims_dev` und XL-/IBNR-Arrays nur bei Bedarf bzw. ohne Nullinitialisierung, unveränderte `runif()`-Reihenfolge), Gleichheits-/Randfall-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`tests/methode/test-Kernschleife-Feinschliff.R`](../tests/methode/test-Kernschleife-Feinschliff.R), [`methode/README.md`](../methode/README.md) |
| [#76](https://github.com/56eli/aktuar2/pull/76) | Issue #63, Schritt 13: Szenario-/Backtest-Kontext-Architektur (Backtest-Ansichten auf Ist-Jahre beschränkt und `detailed_export = FALSE`, `distribution_coverage()` ohne Zell-`data.frame` mit exakter `rowsum()`-Aggregation, `sicr_generate_pools()`-Zellkonstruktion mit Attribut-Guard/Paket-Fallback und exakten Zeilennamen, AST-basierte Batch-Hüllenmuster statt `deparse()`/`gsub()`), Gleichheits-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/M3.R`](../methode/M3.R), [`methode/M5.R`](../methode/M5.R), [`methode/Simulation.R`](../methode/Simulation.R), [`tests/methode/test-Kontext-Architektur.R`](../tests/methode/test-Kontext-Architektur.R), [`methode/README.md`](../methode/README.md) |
| [#77](https://github.com/56eli/aktuar2/pull/77) | Issue #63, Schritt 14: profilgetriebene Setup- und `prepare_data()`-Restpfade (identitätsbasierter Case-Key-Cache mit exakten `serialize()`-Bytes, schneller exakter `claims_data_ok()`-Pfad mit Paket-Fallback, gruppierte Cumsummen/Zerobehandlung/Identitäts-Reihenfolge in `prepare_data()`), Gleichheits-/Randfall-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M2.R`](../methode/M2.R), [`tests/methode/test-M14-Restpfade.R`](../tests/methode/test-M14-Restpfade.R), [`methode/README.md`](../methode/README.md) |
| [#78](https://github.com/56eli/aktuar2/pull/78) | Issue #63, Schritt 15: vollständiger gemeinsamer `sicr()`-Setup-Kontext für Szenario-/Stichtags-/Backtest-Schleifen (Validierung, Pools, IBNR, Annuitäten, XL und wirksame Flags als gemeinsames Kontextobjekt mit exakten Feld-Schlüsseln, Wiederbenutzung unveränderter Bausteine und Paket-/Warnungs-/Fehler-Fallback), strikte effektive Case-Cache-Schlüssel ohne erneute Serialisierung sowie schneller `sicr_generate_pools()`-Pfad für nichtlineare Tail-Formen per `tail_factor`, Bitgleichheits-/RNG-/Can-fail-Tests, Vorher-/Nachher-Messung | [`methode/Simulation.R`](../methode/Simulation.R), [`methode/M2.R`](../methode/M2.R), [`methode/M5.R`](../methode/M5.R), [`tests/methode/test-Setup-Kontext.R`](../tests/methode/test-Setup-Kontext.R), [`methode/README.md`](../methode/README.md) |

#### Gesamtbilanz der Geschwindigkeits-PRs (Issue #55/#63)

Diese Bilanz fasst den Endstand `8e50392` nach PR #78 zusammen; die deutschen
Einzelzusammenfassungen aller PRs stehen auf [Issue #58](https://github.com/56eli/aktuar2/issues/58),
die Mess- und Gleichheitsbelege auf [Issue #63](https://github.com/56eli/aktuar2/issues/63).

**Messaufbau.** R 4.6.2, `sicr` 1.1.1, Linux aarch64, Seed 12345, Standardbericht
`sicr_benchmark_lauf()` für `minimal` (n = 5, B = 5×5, Szenarien = 2, Backtest = TRUE) und
`full` (n = 2, B = 3×2, Szenarien = 2). Getrennte R-Prozesse je Messung, Aufwärmlauf, vor
jedem gemessenen Lauf geleerte Memo-, Template- und Case-Key-Caches; alternierende
Paar-Runden (ABBA-Reihenfolge). Vergleichsbasen sind `a6908f6` (Merge PR #56,
Ausgangsbasis vor den Speed-up-PRs; 3 Paare à 1 Messlauf je Seite) und `66c84d3` (Merge
PR #62, Ausgangspunkt Issue #63; 5 Paare à 2 Messläufe je Seite). Absolute Zeiten sind
host- und laufzeitabhängig; maßgeblich sind die paarweisen Prozente innerhalb derselben
Messreihe. Die ursprüngliche PR-#56-Messung nannte `minimal` 13,70 s / `full` 52,83 s; die
tagesaktuelle Neumessung derselben Basis auf diesem Host ergab 15,76 s / 58,20 s.

**Gesamtergebnis (gepaarte Standardläufe).**

| Vergleich | Datensatz | Basis-Median | Endstand-Median | Änderung Median | Paar-Median | Faktor | Paare |
|---|---|---:|---:|---:|---:|---:|---|
| gegen PR #56 (`a6908f6`) | `minimal` | 15,7597 s | 2,2296 s | **−85,9 %** | −85,9 % | **7,1×** | −85,4 / −86,5 / −85,9 % |
| gegen PR #56 (`a6908f6`) | `full` | 58,2039 s | 8,5252 s | **−85,4 %** | −85,4 % | **6,8×** | −85,7 / −85,0 / −85,4 % |
| gegen Issue #63 (`66c84d3`) | `minimal` | 6,4371 s | 2,0527 s | **−68,1 %** | −68,3 % | **3,1×** | −68,3 / −66,5 / −72,6 / −71,1 / −65,6 % |
| gegen Issue #63 (`66c84d3`) | `full` | 30,8902 s | 7,9424 s | **−74,3 %** | −73,7 % | **3,9×** | −74,7 / −73,8 / −73,7 / −72,9 / −74,2 % |

**Komponenten-Median (Sekunden).**

| Komponente | `minimal` PR #56 → Endstand | Δ | `full` PR #56 → Endstand | Δ |
|---|---:|---:|---:|---:|
| Prozess | 0,4894 → 0,1323 s | −73,0 % | 1,1665 → 0,2339 s | −80,0 % |
| Bootstrap | 2,1895 → 0,2708 s | −87,6 % | 4,9847 → 0,9038 s | −81,9 % |
| Szenarien | 4,2500 → 0,4515 s | −89,4 % | 23,6282 → 3,2103 s | −86,4 % |
| Diagnose | 0,5139 → 0,3855 s | −25,0 % | 1,0250 → 0,4133 s | −59,7 % |
| Backtest | 8,0688 → 0,9360 s | −88,4 % | 28,4603 → 3,7463 s | −86,8 % |

| Komponente | `minimal` Issue #63 → Endstand | Δ | `full` Issue #63 → Endstand | Δ |
|---|---:|---:|---:|---:|
| Prozess | 0,1689 → 0,1126 s | −33,3 % | 0,5357 → 0,2404 s | −55,1 % |
| Bootstrap | 1,2159 → 0,2656 s | −78,2 % | 3,7096 → 0,8046 s | −78,3 % |
| Szenarien | 1,9373 → 0,3791 s | −80,4 % | 12,9532 → 3,0758 s | −76,3 % |
| Diagnose | 0,4593 → 0,3391 s | −26,2 % | 1,2378 → 0,4348 s | −64,9 % |
| Backtest | 2,3940 → 0,8964 s | −62,6 % | 11,8144 → 3,3701 s | −71,5 % |

**Vergleich mit Legacy-`sicr` 1.1.1.** Direkte Gegenüberstellung der unveränderten
Paketfunktionen (`sicr::…`) mit den lokalen Endstand-Funktionen bei gleichen Eingaben und
Seeds; alle Vergleiche `identical = TRUE` und `serialize(..., version = 2L)` TRUE:

| Funktion | `minimal` Legacy → Endstand | Δ | `full` Legacy → Endstand | Δ |
|---|---:|---:|---:|---:|
| `prepare_data()` | 0,1312 → 0,0060 s | −95,4 % | 0,4248 → 0,0888 s | −79,1 % |
| `generate_pools()` | 0,0243 → 0,0053 s | −78,2 % | 0,1434 → 0,0110 s | −92,3 % |
| `sicr()` n = 5/2 | 0,1530 → 0,0400 s | −73,9 % | 0,4610 → 0,1190 s | −74,2 % |
| `sicr_series()` n = 5/2 | 0,2500 → 0,0320 s | −87,2 % | 0,6580 → 0,3500 s | −46,8 % |

**Regressionsfreiheit und Tests.** Standardbericht `minimal`/`full` ohne Zeiten sind per
`identical()` und `serialize(..., version = 2L)` sowie im `.Random.seed` bitgleich gegen
beide Basen (`66c84d3`, `a6908f6`). Die zusätzliche Mehrseed-Prüfung besteht 24/24 Fälle
(`minimal`/`full` × Seeds 12345, 5151, 20261223 × voll / `detailed_export = FALSE` / ohne
Renten / ohne IBNR; `identical`, `serialize` und RNG TRUE gegen `sicr::sicr(n = 1)`). Die
volle Suite meldet **255/255** Tests bestanden (0 fehlgeschlagen, 0 Abbruch, 0 übersprungen),
die Wächterprüfungen „Wächterprüfungen ok“ und die Node-Tests **11/11**. `sicr` 1.1.1 samt
Namespace, paperkonforme Defaults/Methodenregeln und versionierte Ergebnis-CSVs bleiben
unverändert. `Rprof()` (10 ms, Aufwärmlauf, geleerte Caches) sinkt gegenüber `66c84d3` auf
`full` von 33,00 s auf 8,38 s (−74,6 %) und auf `minimal` von 7,29 s auf 2,59 s (−64,5 %).

**Wirkung je Speed-up-PR.** Wo der Standardlauf im Hostrauschen lag, sind die belastbareren
direkten Kernschleifen-, `Rprof()`- oder Mikromessungen genannt.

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

**Einordnung.** Der Gesamtgewinn ist die Summe vieler kleiner, bitgleicher Schritte: Die
größten Anteile kommen aus Case-Caching und Setup-Sharing, den Kernschleifen- und
Base-R-`prepare_data()`-Umbauten sowie der Szenario-/Backtest-Kontext-Architektur. Mehrere
Standardlauf-Messungen lagen im Hostrauschen; die Tabelle nennt deshalb jeweils die
belastbareren direkten oder Profil-Belege. PR #78 verfehlte sein eigenes 5-%-Ziel auf `full`
mit −4,6 % Benutzer-CPU knapp, lieferte aber den gemeinsamen `sicr()`-Setup-Kontext und
18,1×/24,4× schnellere nichtlineare Pool-Tails. Alle Änderungen sind regressionslos; es gibt
keine Änderung an Defaults, Methodenregeln, `sicr` 1.1.1 oder versionierten Ergebnis-CSVs.

### Owner-Entscheidungen und offene Punkte

| Thema | Stand (2026-12-16) | Link |
|---|---|---|
| M1 E1–E3 (Ausgabeform, Quellen, Freigabe) | Option A bestätigt: getrennte Ausweisung bleibt Default, keine kombinierte Ausgabe implementiert | [`methode/M1_Regeln.md`](../methode/M1_Regeln.md) |
| M4 Alt-Schäden-Ausschluss | Option A bestätigt: paperkonformer Ausschluss bleibt Default, keine stille Änderung | [`methode/M4_AltSchaeden.md`](../methode/M4_AltSchaeden.md) |
| M5 (Tail-Form, `annuity_tail`, Sterblichkeit/Generationstafel) | Option A bestätigt: paperkonforme Defaults beibehalten | [`methode/M5_Entscheidung.md`](../methode/M5_Entscheidung.md) |
| M6 (Überdispersionsprüfung, Zellbündelung, `alpha`, Zählmethode) | Option A bestätigt: paperkonforme Defaults beibehalten | [`methode/M6_Kalibrierung.md`](../methode/M6_Kalibrierung.md) |
| Realdaten-Kalibrierung | FR/Proxy-only-Kalibrierungslauf M3–M6 auf dem öffentlichen CASdatasets-Feuerbestand abgeschlossen (PR #52; französisch, Proxy-Indizes, ohne Renten/RV, keine Rohdaten im Repo); deutsche Realkalibrierung zurückgestellt: deutsche Einzelschäden, Renten/Sterblichkeit und echte RV fehlen (Owner-Upload oder Versichererkooperation/NDA); Checkliste liegt vor | [`methode/Realdaten.md`](../methode/Realdaten.md), [`methode/Realdaten_Anforderung.md`](../methode/Realdaten_Anforderung.md) |
| M8/Punkte 9–11 (gemeinsame Kalenderjahr-Schocks, AAD/AAL, unterjährige Sichten) | ohne belastbare Evidenz bzw. Owner-Bedarf zurückgestellt; keine Default-Änderung | [`methode/M8_Evidenz.md`](../methode/M8_Evidenz.md), [`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md) |

Die [Datenanforderungs-Checkliste](../methode/Realdaten_Anforderung.md) bleibt die Vorlage für
künftige deutsche Bestände; die deutsche Realkalibrierung bleibt zurückgestellt, bis der
Owner geeignete Bestände liefert oder Versichererkooperation/NDA möglich ist. Der
FR/Proxy-only-Kalibrierungslauf M3–M6 auf dem öffentlichen CASdatasets-Feuerbestand, seine
Grenzen und die Wege nach vorn stehen in [`methode/Realdaten.md`](../methode/Realdaten.md). Die
statische GitHub-Pages-Seite liegt unter [`docs/index.html`](../docs/index.html) und ist unter
[https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/) veröffentlicht. Annahmen,
Abgrenzung zu `sicr`/R und Rechenbeispiele stehen in [`docs/README.md`](../docs/README.md);
der geschützte `/sicr`-Dienst unter
[https://tanjaki.duckdns.org/sicr/](https://tanjaki.duckdns.org/sicr/) führt dagegen die
vollständige vendored `sicr`-1.1.1-Pipeline per webR/R im Browser aus, ergänzt um
CSV-Uploads und -Exporte sowie die optionale browser-adaptierte Methodendiagnose/Backtest-
Schicht; Realdaten-Uploads laufen über einen separaten Empfänger hinter demselben Login-Gate.
