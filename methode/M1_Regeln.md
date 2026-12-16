# M1 — Regeln für eine kombinierte Unsicherheitsaussage (Entscheidungsvorlage, Owner bestätigt)

Diese Vorlage hält fest, unter welchen Annahmen die drei in [`M1b.R`](M1b.R) getrennt
ausgewiesenen Unsicherheitsquellen später in einer gemeinsamen Aussage zusammengeführt werden
dürfen. Sie ändert weder Code noch Defaults: `sicr_uncertainty_report()` weist Prozessverteilung,
Parameter-Bootstrap und Szenario-Ensemble weiterhin getrennt aus und liefert weder eine Spalte
noch ein Feld `total` oder `combined`. Eine kombinierte Ausgabe ist ein möglicher späterer,
ausdrücklich optionaler Zusatz; die getrennten Komponenten bleiben in jedem Fall sichtbar. Der
Owner hat am 2026-12-16 **E1 (A), E2 (A) und E3 (A)** bestätigt („1-4 sounds good“); reale
Bestände für die Kalibrierung sind zurückgestellt ([`Realdaten.md`](Realdaten.md)).

## Ausgangslage: was die Komponenten messen

| Komponente | Erzeugung | Enthält | Enthält nicht | Einordnung |
|---|---|---|---|---|
| Prozessverteilung (`process`) | `sicr_realisations()` mit festen Pools, Parametern und Modell, `n` Realisationen | Monte-Carlo-/Sampling-Streuung der Schadenprozesse bei festen Inputs; Endlichkeit von `n` | Parameterunsicherheit (Pools, Anzahlen, G/M/T, Klassen, Indexierung, Fenster), Modellunsicherheit | Verteilung bei festem Modell; Monte-Carlo-Fehler ist nur die Unschärfe dieser Simulation |
| Parameter-Bootstrap (`parameter_bootstrap`) | `sicr_bootstrap()`: äußere Ziehung historischer Schäden (`unit = "claim"` oder `"calendar_year"`), je Replikation neue Pools, bekannte Schäden, IBNR-Erwartung und `n` gekoppelte Prozessrealisationen | Streuung zwischen Bootstrap-Replikationen bei festen Inputs (Exposure, Indizes, Sterbetafel, `age_shift`, Rückversicherung) | Unsicherheit der festen Inputs, Modell-/Strukturauswahl, Kalibrierungsfehler | empirische Verteilung der Resampling-Schätzer; die Spanne ist kein Konfidenzintervall |
| Szenario-Ensemble (`scenario_ensemble`) | `sicr_scenario_grid()` über G, M, T, Reserveklassen, Historienfenster, Indexannahmen und Ausreißergrenzen, gekoppelte Realisationsseeds | konditionale Ergebnisse unter explizit gesetzten Parameter-/Modellvarianten | Wahrscheinlichkeiten oder Gewichte dieser Varianten; nicht abgedeckte Modellalternativen | deterministische Sensitivität/Tornado, keine Wahrscheinlichkeitsaussage; die Breiten sind nicht auf Realbeständen kalibriert |

Die Quellen überlappen sich begrifflich: Der Bootstrap variiert aus historischen Schäden
geschätzte Pools und Anzahlen, während das Szenario-Ensemble Parameter und Modellannahmen
(G, M, T, Reserveklassen, Indexierung, Historienfenster, Ausreißergrenzen) variiert. Sie sind
daher weder erschöpfend noch ohne Prüfung als unabhängig zu behandeln; ein einfaches Addieren
von Varianzen oder Quantilen würde Annahmen still setzen und Streuung doppelt zählen.

## Grundregeln für jede kombinierte Aussage

1. **Getrennt bleibt der Default.** Ohne ausdrückliche Option und dokumentierte Entscheidung
   werden keine Komponenten addiert, gemischt oder zu einer Zahl verdichtet. Eine spätere
   kombinierte Ausgabe ist optional, steht immer neben den Einzelkomponenten und ändert keine
   bestehenden Rückgabewerte oder Defaults.
2. **Zielgröße und Umfang benennen.** Jede kombinierte Aussage nennt die Zielgröße (z. B.
   prädiktive Verteilung künftiger Zahlungen/Reserve gegeben Daten und Modell), die ein- und
   ausgeschlossenen Quellen, die Resampling-Einheit, Gewichte, Seeds, Stichprobengrößen und den
   Kalibrierungsstand. Der Begriff „Gesamtunsicherheit“ ist ohne diesen Umfang zu vermeiden.
3. **Nur Verteilungen kombinieren, keine Risikomaße addieren.** VaR, TVaR, Quantile,
   Standardabweichungen oder Spannen einzelner Komponenten werden nie addiert oder gemittelt.
   Eine Kombination erfolgt auf Ebene der Realisationen bzw. Verteilungen und erhält die Kopplung
   zwischen den Sichten (`gross`, `ceded`, `net`) und zwischen den Quellen innerhalb einer
   Realisation.
4. **Bootstrap-Spanne und Szenario-Spanne sind keine Wahrscheinlichkeitsintervalle.** Sie werden
   nicht als Konfidenzintervall, Prognoseintervall oder „95-%-Band“ bezeichnet, solange keine
   Kalibrierung vorliegt.
5. **Szenarien nur deterministisch gewichten.** Das Szenario-Raster ist keine Zufallsstichprobe
   aus einem Modellraum. Ohne ausdrücklich begründete und kalibrierte Gewichte gehen Szenarien
   nicht als Wahrscheinlichkeitsmischung in eine gemeinsame Verteilung ein, sondern bleiben
   Sensitivitäts- bzw. Stressband neben der Verteilung.
6. **Annahmen und Seed-Kopplung offen ausweisen.** Für eine Mischung aus Prozess und
   Parameter-Bootstrap sind mindestens zu dokumentieren: der Bootstrap approximiert die
   Parameterunsicherheit mit der gewählten Resampling-Einheit; die Prozessziehung ist bedingt
   auf die Bootstrap-Parameter unabhängig vom Ziehungsmechanismus des Bootstraps; jede
   Bootstrap-Replikation erhält das empirische Bootstrap-Gewicht (bei Standard-Bootstrap gleich;
   Abweichungen nur mit Begründung); nicht erfasste Quellen bleiben ausgeschlossen. `sicr_bootstrap()` ruft
   `sicr_realisations()` in jeder Bootstrap-Replikation mit demselben `process_seed` auf
   (`methode/M1b.R:313,327`); die Prozessziehungen sind über die Replikationen gekoppelt
   (gemeinsame Zufallszahlen) und nicht je Replikation frisch gezogen. Für eine spätere Mischung
   ist daher festzulegen und zu dokumentieren, ob diese Kopplung beibehalten oder je Replikation
   ein frischer Prozessseed gezogen wird. Annahmen über Unabhängigkeit zwischen Quellen sind zu
   begründen, nicht still zu setzen.
7. **Kalibrierung vor Belastbarkeit.** Eine kombinierte Aussage bleibt als illustrativ
   gekennzeichnet, bis die Verteilung mit M3 (Intervallüberdeckung, PIT/CRPS) auf realen
   Beständen validiert und die Annahmen/Gewichte vom Owner freigegeben sind. Bis dahin ist sie
   keine Grundlage für Reserve-, Risikomargen- oder Kapitalentscheidungen.

## Entscheidungsvorlage (Owner)

Der Owner hat am 2026-12-16 für alle drei Punkte die empfohlene Option **(A)** bestätigt
(„1-4 sounds good“). Die Optionen und Begründungen bleiben zur Nachvollziehbarkeit stehen; die
getrennte Ausweisung bleibt Default, keine kombinierte Ausgabe implementiert.

### E1 — Ausgabeform

- **(A, empfohlen) Getrennt bleiben, kombinierte Ausgabe nur als späterer Opt-in-Zusatz.**
  `sicr_uncertainty_report()` bleibt unverändert; eine spätere optionale Funktion oder Flag gibt
  eine klar benannte kombinierte Verteilung zusätzlich zu den Einzelkomponenten aus.
  *Vorteil:* kein Default-Risiko, keine stille Addition, bestehende Tests und Nutzer unverändert;
  *Nachteil:* eine kombinierte Ansicht muss bewusst angefordert werden.
- **(B) Optionale kombinierte Ausgabe jetzt ergänzen, Default getrennt lassen.**
  *Vorteil:* schneller sichtbarer Nutzen für die Praxis; *Nachteil:* Regeln, Tests und
  Dokumentation müssen mitgepflegt werden, obwohl die Kalibrierung noch aussteht.
- **(C) Kombinierte Ausgabe als Default.** *Vorteil:* ein Kennwert für alle Nutzer; *Nachteil:*
  verdeckt die getrennten Quellen und widerspricht der Empfehlung, Komponenten nicht
  stillschweigend zu addieren; wird nicht empfohlen. Setzt eine Wahl in E2 (A/B) und E3 voraus
  und widerspricht E2 (C).

### E2 — Welche Quellen dürfen in eine gemeinsame Verteilung?

- **(A, empfohlen) Nur Prozess + Parameter-Bootstrap, Szenarien getrennt.**
  Die kombinierte Verteilung entsteht als geschachtelte Mischung: je Bootstrap-Replikation eine
  bedingte Prozessverteilung, gemischt mit dem dokumentierten Bootstrap-Gewicht. Das
  Szenario-Ensemble bleibt als Sensitivität/Tornado und optional als nicht-probabilistisches
  Stressband daneben.
  *Vorteil:* statistisch klar definierte Mischung aus vorhandenen Realisationen, keine
  willkürlichen Szenariogewichte; *Nachteil:* enthält weiterhin keine Modell-/Strukturauswahl
  und keine Szenariobreiten.
- **(B) Zusätzlich Szenario-Ensemble als gleichgewichtete Mischung.** *Vorteil:* eine breitere
  Spanne in einer Zahl; *Nachteil:* gleiche Gewichte über ein Konstruktionsraster sind
  willkürlich, nicht kalibriert und suggerieren eine Wahrscheinlichkeit, die die Daten nicht
  hergeben; wird ohne Kalibrierung nicht empfohlen.
- **(C) Keine gemeinsame Verteilung, dauerhaft nur getrennte Komponenten.** *Vorteil:* maximale
  Vorsicht, kein Zusatzcode; *Nachteil:* beantwortet die Frage nach dem Zusammenhang der Quellen
  nicht und lässt Nutzer die Kombination selbst und möglicherweise falsch vornehmen. Wird E2 (C)
  gewählt, entfallen E1 und E3 für eine kombinierte Ausgabe.

### E3 — Freigabe und Kalibrierung

Gilt nur, falls E1/E2 eine kombinierte Ausgabe vorsehen.

- **(A, empfohlen) Kombinierte Aussage erst nach Kalibrierung und Owner-Freigabe verbindlich.**
  Vorher höchstens illustrativ und ausdrücklich so beschriftet; verbindliche Nutzung erst nach
  M3-Abdeckung/PIT/CRPS auf Realbeständen und dokumentierten Annahmen. *Vorteil:* schützt vor
  Scheingenauigkeit; *Nachteil:* braucht reale Daten und eine Owner-Entscheidung.
- **(B) Illustrative kombinierte Ausgabe vor Kalibrierung erlauben.** *Vorteil:* früh nutzbar;
  *Nachteil:* Gefahr, dass die illustrative Zahl als belastbar gelesen wird.

## Mindestangaben einer späteren optionalen Ausgabe

Für jede kombinierte Ausgabe (E1 (A) oder (B)) muss mindestens ausgewiesen werden:
`components` (enthaltene Quellen), `target` (Zielgröße), `combination_method` (z. B. geschachtelte
Mischung), `assumptions`, `weights`, `unit`, `n`, `n_boot`, `seed`-Bereiche,
`calibration_status`/`illustrative` und die getrennten Komponenten daneben. Die kombinierten
Werte dürfen nicht in bestehende Felder der Einzelkomponenten geschrieben werden.

## Prüfregeln für eine spätere Umsetzung

- Ohne Option bleiben `total`/`combined` und alle bestehenden Rückgabewerte unverändert; die
  vorhandenen Tests in [`tests/methode/test-M1b.R`](../tests/methode/test-M1b.R) sichern das ab.
- Eine Mischung kann aus den vorhandenen `parameter_realisations` gebildet werden oder je
  Bootstrap-Replikation frische Prozessseeds ziehen; die gewählte Seed-Kopplung wird dokumentiert
  und in den Metadaten ausgewiesen. Die Sichten bleiben je Realisation gekoppelt, und der
  Mittelwert der Mischung entspricht dem gewichteten Mittel der bedingten Mittelwerte.
- Tests decken mindestens ab: Default unverändert, Opt-in-Namen und Metadaten, Gewichte,
  Vergleich der Mischungsmittel mit den Komponentenmitteln, Ausschluss der Szenarien aus der
  Wahrscheinlichkeitsmischung ohne Gewichte, keine Veränderung der Sitzungs-Zufallsseed.
- Eine Doku-Änderung ersetzt nicht die Kalibrierung; die Kalibrierung auf Realbeständen bleibt
  zurückgestellt ([`Realdaten.md`](Realdaten.md)), die übrigen offenen Fragen aus
  [`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md) bleiben bestehen.
