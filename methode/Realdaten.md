# Realdaten für die Kalibrierung (Entscheidung und Status)

Die Kalibrierungsdiagnosen aus M3, M4, M5, M6 und dem EB-Pooling sind auf den
Beispiel- und synthetischen Daten des Repositories lauffähig und dort als
illustrativ gekennzeichnet. Für eine belastbare Kalibrierung fehlen reale
Bestände/Dreiecke im für `sicr` erforderlichen Schema. Welche Felder, Schemata und
Vorgaben ein realer Bestand mitbringen muss, steht in der
[Datenanforderungs-Checkliste](Realdaten_Anforderung.md).

## Owner-Entscheidung (2026-12-16)

Owner-Antwort in der oc1-Sitzung am 2026-12-16 UTC, verbatim:

> 5 dont know where to get. either acquire them if freely available or defer

## Verfügbarkeitsprüfung (2026-12-16)

Geprüft wurden öffentlich verfügbare Abwicklungsdreiecks-Datensätze, insbesondere
die Datensätze des R-Pakets `ChainLadder` (z. B. `GenIns`/`GenInsLong`,
`AutoBI`). Sie liegen als aggregierte Dreiecke (Anfalljahr × Abwicklungsjahr)
vor und enthalten nicht die für die Kalibrierung von `sicr` und den
`methode/`-Diagnosen nötigen Strukturen:

- keine schadenebenen Zahlungs- und Reservehistorien (`claims_data` mit
  Kalenderjahren, Reserven, erwarteten Zahlungen),
- keine Rentenbestände (`pool_of_annuities`, `active_annuities`) und keine
  Sterbetafel-/Generationstafel-Daten,
- keine Exposure-, Historienindex- und Rückversicherungsstrukturen,
- keine mehreren Bewertungsstichtage/Versionssätze und Ist-Folgejahre für die
  M3-/M5-/M6-Abdeckungs- und Backtesting-Diagnosen.

Ein künstliches Ergänzen dieser Felder aus aggregierten Dreiecken wäre keine
reale Kalibrierung, sondern eine neue synthetische Konstruktion. Es wurden daher
keine Daten heruntergeladen oder ins Repository aufgenommen.

## Status

Die Kalibrierung auf Realbeständen ist **zurückgestellt**, bis der Owner
geeignete reale Bestände/Dreiecke (inklusive Renten-/Sterblichkeitsdaten,
IBNR-Zellen und Ist-Schäden der Folgejahre) liefert oder ein frei verfügbarer,
lizenzkompatibler Bestand mit dem benötigten Schema vorliegt. Die bestehenden
Diagnosen bleiben mit `data_origin = "example"` bzw. `"synthetic"` illustrativ;
die paperkonformen Defaults und die bestätigten Owner-Entscheidungen (Option A
für M1 E1–E3, Alt-Schäden, M5 und M6) bleiben unverändert. Auch die
[M8-Evidenzprüfung](M8_Evidenz.md) auf den Beispiel-/synthetischen Daten findet
keine belastbare gemeinsame Kalenderjahr-Wirkung; Punkte 9–11 aus Issue #25
bleiben ohne Default-Änderung zurückgestellt. Sobald passende
Realdaten vorliegen, werden dieselben Aufrufe mit `data_origin = "real"`,
`portfolio_label`, passenden `base`-Daten und mehreren Horizonten ausgeführt. Die
notwendigen Felder, Schemata, Preisbasis- und Statistikvorgaben sowie Lizenz-/
Datenschutzpunkte fasst die
[Datenanforderungs-Checkliste](Realdaten_Anforderung.md) zusammen.
