# Korrekturen und Verbesserungen

Die Dateien in diesem Verzeichnis sind lauffähige Einzelkorrekturen zu sicr 1.1.1
(`<ID>.R`, Funktionen `<name>_v()`) und die Verbesserungsvorschläge (`<ID>-V<nn>.R`).
Sie sind weiterhin kein gepflegter Fork; der Handoff an den Paketautor steht in
[`gegenpruefung/upstream.md`](../gegenpruefung/upstream.md).

Die Zeilenangaben in den Kommentaren beziehen sich auf die Quelldateien von sicr 1.1.1 (Commit `c0ad2ad`).

## Laden

Alle Dateien lassen sich gemeinsam in eine R-Sitzung laden:

```r
source("verbesserungen/laden.R")
lade_korrekturen()
```

Mehrere Befunde betreffen dieselbe Funktion. Ihre Korrekturen sind je Funktion in einer
gemeinsamen Fassung zusammengeführt, damit Reihenfolge oder Auswahl der Dateien keine
andere Korrektur still überschreibt:

| Funktion | Gemeinsame Fassung | Enthaltene Korrekturen |
|---|---|---|
| `aggregate_large_claims_results_v()` | `E-F01.R` | E-F01 (XL-Anteil der IBNR), E-F02 (`match()`-Zuordnung der Quote), E-F03 (leere Schadenliste) |
| `generate_small_claims_future_annuities_v()` | `D-F07.R` | D-F06 (Abbruch bei einem Anfall-/Abwicklungsjahr), D-F07 (Indexierung ab Anfalljahr) |
| `indices_ok_v()` | `E-F04.R` | E-F04 (Strukturprüfung), E-F05 (logischer Rückgabewert), E-V01 (`is.unsorted()`) |
| `compute_small_claims_v()` | `D-F02.R` | D-F02 (RV-Programm `NULL`), D-F03 (`match()`-Zuordnung der Quote) |
| `generate_pools_v()` | `A-F01.R` | A-F01 (Ausreißergrenzen vor Hochskalierung), A-F02 (Pretail-Bereich) |

Die übrigen Dateien einer Gruppe verweisen auf die gemeinsame Fassung (`E-F02.R`, `E-F03.R`,
`D-F06.R`, `E-F05.R`, `E-V01.R`, `D-F03.R`).

## Umsetzung der Empfehlungen

- **Hohe Befunde mit Reservewirkung:** D-F07, A-F01 und E-F01 sind korrigiert und durch
  `befunde/test-<ID>.R` belegt; die gemeinsamen Fassungen oben verhindern, dass eine
  Korrektur eine andere desselben Funktionsblocks überschreibt.
- **Positionszuordnung und Validierung:** B-F01, C-F03, D-F03 und E-F02 ordnen per
  `match()` bzw. Sortierung nach Jahr zu und weisen doppelte, fehlende oder lückenhafte
  Eingaben mit klaren Meldungen ab. E-F02 validiert fehlende und doppelte Anfalljahre in
  `reinsurance`; E-F07 prüft zusätzlich die Spalte `Limit` und weist AAD/AAL-Spalten ab.
- **Backtesting und Sterbealter:** F-F01 vergleicht nominal gegen nominal; D-F01 setzt bei
  bekannten Renten `q(x+1)` an.
- **Systemische Muster:** leere und einspaltige Eingaben (B-F03, D-F04, D-F05, D-F06,
  E-F03, F-F03) sowie Parameterprüfungen (B-F02, E-F04, E-F06, E-F07) sind in den
  jeweiligen Korrekturen abgedeckt. C-F05 nimmt das letzte Abwicklungsjahr N mit.
- **AAD/AAL:** Aggregate Annual Deductible und Aggregate Annual Limit sind in sicr 1.1.1
  nicht implementiert (Paper 2.6.3, S. 19). Ein RV-Datensatz mit entsprechenden Spalten
  wird von `reinsurance_ok_v()` abgewiesen, statt diese stillschweigend zu ignorieren.
  Wer AAD/AAL-Verträge abbilden muss, modelliert diese außerhalb von sicr oder nutzt die
  Originalauswertung nicht für diesen Vertragsteil.

## Anwendung von sicr 1.1.1

- **Eingabedaten prüfen:** `indices`, `exposure` und `reinsurance` nach Anfalljahr
  sortieren, auf doppelte oder fehlende Jahre und auf AAD/AAL-Spalten prüfen. Die
  Korrekturen `B-F01`, `C-F03`, `D-F02`/`D-F03`, `E-F02` und `E-F07` setzen diese Prüfung
  auch innerhalb der Funktionen um.
- **Rückversicherung:** Aggregate mit XL und Spätgroßschäden mit der gemeinsamen Fassung
  `E-F01.R` bilden; Quotenabgabe nie mit unsortierten RV-Daten auswerten (E-F02).
- **Indexierung und Renten:** Das Indexjahr fest dokumentieren; künftige Basisrenten sind
  in sicr 1.1.1 vom Indexjahr abhängig (D-F07). Die Sterbekonvention bekannter Renten
  (D-F01) gegen die Jahrgangsmethode prüfen.
- **Backtesting:** Prognose und Ist-Wert auf derselben Preisbasis vergleichen (F-F01).

## Tests

```sh
Rscript skripte/tests_ausfuehren.R
Rscript skripte/pruefe_guards.R
```

Die Befundtests in `befunde/` belegen die Fehler in der unveränderten Fassung und die
Korrekturen; die Gleichheits- und Kombinationstests in `tests/verbesserungen/` prüfen die
Verbesserungen und das gemeinsame Laden der Korrekturen.
