# Interaktive Methodenseite (GitHub Pages)

Dieses Verzeichnis enthält die statische, selbstenthaltene Seite für GitHub Pages
(`docs/index.html`, `docs/methode.js`, `docs/app.js`, `docs/style.css`). Sie ist unter
[https://56eli.github.io/aktuar2/](https://56eli.github.io/aktuar2/) veröffentlicht. Sie
macht die verbesserte Methode clientseitig mit eigenen Eingabewerten nutzbar. Dazu
kombiniert sie eine deterministische Erwartungskette für Ultimate, Best Estimate und
Rückversicherung mit einer geseedeten Monte-Carlo-Schicht, die Mittelwert, Quantile, VaR,
TVaR und Unterdeckungswahrscheinlichkeit für brutto, zediert und netto ausweist.

Die Seite benötigt kein externes Netz: keine externen Skripte, Stile, Schriften, Bilder,
CDNs oder Netzwerkaufrufe. Sie funktioniert offline und auch direkt aus dem Dateisystem
(`docs/index.html` im Browser öffnen); die Skripte werden relativ geladen.

## Abgrenzung zu sicr und R

Die Seite ist eine **vereinfachte, illustrative Umsetzung** der Methodenideen, **kein Ersatz
für `sicr` 1.1.1 oder die R-Hülle** in [`methode/`](../methode/README.md) und keine
1:1-Umsetzung der Paperkette. Insbesondere werden nicht nachgebildet:

- Dreiecke, Pools, Reserveklassen, Ausreißergrenzen und additive IBNR-Schätzung;
- Schadenhistorie, Ultimate-Backtesting, Verteilungsabdeckung oder Kalibrierung (M3);
- Parameter-Bootstrap-/Szenario-Komponenten und kombinierte Unsicherheitsaussage (M1b);
- Altersverschiebung, Generationstafel, Renten-Nachlaufvarianten oder Diskontierung (M5);
- AAD/AAL, Indexklauseln und die Aggregationskorrektur E-F01 für IBNR-Zeilen;
- reale Bestände; alle Werte sind Illustration und nicht auf Realdaten kalibriert.

Ergänzend zum öffentlichen Rechner: Der geschützte Dienst
[https://tanjaki.duckdns.org/sicr/](https://tanjaki.duckdns.org/sicr/) (HTTP Basic Auth
mit per-IP-Login-Bremse, Zugang beim Betreiber) führt die unveränderte vendored
`sicr`-1.1.1-Pipeline per webR/R im Browser aus, einschließlich Parametern, CSV-Uploads
(Trennzeichen `,`/`;`/Tab; Semikolon bindet Dezimalkomma, Komma/Tab Dezimalpunkt,
abweichende Werte werden abgelehnt; höchstens 25 MiB je Datei), CSV-Exporten für Ergebnis,
Methodendiagnose und Backtest (deutsches Excel-Format) sowie optionaler browser-adaptierter
Methodendiagnose (M1/M1b) und Backtest/Zählschicht (M3/M5/M6; illustrativ, nicht kalibriert,
keine Default-Änderung, getrennte Komponenten ohne Gesamtzahl). Realdaten-Uploads nimmt ein
separater Empfänger hinter demselben Gate an (1 GiB Gesamtvolumen, 1-GiB-Freispeichergrenze,
Aufbewahrung bis zur Löschung durch den Betreiber, kein Backup); Rechen-Eingaben und
CSV-Uploads bleiben im Browser. Er ist getrennt von dieser statischen Seite und der R-Hülle
in `methode/`. Im `/sicr`-Testdienst wurde
der öffentliche CASdatasets-Feuerbestand `freclaimset3fire9207` (französische kommerzielle
Schäden 1992–2007) mit deutschen Proxy-Indizes/-Exposure und deaktivierten Renten/RV getestet;
auf ihm liegt ein reproduzierbarer FR/Proxy-only-Kalibrierungslauf für M3–M6 vor. Grenzen,
Messwerte und Wege nach vorn stehen in
[`methode/Realdaten.md`](../methode/Realdaten.md). Diese Seite selbst nutzt weiterhin keine
Realdaten.

Die Seite greift die Ideen aus
[`analyse/empfehlungen_methode.md`](../analyse/empfehlungen_methode.md) und
[`methode/README.md`](../methode/README.md) auf: M1 (Verteilung und Risikomaße), ein
einfaches M5-Motiv (Renten-/Sterblichkeitsdauer) und ein M6-Motiv (Poisson-Schadenzahl je
Anfalljahr statt fester Anzahl). Die vollständigen R-Umsetzungen, Messungen und Grenzen
stehen in [`methode/README.md`](../methode/README.md) und im
[`bericht/bericht.md`](../bericht/bericht.md).

## Rechenmodell (Kurzfassung)

Die vollständigen Formeln und Annahmen stehen auf der Seite selbst (`docs/index.html`,
Abschnitt „Methode, Formeln und Annahmen“) und in `docs/methode.js`.

1. **Bestand/Indexierung:** `Y` Anfalljahre, mittlere Schadenhöhe
   `μ_y = μ_0 · (1 + i)^y`, Schadenzahl je Jahr fest (`round(λ)`) oder Poisson(`λ`),
   Schadenhöhe Gamma-verteilt mit Mittel `μ_y` und Form `k = 1/CV²`.
2. **Großschaden/RV:** Großschaden ab `X >= G`; Quote `q` auf brutto, XL auf den Rest
   `(1−q)X` ab Priorität `P`, gedeckelt durch Limit `L`. Die deterministische Erwartung des
   nichtlinearen XL-Anteils wird für die Gamma-Verteilung analytisch über die
   regularisierte unvollständige Gamma-Funktion `Q(k, x)` berechnet. Es gilt stets
   `brutto = zediert + netto`.
3. **Abwicklung/Nachlauf:** `M = startOfTail − 1`, `T = endOfTail`; vor `M` sinkt der offene
   Anteil je Jahr um Faktor `a`, der Rest `(1−a)^M` wird linear über `M+1 … T` verteilt und
   mit dem Tail-Faktor `t` skaliert (`t = 1` = lineare Paperfortschreibung). Ultimate-Faktor
   `1 + (t−1)(1−a)^M`.
4. **Renten/Sterblichkeit:** Anteil `rentenAnteil` als nominale Rente über höchstens `T`
   Jahre; erwartete Zahlungsdauer `D_q = Σ_{k=0}^{T−1}(1−q)^k`; je Rente wird die Zahl der
   Zahlungen als abgeschnittene geometrische Zufallsgröße mit Sterblichkeit `q` gezogen.
   Ohne Diskontierung ändert `q` den Erwartungswert der nominalen Gesamtsumme nicht, aber
   Laufzeit, zukünftige Reserve am Bewertungsstichtag und Streuung.
5. **Bewertung/Risikomaße:** Bewertung am Ende des letzten Anfalljahres; Reserve = Summe der
   zukünftigen Zahlungen je Jahrgang (Alter `Y − y`). Risikomaße aus `n` Simulationen:
   Mittelwert, Standardabweichung, MC-Standardfehler des Mittels, Typ-7-Quantile, VaR,
   TVaR als Mittel der Werte `>= VaR`, Unterdeckungswahrscheinlichkeit
   `P(Reserve > Best Estimate)`. PRNG ist Mulberry32 mit explizitem Seed; gleiche Eingaben
   und gleicher Seed ergeben exakt dieselben Ergebnisse.

## Presets und dokumentierte Rechenbeispiele

Die vier Presets der Seite sind in `docs/methode.js` definiert. Die folgenden Werte sind
gerundet (EUR auf ganze Euro, Wahrscheinlichkeiten auf vier Nachkommastellen) und werden
vom Node-Test `tests/site/methode.test.cjs` mit denselben Eingaben und Seeds reproduziert.
Die Zahlen sind Illustration des vereinfachten Modells, keine Kalibrierung.

| Preset | Eingaben (Auswahl) | Deterministisch: Ultimate / Best Estimate brutto / zediert / netto | Simulation brutto: Mittel / VaR 95 % / TVaR 95 % / Unterdeckung | Simulation netto: Mittel / VaR 95 % / TVaR 95 % |
|---|---|---:|---:|---:|
| `basis` | 10 Jahre, 40 Schäden/Jahr, μ 20.000 €, CV 1,2, G 100.000 €, a 0,25, M 16, T 50, t 1,05, i 0,02, Rente 15 %, q 0,04, Quote 20 %, P 200.000 €, L 1.000.000 €, n 2.000, Seed 12345 | 8.764.167 / 3.227.096 / 646.127 / 2.580.970 | 3.221.051 / 3.728.793 / 3.862.666 / 0,4900 | 2.576.131 / 2.980.514 / 3.087.344 |
| `xlStress` | 10 Jahre, 25 Schäden/Jahr, μ 50.000 €, CV 1,5, G 400.000 €, P 500.000 €, L 1.500.000 €, Quote 10 %, Rente 10 %, n 2.000, Seed 12345 | 13.694.010 / 4.709.541 / 493.880 / 4.215.661 | 4.720.100 / 5.829.467 / 6.151.244 / 0,4885 | 4.224.735 / 5.192.061 / 5.479.696 |
| `langlebigkeit` | 10 Jahre, 30 Schäden/Jahr, μ 25.000 €, CV 1,0, G 100.000 €, t 1,1, i 0,025, Rente 40 %, q 0,01, Quote 20 %, n 2.000, Seed 12345 | 8.410.958 / 4.433.143 / 887.303 / 3.545.840 | 4.457.796 / 5.139.237 / 5.326.399 / 0,4980 | 3.565.412 / 4.105.935 / 4.259.584 |
| `duenn` | 3 Jahre, 5 Schäden/Jahr, μ 50.000 €, CV 1,8, G 100.000 €, a 0,3, Rente 10 %, Quote 20 %, n 3.000, Seed 12345, Schadenzahl fest | 765.227 / 423.324 / 122.822 / 300.502 | 419.613 / 785.820 / 943.849 / 0,4307 | 298.267 / 503.097 / 569.616 |

Alle Presets verwenden `niveau = 0,95`, `sterblichkeit = 0,04` (außer `langlebigkeit`),
`indexierung = 0,02` (außer `langlebigkeit`) und `abwicklungsFaktor = 0,25` (außer `duenn`),
sofern in der Tabelle nicht anders genannt; die vollständigen Werte stehen in
`docs/methode.js`. `duenn` nutzt den M6-Vergleichsfall mit fester Schadenzahl
(`schadenzahlStochastisch = false`); alle anderen Presets nutzen die Poisson-Schadenzahl.

Reproduktion aus der Repo-Wurzel:

```sh
node --test tests/site/methode.test.cjs
Rscript skripte/einzeltest.R tests/methode/test-Seite.R
```

## Tests und Wartung

- `tests/site/methode.test.cjs`: Node-Tests (`node --test`) für PRNG-Determinismus,
  Gamma-/Poisson-Sampler, unvollständige Gamma-Funktion, Quantile/VaR/TVaR (inklusive
  R-Beispiel `c(10,20,30,40,50)`), Eingabeprüfung, Invarianten (`brutto = zediert + netto`,
  nichtnegative Werte, Monotonie in Tail-Faktor/Indexierung/Sterblichkeit), Reproduzierbarkeit
  mit gleichem Seed und die oben dokumentierten Preset-Zahlen.
- `tests/methode/test-Seite.R`: R-Test für Existenz, Selbstenthaltenheit (keine externen
  Ressourcen/Skripte/Netzwerkaufrufe), Doku-Verweise, Abgrenzung zu `sicr`/R und die
  dokumentierten Rechenbeispiele.
- Die CI führt beide Testarten aus (`.github/workflows/r-tests.yml`).

Die Seite ist über GitHub Pages aus dem `/docs`-Verzeichnis veröffentlicht und unter
https://56eli.github.io/aktuar2/ erreichbar.
