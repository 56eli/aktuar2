# aktuar2: Audit von sicr 1.1.1 und verbesserte Methode

**Status: ruht** (Priorität gesunken, 2026-12-18). Die Arbeit an der sicr-Geschwindigkeit läuft in
[aktuar4](https://github.com/56eli/aktuar4); wie die aktuar-Repositories zusammenhängen, steht in der
[Projektkarte](https://github.com/56eli/aktuar4/blob/main/doku/PROJEKTKARTE.md).
Abgeglichen am 2026-12-19 mit `main` `e8363ef`.

Dieses Repository prüft das R-Paket [sicr](https://github.com/dskowasch/sicr) 1.1.1 (Commit `c0ad2ad`)
gegen den DAV-Ergebnisbericht [„Stochastische Einzelschadenreservierung“ vom 04.02.2025](https://aktuar.de/content/PDF/Fachwissen/2025-02-04_DAV_SV_EB_Stochastische_Einzelschadenreservierung.pdf)
und entwickelt die Methode messbar weiter. sicr selbst bleibt unverändert; Korrekturen, Diagnosen und
die Methode M1–M6 liegen als R-Hülle in [`methode/`](methode/README.md).

## Ergebnis auf einen Blick

| | |
|---|---|
| Prüfgegenstand | sicr 1.1.1, Commit `c0ad2ad`; 83 Funktionen (77 exportiert, 6 intern) in 17 Dateien |
| Paperkonformität | 46 eigene Prüfpunkte, aus Kapitel 2 abgeleitet (der DAV-Bericht hat keinen Anhang D): 31 konform · 10 konform mit belegtem Fehler · 2 methodisch abweichend · 2 optional · 1 ohne Paperbezug · 0 fehlend |
| Befunde | 30 belegt: 0 kritisch · 8 hoch · 17 mittel · 5 niedrig |
| Wirkung (Beispieldaten) | A-F01 −2,9 bis −5,0 % Poolmasse · D-F01 +1,86 % Rentenzahlungen · D-F07 −10,6 % künftige Basisrenten · E-F01 −7,04 % zediertes XL / +2,91 % netto (Priorität 500 Tsd., n = 1) · F-F01 +5,95 % Ist-Wert im Vignettenfall |
| Verbesserungen | 12 Vorschläge: 6 messbar schneller (1,7–2,0× bis 8,2–11,4×), 2 langsamer (nur Lesbarkeit), 4 ohne Benchmark |
| Absicherung | 255 `test_that`-Blöcke mit 3421 Erwartungen, alle grün; 30/30 Befunde both-ways geprüft (Original, Korrektur, Mutant), davon 10/10 unabhängig gestichprobt; 12/12 Verbesserungsmutanten erkannt; CI mit Render-, Wächter- und Seitenprüfungen |
| Methode | M1–M6, M8-Evidenzprüfung und Validierung als optionale Hülle um sicr 1.1.1; paperkonforme Defaults, bestätigte Owner-Entscheidungen; M3–M6 auf dem öffentlichen CASdatasets-Feuerbestand als FR/Proxy-only kalibriert, deutsche Realdaten weiterhin zurückgestellt |

**→ [Vollständiger Prüfbericht](bericht/bericht.md)** ·
**[Präsentation (HTML, offline nutzbar)](artefakt/sicr_methode.html)** ·
**[Interaktiver Rechner (GitHub Pages)](https://56eli.github.io/aktuar2/)** ·
**[Befunde für den Paketautor (Handoff)](gegenpruefung/upstream.md)**


## Oberflächen

- **Öffentlicher Rechner:** [https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/)
  (GitHub Pages, Quelle [`docs/index.html`](docs/index.html)). Vereinfachtes, illustratives Modell,
  rein im Browser; kein Ersatz für sicr 1.1.1 oder die R-Hülle.
- **Geschützter Dienst:** [https://tanjaki.duckdns.org/sicr/](https://tanjaki.duckdns.org/sicr/)
  (Login beim Betreiber) führt sicr 1.1.1 per webR im Browser aus; Priorität ebenfalls gesunken.

## Weiterlesen

| Datei | Inhalt |
|---|---|
| [`doku/METHODE.md`](doku/METHODE.md) | Was sicr tut, Bausteine M1–M8, Nutzung aus R, Methodenseite |
| [`doku/AUDITS.md`](doku/AUDITS.md) | Prüfrunden, die acht hohen Befunde, Empfehlungen |
| [`doku/ERGAENZUNGEN.md`](doku/ERGAENZUNGEN.md) | Verbesserungen über die Versionen, vollständige PR-Liste seit #3, offene Punkte |
| [`doku/GESCHWINDIGKEIT.md`](doku/GESCHWINDIGKEIT.md) | Verlauf der Speed-up-PRs (aus Issue #58) |
| [`doku/ANHANG.md`](doku/ANHANG.md) | Aufbau des Repositories, Reproduktion, Hinweise |
| [`methode/M8_Evidenz.md`](methode/M8_Evidenz.md) | M8-Evidenzprüfung |
| [`methode/Realdaten_Anforderung.md`](methode/Realdaten_Anforderung.md) | Datenanforderung für reale Bestände |

Lizenz: [GPL-3](LICENSE) wie sicr.
