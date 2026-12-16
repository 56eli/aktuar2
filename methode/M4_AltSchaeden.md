# M4 — Alt-Schäden-Ausschluss (`Origin_year < first_orig_year`) (Entscheidungsvorlage, Owner bestätigt)

Diese Vorlage hält die Ausgangslage, Messbelege und Optionen zum Ausschluss der Alt-Schäden
(`Origin_year < first_orig_year`) aus `large_claims_list` und den IBNR-Pools fest. Sie ändert
weder Code noch Defaults: `sicr` 1.1.1 und die Hülle in [`M4.R`](M4.R) bleiben unverändert, und
der aktuelle Ausschluss wird nicht still aufgehoben. Die Optionen waren Empfehlungen von oc1; der
Owner hat am 2026-12-16 **Option (A)** bestätigt („1-4 sounds good“). Reale Bestände für eine
Kalibrierung sind zurückgestellt ([`Realdaten.md`](Realdaten.md)).

## Ausgangslage und Messung

`sicr` 1.1.1 behandelt gekürzte Historien in zwei Stufen:

1. `sicr::prepare_data()` nimmt alle Schäden in `extended_claims_data` auf und setzt für Schäden
   mit `Origin_year < first_orig_year` die `Large_since` über
   `expected_year_of_growing_large` (bzw. optional `prepare_data_growing_large()` über den in
   3.2.7 geschätzten Wert). Diese Schäden tragen zu den Pretail-/Nachlaufpools bei.
2. `sicr::generate_claims_list()` filtert auf `Origin_year >= first_orig_year`; damit fehlen die
   Alt-Schäden in den bekannten Schäden (`large_claims_list`) und in den IBNR-Pools
   (`generate_ibnr_pools()` baut auf `large_claims_list`), obwohl ihre Zahlungsmuster aus den
   Pretail-/Nachlaufpools weiterwirken.

Der bestehende Messlauf `Rscript skripte/methode_m4.R minimal 10` / `full 5` hält den Umfang in
`ergebnisse/methode_m4_history_<datensatz>.csv` fest (`first_orig_year = 1989`):

| Datensatz | Poolzeilen gesamt | Poolzeilen mit gekürzter Historie | Schäden gekürzt in Pools | Schäden gekürzt in `extended` | `Large_since` geschätzt | Alt-Schäden in `large_claims_list` |
|---|---:|---:|---:|---:|---:|---:|
| `minimal` | 171 | 40 | 4 | 4 | 4 | 0 |
| `full` | 8.510 | 1.488 | 150 | 150 | 150 | 0 |

Die Schätzung des Jahres des Großwerdens nach 3.2.7 (`estimate_year_of_growing_large()`,
`prepare_data_growing_large()`) ist vorhanden und getestet
(`tests/methode/test-M4.R`; Messung `ergebnisse/methode_m4_growing_large_*.csv`): Median-Schätzung
2 in beiden Beispielen (`minimal`: 15 volle Schäden, Mittel 4,27; `full`: 788 volle Schäden,
Mittel 2,79). Sie ändert nur die `Large_since` der gekürzten Historien, nicht die Aufnahme in
`large_claims_list`/IBNR-Pools. Die Kalibrierung auf Realbeständen, insbesondere bei jungen,
rechtszensierten Jahrgängen, ist zurückgestellt ([`Realdaten.md`](Realdaten.md)).

Der aktuelle Ausschluss ist außerdem in der Verhaltensbeschreibung von `sicr` und im
Paperabgleich (3.2.7, S. 57) als Datenaufbereitung dokumentiert; eine Änderung würde bekannte
Schäden, additive IBNR-Erwartung, Pools und damit Best Estimate und Verteilung gleichzeitig
verschieben. Er ist deshalb keine stille Default-Optimierung, sondern eine bestätigte
Owner-Entscheidung.

## Entscheidungsvorlage (Owner)

### Optionen

- **(A, empfohlen) Ausschluss als Default beibehalten und offen dokumentieren; eine spätere
  optionale Variante nur nach Owner-Wort und Validierung.**
  `generate_claims_list()` und die IBNR-Pools bleiben paperkonform auf
  `Origin_year >= first_orig_year` begrenzt; Alt-Schäden wirken wie bisher über die
  Pretail-/Nachlaufpools und die 3.2.7-Schätzung.
  *Vorteile:* keine Änderung an `sicr` 1.1.1 oder den Paper-Defaults; keine Doppelzählung der
  bereits in den Pools vertretenen Alt-Schäden; bestehende Tests, Vergleiche und Reserven bleiben
  unverändert; die 3.2.7-Schätzung ist bereits nutzbar. *Nachteile:* die Information aus
  Alt-Schäden fließt nicht direkt in bekannte Schäden/IBNR-Pools ein; eine spätere Option (B)
  bleibt nur nach Realbestand-Validierung und neuer Owner-Freigabe verfügbar.
- **(B) Alt-Schäden optional in `large_claims_list`/IBNR-Pools aufnehmen (Opt-in-Variante).**
  Eine neue optionale Hülle würde Schäden mit `Origin_year < first_orig_year` mit der nach 3.2.7
  geschätzten `Large_since` in `large_claims_list` und die IBNR-Pools aufnehmen; Default bleibt
  die paperkonforme Fassung.
  *Vorteile:* nutzt alle historischen Großschäden für Poolhöhen und additive IBNR-Erwartung;
  könnte dünne späte Pools stützen. *Nachteile:* verändert gleichzeitig bekannte Schäden, Pools,
  IBNR-Erwartung und Verteilung; Abgrenzung zum bereits in Pretail-/Nachlaufpools enthaltenen
  Beitrag (Doppelzählungsrisiko) muss fachlich geklärt werden; braucht Realbestand-Validierung mit
  M3-Abdeckung/Backtesting und zusätzliche Tests; ohne Owner-Wort nicht umsetzbar.
- **(C) Alt-Schäden auch aus den Pretail-/Nachlaufpools entfernen (strikter Schnitt).**
  Alle Schäden mit `Origin_year < first_orig_year` würden vor `prepare_data()` entfernt.
  *Vorteile:* eine einzige, einfache Grenze. *Nachteile:* verwirft die in 3.2.7 ausdrücklich
  vorgesehene Nutzung gekürzter Historien, verkleinert die ohnehin dünnen Pools weiter und
  verlässt die Paper-Grundlage; wird nicht empfohlen.

### Empfehlung und Entscheidung

Option **(A)** ist seit dem 2026-12-16 vom Owner bestätigt: keine Code- oder Default-Änderung aus
dieser Vorlage; der paperkonforme Ausschluss bleibt Default und die Entscheidung dokumentiert.
Eine Option (B) bliebe ein eigener optionaler Schritt mit Realbestand-Validierung
(3.2.7-Schätzer, M3-Abdeckung/Backtesting, Can-fail-Tests) und neuer ausdrücklicher Freigabe.
