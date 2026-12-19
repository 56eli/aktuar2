[← README](../README.md)

<a id="stufe-1-methode"></a>
## Stufe 1: Methode

### Was sicr 1.1.1 tut

Die Skowasch-Methode modelliert die Einzelschadenreservierung nicht nur mit einer
Punktschätzung, sondern als Verteilung über simulierte Schadenverläufe. Die Kette folgt dem
DAV-Ergebnisbericht und ist in [`analyse/paper_abgleich.md`](../analyse/paper_abgleich.md) Punkt
für Punkt dokumentiert:

1. **Datenaufbereitung:** Schadendaten, historische Indizes, Exposure, Rentenbestände,
   Sterbetafel/Altersverschiebung und Rückversicherungsprogramm werden validiert und in
   Dreiecke, Pools und Erwartungsmatrizen überführt.
2. **Pools und Parameter:** Je Abwicklungsjahr und Reserveklasse entstehen Schadenpools;
   Großschäden, Spätgroßschäden (IBNR) und Renten werden getrennt behandelt. Parameter wie
   Großschadenschwelle `G`, Nachlauf `M`/`T`, Ausreißergrenzen, Indexjahr und Historienfenster
   steuern die Rechnung.
3. **Simulation:** Für jede Realisation werden Schadenpfade, Pools, Spätgroßschadenzahlen,
   Renten, Rückversicherung (Quote und XL) und die Indexierung gezogen; der lineare
   Nachlauf bildet den Übergang in die Zukunft.
4. **Auswertung und Backtesting:** Aggregation zu brutto/zediert/netto, Vergleich mit
   Benchmarks und eigene Historie, Verteilungsabdeckung, Szenarien und Sensitivitäten.

`sicr` 1.1.1 setzt diese Methode im Kern paperkonform um; die Prüfung fand aber 30 belegte
Fehler (acht davon hoch) und 12 Verbesserungsmöglichkeiten (Details in
[Stufe 2](AUDITS.md#stufe-2-audits-und-befunde)). Die Quelldateien und die Vignette von `sicr` 1.1.1
(Commit `c0ad2ad`) liegen nicht in diesem Repository; Dateinamen, Vignettenverweise und
Zeilenangaben in Analysen und Tests beziehen sich auf dessen Quellcode
([`R/`](https://github.com/dskowasch/sicr/tree/c0ad2ad/R), `vignettes/`).

### Bausteine der verbesserten Methode

Alle Bausteine sind optionale Hüllen um unverändertes `sicr` 1.1.1; die Defaults und
Rückgabeverträge des Pakets bleiben paperkonform. Übersicht, Messungen und Grenzen stehen
in [`methode/README.md`](../methode/README.md), die Priorisierung in
[`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md).

| Baustein | Was er hinzufügt | Datei / Doku |
|---|---|---|
| **Korrekturen** | 30 belegte Fehler als ladbare Korrekturen `<name>_v()`; gemeinsame Fassung je Funktion, Laden über `laden.R` | [`verbesserungen/README.md`](../verbesserungen/README.md), [`verbesserungen/laden.R`](../verbesserungen/laden.R) |
| **M1** | Realisationsausgabe, Quantile/VaR/TVaR, Unterdeckungswahrscheinlichkeit, Monte-Carlo-Fehler | [`methode/M1.R`](../methode/M1.R) |
| **M1b** | äußerer Schaden-Bootstrap (optional nach Kalenderjahr-Kohorte) und Szenario-Ensemble, Komponenten getrennt ausgewiesen | [`methode/M1b.R`](../methode/M1b.R), [`methode/M1_Regeln.md`](../methode/M1_Regeln.md) |
| **M2** | Pooldiagnose (Besetzung, Zusammensetzung, Parameterstand) und Szenario-/Tornado-Hülle mit gekoppelten Seeds | [`methode/M2.R`](../methode/M2.R) |
| **M3** | Ultimate-Backtesting, Kalibrierung der Benchmark aus eigener Historie, Verteilungsabdeckung (Überdeckung, PIT, CRPS) | [`methode/M3.R`](../methode/M3.R) |
| **M4** | Poolstabilität: IBNR-/Pretail-/Nachlaufbündelung fest oder adaptiv, gekürzte Historien, Schätzung des Jahres des Großwerdens, optionales EB-Pooling mit Pooling-Unsicherheit | [`methode/M4.R`](../methode/M4.R), [`methode/M4_AltSchaeden.md`](../methode/M4_AltSchaeden.md) |
| **M5** | Nachlauf-/Sterblichkeitsszenarien, optionale getrennte Renten-Nachlauf-Sensitivität, Generationstafel, Kalibrierungsdiagnose, Zeitreihe über Bewertungsstichtage mit Drift-Hinweis | [`methode/M5.R`](../methode/M5.R), [`methode/M5_Entscheidung.md`](../methode/M5_Entscheidung.md) |
| **M6** | stochastische Zählschicht für Spätgroßschadenzahlen (Poisson/Negativ-Binomial/Bootstrap), `alpha`-MLE, Zellbündelung, M3-Validierung, Kalibrierungsdiagnose | [`methode/M6.R`](../methode/M6.R), [`methode/M6_Kalibrierung.md`](../methode/M6_Kalibrierung.md) |
| **Standardlauf** | `sicr_standard_report()` führt M1/M1b, M2 und optional M3/M5-Backtest maschinenlesbar zusammen, `sicr_standard_write()` schreibt CSVs | [`methode/Standard.R`](../methode/Standard.R) |
| **Validierung** | `sicr_validate()` prüft Jahreszuordnung, Exposure, G gegen RV-Priorität, M/T-Konsistenz, bestehende Eingabeprüfungen und Reconciliation Brutto = Zediert + Netto | [`methode/Validierung.R`](../methode/Validierung.R) |
| **E2E-Validierung** | synthetischer Gamma-DGP mit bekannter Wahrheit, Normalisierung, Permutations- und Failure-Injection-Prüfung, Bias-/Abdeckungs-/SBC-Lauf | [`methode/E2E.R`](../methode/E2E.R) |
| **M8-Evidenzprüfung** | Prüfung auf gemeinsame Kalenderjahr-Effekte in M1-/M3-Residuen; keine belastbare Evidenz auf Beispiel-/synthetischen Daten, daher keine gemeinsamen Schocks und keine Default-Änderung | [`methode/M8.R`](../methode/M8.R), [`methode/M8_Evidenz.md`](../methode/M8_Evidenz.md) |
| **Realdaten** | FR/Proxy-only-Kalibrierungslauf M3–M6 auf dem öffentlichen CASdatasets-Feuerbestand, deutsche Realkalibrierung zurückgestellt, geprüfter `/sicr`-Testdienst und Datenanforderungs-Checkliste | [`methode/Realdaten.md`](../methode/Realdaten.md), [`methode/Realdaten_Kalibrierung.R`](../methode/Realdaten_Kalibrierung.R), [`methode/Realdaten_Anforderung.md`](../methode/Realdaten_Anforderung.md) |

Owner-Entscheidungen vom 2026-12-16: M1 E1–E3, M4 Alt-Schäden, M5 und M6 sind jeweils mit
Option A bestätigt; die paperkonformen Defaults bleiben unverändert, eine kombinierte
Unsicherheitsausgabe ist nicht implementiert. Der öffentliche CASdatasets-Feuerbestand
(`freclaimset3fire9207`, 58.056 französische kommerzielle Schäden 1992–2007) wurde im
geschützten `/sicr`-Dienst konvertiert und mit deutschen CPI-/GDV-Proxy-Indizes/-Exposure
sowie deaktivierten Renten/RV getestet; für M3–M6 liegt ein reproduzierbarer
**FR/Proxy-only**-Kalibrierungslauf mit 18 kleinen Ergebnis-CSVs vor
([`methode/Realdaten.md`](../methode/Realdaten.md); Rohdaten werden nicht committet). Das ist
keine deutsche Realkalibrierung: deutsche Einzelschäden, individuelle Renten/Sterblichkeit
und echte Rückversicherung bleiben zurückgestellt, bis der Owner geeignete Bestände liefert
oder ein lizenzkompatibler Bestand vorliegt; die
[Datenanforderungs-Checkliste](../methode/Realdaten_Anforderung.md) nennt Felder, Schemata und
Vorgaben. Punkte 9–11 aus [Issue #25](https://github.com/56eli/aktuar2/issues/25) bleiben
ohne Evidenz bzw. Bedarf zurückgestellt.

### Die Methode in R nutzen

Die Korrekturen lassen sich gebündelt laden; die Methodenbausteine werden wie in
[`methode/README.md`](../methode/README.md) beschrieben geladen. `base` ist die benannte
Eingabeliste. Ihre Felder sind in [`methode/README.md`](../methode/README.md) und der
[Datenanforderungs-Checkliste](../methode/Realdaten_Anforderung.md) beschrieben; ein
vollständiges Beispiel steht in [`skripte/methode_standard.R`](../skripte/methode_standard.R).
Ein Minimalbeispiel aus der Repo-Wurzel:

```r
# Paket und Korrekturen für sicr 1.1.1 laden (kein Fork, nur laufende Korrekturen)
library(sicr)
source("verbesserungen/laden.R")
lade_korrekturen()

# Eingabe prüfen und Standardlauf M1 + M2 (optional mit M3/M5-Backtest) ausführen
source("methode/Validierung.R")
source("methode/Standard.R")
validierung <- sicr_validate(base)
bericht <- sicr_standard_report(
   base, n = 5, n_boot = 5, n_scenario = 2,
   seed = 12345, process_seed = 12345, scenario_seed = 12345
)
bericht$risk_measures
bericht$diagnostics$occupancy
```

Für die Diagnosen M3–M6 und M8 stehen eigene Skripte bereit: `skripte/methode_m3.R`,
`skripte/methode_m4.R`, `skripte/methode_m4_adaptive.R`, `skripte/methode_m4_eb.R`,
`skripte/methode_m5.R`, `skripte/methode_m5_backtest.R`,
`skripte/methode_m5_kalibrierung.R`, `skripte/methode_m6.R`,
`skripte/methode_m6_backtest.R`, `skripte/methode_m6_kalibrierung.R` und
`skripte/methode_m8.R`; der FR/Proxy-only-Kalibrierungslauf liegt in
`skripte/methode_kalibrierung_casdatasets.R` (Eingaben nicht im Repository). Die
vollständigen Befehle stehen im [Anhang](ANHANG.md#reproduzieren). Die Both-ways-Rohdaten wertet
`gegenpruefung/skripte/both_ways_auswerten.R` in reinem R aus.

### Interaktive Methodenseite (GitHub Pages)

Für eigene Eingabewerte im Browser gibt es die statische, selbstenthaltene Seite
[`docs/index.html`](../docs/index.html), erreichbar unter
[https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/). Sie rechnet eine
vereinfachte, illustrative Erwartungskette für Ultimate, Best Estimate und
Rückversicherung sowie eine geseedete Monte-Carlo-Schicht mit Mittelwert, Quantilen, VaR,
TVaR und Unterdeckungswahrscheinlichkeit für brutto, zediert und netto. Damit greift sie
die Ideen von M1 (Verteilung und Risikomaße), M5 (Renten-/Sterblichkeitsdauer) und M6
(Poisson-Schadenzahl) auf. Sie ist **kein Ersatz für `sicr` 1.1.1 oder die R-Hülle** in
diesem Repository: Dreiecke, Pools, Reserveklassen, IBNR-Modell, Backtesting, Bootstrap
und Szenario-Ensemble werden nicht nachgebildet. Annahmen, Formeln, Abgrenzung und
dokumentierte Rechenbeispiele stehen in [`docs/README.md`](../docs/README.md); die Tests
laufen mit `node --test tests/site/methode.test.cjs` und
`Rscript skripte/einzeltest.R tests/methode/test-Seite.R`.

Der geschützte Dienst [https://tanjaki.duckdns.org/sicr/](https://tanjaki.duckdns.org/sicr/)
führt dagegen die unveränderte vendored `sicr`-1.1.1-Pipeline per webR/R im Browser aus:
mit Parametern, CSV-Uploads (Semikolon bindet Dezimalkomma, Komma/Tab Dezimalpunkt;
Werte außerhalb der Dateikonvention werden abgelehnt) und CSV-Exporten für Ergebnis,
Methodendiagnose und Backtest (deutsches Excel-Format; das Ergebnis-CSV enthält auch die
R-Hinweise). Optional laufen im Browser die aus diesem Repository adaptierte
Methodendiagnose (M1/M1b: Prozessverteilung, Parameter-Bootstrap, Szenario-Ensemble und
Tornado) und der opt-in Backtest mit Zählschicht (M3/M5/M6: Abdeckung, Ultimate-Vergleich,
Überdispersionsprüfung und IBNR-Zellabdeckung) mit begrenzten Läufen; beide sind
illustrativ und nicht kalibriert, ändern keine Defaults und weisen getrennte Komponenten
ohne kombinierte Gesamtzahl aus. Realdaten-Uploads nimmt ein separater Empfänger hinter
demselben HTTP-Basic-Auth-Gate an (10 Fehlversuche je 24 h und IP, 24-h-Bann, vierter Bann
permanent; 1 GiB Gesamtvolumen, Uploads stoppen vor weniger als 1 GiB freiem Speicher,
Aufbewahrung bis zur Löschung durch den Betreiber, kein Backup); er ist kein Teil dieser
statischen Seite und nicht mit dem öffentlichen GitHub-Pages-Rechner zu verwechseln.
Der geprüfte Realdatenstand (CASdatasets `freclaimset3fire9207`, französische kommerzielle
Feuerdaten 1992–2007, Proxy-Indizes, ohne Renten/RV), der FR/Proxy-only-Kalibrierungslauf für
M3–M6 und die offenen Grenzen stehen in [`methode/Realdaten.md`](../methode/Realdaten.md).
