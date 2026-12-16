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
und in einem echten `sicr()`-Lauf im Browser (webR 0.6.1 / R 4.6.0) getestet:

- **Quelle und Lizenz:** CASdatasets `freclaimset3fire9207` (und unterstützt
  `freclaimset3dam9207`), 58.056 anonymisierte/randomisierte französische
  kommerzielle Feuer-/Damage-Schäden 1992–2007 mit kumulativen Jahreszahlungen
  `paid_Y15..Y0` und erwarteten Zahlungen `inc_Y15..Y0`; CASdatasets 1.2-1
  (Dutang & Charpentier), DOI `10.57745/P0KHAG`, Paketlizenz GPL (>= 2).
  Dokumentation: <https://dutangc.github.io/CASdatasets/reference/freclaimset9207.html>;
  Datei: <https://raw.githubusercontent.com/dutangc/CASdatasets/master/data/freclaimset3fire9207.rda>.
- **Abbildung auf `claims_data`:** `Claim_id` deterministisch synthetisch,
  `Origin_year` aus `OccurDate`, `Calendar_year` 1992–2007, `Cl_payment_cal` als
  Jahresinkrement aus `paid_Yj`, `Cl_reserve = inc - paid`,
  `An_payment_cal = An_reserve = 0`; Zeilen mit Nullzahlung und Nullreserve werden
  weggelassen. Konverter, Fixture und Teststand liegen im internen
  botrunner-Betriebsrepo (`services/web/tools/convert_freclaimset3.py`,
  `services/web/tests/fixtures/sicr_realdaten/`, `docs/SICR.md`). Das volle
  Konvertat hat 105.579 Zeilen (4,69 MiB) und bleibt unter dem 25-MiB-CSV-Limit der
  `/sicr`-Seite.
- **Testlauf und Proxy-Annahmen:** Der Browserlauf auf einem lokalen Server nutzte
  die realen deutschen Verbraucherpreis- (World Bank CPI) und GDV-Vertragsreihen als
  ausdrücklich benannte Proxy-Indizes bzw. Proxy-Exposure; Renten und
  Rückversicherung wurden deaktiviert und als `NULL` übergeben, weil der Bestand keine
  Renten-/Sterbedaten enthält. Parameter (u. a. `threshold = 400000` auf
  `index_year = 2007`, `first_orig_year = 1992`, `last_orig_year = 2007`, `n = 1`,
  `seed = 42`) und Messwerte (Brutto-/Netto-Best-Estimate rund 224,4 Mio. €, bekannte
  Schäden rund 201,8 Mio. €, IBNR rund 22,6 Mio. €; identischer Repeat; abweichende
  `seed = 43`- und `n = 2`-Läufe; Browser-Validierungsfehler) stehen im
  botrunner-Teststand.
- **Grenzen:** französische kommerzielle Feuerdaten statt deutscher Einzelschäden;
  keine Renten-, Sterbetafel- oder Age-Shift-Daten; keine echten
  Rückversicherungsverträge; Exposure und Indizes sind deutsche Marktproxys; die
  `methode/`-Diagnosen M3–M6 wurden auf diesem Bestand noch nicht kalibriert.

## Status

Die Kalibrierung der `methode/`-Diagnosen auf Realbeständen ist **zurückgestellt**:
Der geprüfte öffentliche CASdatasets-Bestand ist ein realer Einzelschadenbestand,
deckt aber die für deutsche Bestände, Renten/Sterblichkeit und echte
Rückversicherung nötigen Strukturen nicht ab und wurde noch nicht für
`data_origin = "real"` kalibriert. Die bestehenden Diagnosen bleiben mit
`data_origin = "example"` bzw. `"synthetic"` illustrativ; die paperkonformen
Defaults und die bestätigten Owner-Entscheidungen (Option A für M1 E1–E3,
Alt-Schäden, M5 und M6) bleiben unverändert. Auch die
[M8-Evidenzprüfung](M8_Evidenz.md) auf den Beispiel-/synthetischen Daten findet
keine belastbare gemeinsame Kalenderjahr-Wirkung; Punkte 9–11 aus Issue #25
bleiben ohne Default-Änderung zurückgestellt. Sobald passende Realdaten
vorliegen, werden dieselben Aufrufe mit `data_origin = "real"`,
`portfolio_label`, passenden `base`-Daten und mehreren Horizonten ausgeführt.

**Wege nach vorn:**

- die `methode/`-Diagnosen (M3–M6) auf dem konvertierten CASdatasets-Bestand als
  klar gekennzeichneten Public-Realdata-Test mit Proxy-Grenzen kalibrieren;
- vom Owner bereitgestellte anonymisierte Bestände (deutsche Einzelschäden
  inklusive Renten/Sterblichkeit und echter Rückversicherung), z. B. über den
  bestehenden „Realdaten hochladen“-Empfänger des `/sicr`-Dienstes;
- anonymisierte Versichererkooperation/NDA für passende deutsche Bestände;
- reale deutsche Sterbetafeln/Indizes mit real abgeleiteten Schadenbeispielen
  kombinieren; rein synthetisches Auffüllen nur ausdrücklich gekennzeichnet.

Die notwendigen Felder, Schemata, Preisbasis- und Statistikvorgaben sowie Lizenz-/
Datenschutzpunkte fasst die
[Datenanforderungs-Checkliste](Realdaten_Anforderung.md) zusammen.
