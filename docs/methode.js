/*
 * Vereinfachtes, clientseitiges Rechenmodell der verbesserten Methode
 * (illustrativ, keine 1:1-Umsetzung von sicr 1.1.1 oder der R-Hülle).
 *
 * Alle Funktionen sind rein deterministisch bis auf den explizit
 * übergebenen Seed. Die Datei läuft ohne Netzwerk, ohne externe Pakete
 * und sowohl im Browser (globales Objekt AktuarModell) als auch in Node
 * (module.exports) für die Tests.
 */
(function (root, factory) {
   var api = factory();
   if (typeof module === "object" && module.exports) {
      module.exports = api;
   }
   root.AktuarModell = api;
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
   "use strict";

   var QUANTILE_LEVELS = [0.5, 0.75, 0.9, 0.95, 0.99];

   var DEFAULT_PARAMS = {
      jahre: 10,
      schaedenProJahr: 40,
      mittlereSchadenhoehe: 20000,
      schadenCv: 1.2,
      grossschadenSchwelle: 100000,
      abwicklungsFaktor: 0.25,
      startOfTail: 17,
      endOfTail: 50,
      tailFaktor: 1.05,
      indexierung: 0.02,
      rentenAnteil: 0.15,
      sterblichkeit: 0.04,
      quote: 0.2,
      xlPrioritaet: 200000,
      xlLimit: 1000000,
      simulationen: 2000,
      seed: 12345,
      niveau: 0.95,
      schadenzahlStochastisch: true
   };

   function zahlWert(v, name) {
      if (typeof v === "string" && v.trim() !== "") {
         v = Number(v.replace(",", "."));
      }
      if (typeof v !== "number" || !isFinite(v)) {
         throw new Error(name + " muss eine endliche Zahl sein.");
      }
      return v;
   }

   function normiereParameter(eingabe) {
      var p = Object.assign({}, DEFAULT_PARAMS, eingabe || {});
      var jahre = zahlWert(p.jahre, "Anfalljahre");
      if (jahre < 1 || jahre !== Math.floor(jahre)) {
         throw new Error("Anfalljahre muss eine positive ganze Zahl sein.");
      }
      jahre = Number(jahre);

      var schaeden = zahlWert(p.schaedenProJahr, "Schäden pro Jahr");
      if (schaeden <= 0 || schaeden > 500) {
         throw new Error("Schäden pro Jahr muss größer 0 und höchstens 500 sein.");
      }
      var mittel = zahlWert(p.mittlereSchadenhoehe, "Mittlere Schadenhöhe");
      if (mittel <= 0) {
         throw new Error("Mittlere Schadenhöhe muss größer 0 sein.");
      }
      var cv = zahlWert(p.schadenCv, "Schadenstreuung (CV)");
      if (cv <= 0 || cv > 5) {
         throw new Error("Schadenstreuung (CV) muss größer 0 und höchstens 5 sein.");
      }
      var G = zahlWert(p.grossschadenSchwelle, "Großschadenschwelle G");
      if (G <= 0) {
         throw new Error("Großschadenschwelle G muss größer 0 sein.");
      }
      var a = zahlWert(p.abwicklungsFaktor, "Abwicklungsfaktor");
      if (a <= 0 || a > 1) {
         throw new Error("Abwicklungsfaktor muss größer 0 und höchstens 1 sein.");
      }
      var startOfTail = zahlWert(p.startOfTail, "Start des Nachlaufs");
      if (startOfTail < 2 || startOfTail !== Math.floor(startOfTail)) {
         throw new Error("Start des Nachlaufs muss eine ganze Zahl mindestens 2 sein.");
      }
      startOfTail = Number(startOfTail);
      var endOfTail = zahlWert(p.endOfTail, "Ende des Nachlaufs");
      if (endOfTail < startOfTail || endOfTail > 250 ||
          endOfTail !== Math.floor(endOfTail)) {
         throw new Error(
            "Ende des Nachlaufs muss eine ganze Zahl zwischen Start des Nachlaufs und 250 sein."
         );
      }
      endOfTail = Number(endOfTail);
      var tailFaktor = zahlWert(p.tailFaktor, "Tail-Faktor");
      if (tailFaktor <= 0 || tailFaktor > 10) {
         throw new Error("Tail-Faktor muss größer 0 und höchstens 10 sein.");
      }
      var indexierung = zahlWert(p.indexierung, "Indexierung");
      if (indexierung < -0.5 || indexierung > 0.5) {
         throw new Error("Indexierung muss zwischen -50 % und 50 % liegen.");
      }
      var rentenAnteil = zahlWert(p.rentenAnteil, "Rentenanteil");
      if (rentenAnteil < 0 || rentenAnteil > 1) {
         throw new Error("Rentenanteil muss zwischen 0 und 1 liegen.");
      }
      var sterblichkeit = zahlWert(p.sterblichkeit, "Sterblichkeit");
      if (sterblichkeit <= 0 || sterblichkeit > 1) {
         throw new Error("Sterblichkeit muss größer 0 und höchstens 1 sein.");
      }
      var quote = zahlWert(p.quote, "Quotenanteil");
      if (quote < 0 || quote > 1) {
         throw new Error("Quotenanteil muss zwischen 0 und 1 liegen.");
      }
      var xlPrioritaet = zahlWert(p.xlPrioritaet, "XL-Priorität");
      if (xlPrioritaet < 0) {
         throw new Error("XL-Priorität darf nicht negativ sein.");
      }
      var xlLimit = zahlWert(p.xlLimit, "XL-Limit");
      if (xlLimit < 0) {
         throw new Error("XL-Limit darf nicht negativ sein.");
      }
      var simulationen = zahlWert(p.simulationen, "Simulationen");
      if (simulationen < 1 || simulationen > 100000 ||
          simulationen !== Math.floor(simulationen)) {
         throw new Error("Simulationen muss eine ganze Zahl zwischen 1 und 100000 sein.");
      }
      simulationen = Number(simulationen);
      var seed = zahlWert(p.seed, "Seed");
      if (seed < 0 || seed > 4294967295 || seed !== Math.floor(seed)) {
         throw new Error("Seed muss eine ganze Zahl zwischen 0 und 4294967295 sein.");
      }
      seed = Number(seed);
      var niveau = zahlWert(p.niveau, "Niveau");
      if (niveau <= 0 || niveau >= 1) {
         throw new Error("Niveau muss zwischen 0 und 1 liegen (z. B. 0,95).");
      }

      var out = {
         jahre: jahre,
         schaedenProJahr: schaeden,
         mittlereSchadenhoehe: mittel,
         schadenCv: cv,
         grossschadenSchwelle: G,
         abwicklungsFaktor: a,
         startOfTail: startOfTail,
         endOfTail: endOfTail,
         tailFaktor: tailFaktor,
         indexierung: indexierung,
         rentenAnteil: rentenAnteil,
         sterblichkeit: sterblichkeit,
         quote: quote,
         xlPrioritaet: xlPrioritaet,
         xlLimit: xlLimit,
         simulationen: simulationen,
         seed: seed,
         niveau: niveau,
         schadenzahlStochastisch: Boolean(p.schadenzahlStochastisch)
      };
      out.hinweise = [];
      if (out.xlLimit > 0 && out.grossschadenSchwelle > out.xlPrioritaet) {
         out.hinweise.push(
            "Großschadenschwelle G liegt über der XL-Priorität: Schäden zwischen Priorität und G erhalten in diesem vereinfachten Modell kein XL (Prüfhinweis analog sicr_validate())."
         );
      }
      return out;
   }

   function leiteAb(p) {
      var M = p.startOfTail - 1;
      var T = p.endOfTail;
      var r = Math.pow(1 - p.abwicklungsFaktor, M);
      var tailLoading = 1 + (p.tailFaktor - 1) * r;
      var q = p.sterblichkeit;
      var s = 1 - q;
      function annuityFutureYears(alter) {
         if (alter >= T) return 0;
         if (q >= 1) return alter === 0 ? 1 : 0;
         // Summe_{k=alter}^{T-1} (1-q)^k, numerisch stabil für kleines q.
         var rest = -Math.expm1((T - alter) * Math.log1p(-q)) / q;
         return Math.pow(s, alter) * rest;
      }
      var Dq = annuityFutureYears(0);
      function futureWeight(alter) {
         if (alter >= T) return 0;
         if (alter <= M) {
            return Math.pow(1 - p.abwicklungsFaktor, alter) +
               (p.tailFaktor - 1) * r;
         }
         return p.tailFaktor * r * (T - alter) / (T - M);
      }
      return {
         M: M,
         T: T,
         tailJahre: T - M,
         r: r,
         tailLoading: tailLoading,
         shape: 1 / (p.schadenCv * p.schadenCv),
         Dq: Dq,
         annuityFutureYears: annuityFutureYears,
         futureWeight: futureWeight
      };
   }

   // Regularisierte obere unvollständige Gamma-Funktion Q(a, x).
   // Wird nur für die deterministische Erwartung des nichtlinearen XL-Anteils
   // bei Gamma-verteilter Schadenhöhe gebraucht.
   function gammaQ(a, x) {
      if (x <= 0) return 1;
      if (a <= 0) return 0;
      if (x < a + 1) {
         var ap = a;
         var sum = 1 / a;
         var del = sum;
         for (var n = 1; n <= 2000; n++) {
            ap += 1;
            del *= x / ap;
            sum += del;
            if (Math.abs(del) < Math.abs(sum) * 1e-15) break;
         }
         var pSerie = sum * Math.exp(-x + a * Math.log(x) - lgamma(a));
         return Math.max(0, Math.min(1, 1 - pSerie));
      }
      var tiny = 1e-300;
      var b = x + 1 - a;
      var c = 1 / tiny;
      var d = 1 / b;
      var h = d;
      for (var i = 1; i <= 2000; i++) {
         var an = -i * (i - a);
         b += 2;
         d = an * d + b;
         if (Math.abs(d) < tiny) d = tiny;
         c = b + an / c;
         if (Math.abs(c) < tiny) c = tiny;
         d = 1 / d;
         var del2 = d * c;
         h *= del2;
         if (Math.abs(del2 - 1) < 1e-15) break;
      }
      var q = Math.exp(-x + a * Math.log(x) - lgamma(a)) * h;
      return Math.max(0, Math.min(1, q));
   }

   // Erwarteter XL-Anteil je Schaden bei Gamma-Schadenhöhe mit Mittelwert
   // mittel und Form shape. Quote wirkt zuerst auf brutto, XL auf den
   // verbleibenden Anteil (1 - quote) * X ab Priorität P, gedeckelt durch L
   // und nur für Großschäden X >= G.
   function erwarteterXl(mittel, shape, p) {
      if (p.xlLimit <= 0 || mittel <= 0) return 0;
      var rest = 1 - p.quote;
      if (rest <= 0) return 0;
      var teiler = mittel / shape;
      var A = Math.max(p.grossschadenSchwelle, p.xlPrioritaet / rest);
      var B = Math.max(A, (p.xlPrioritaet + p.xlLimit) / rest);
      var qA = gammaQ(shape, A / teiler);
      var qB = gammaQ(shape, B / teiler);
      var qA1 = gammaQ(shape + 1, A / teiler);
      var qB1 = gammaQ(shape + 1, B / teiler);
      var ersteMoment = mittel * (qA1 - qB1);
      var erwartung = rest * ersteMoment - p.xlPrioritaet * (qA - qB) +
         p.xlLimit * qB;
      return Math.max(0, erwartung);
   }

   function cededShareErwartet(mittelUult, shape, p) {
      if (mittelUult <= 0) return 0;
      var xl = erwarteterXl(mittelUult, shape, p);
      var anteil = p.quote + xl / mittelUult;
      return Math.max(0, Math.min(1, anteil));
   }

   // Deterministische Erwartungskette: Punktschätzer je Anfalljahr.
   function deterministisch(eingabe) {
      var p = normiereParameter(eingabe);
      var d = leiteAb(p);
      var zeilen = [];
      var summe = { ultimate: 0, reserveBrutto: 0, reserveZediert: 0, reserveNetto: 0, schaeden: 0 };
      for (var y = 0; y < p.jahre; y++) {
         var alter = p.jahre - y; // Bewertung am Ende des letzten Anfalljahres
         var mu = p.mittlereSchadenhoehe * Math.pow(1 + p.indexierung, y);
         var erwarteteSchaeden = p.schadenzahlStochastisch ?
            p.schaedenProJahr : Math.max(0, Math.round(p.schaedenProJahr));
         var ultimate = erwarteteSchaeden * mu * d.tailLoading;
         var futureYears = d.annuityFutureYears(alter);
         var grossFaktor = (1 - p.rentenAnteil) * d.futureWeight(alter) +
            p.rentenAnteil * d.tailLoading * (futureYears / d.Dq);
         var reserveBrutto = erwarteteSchaeden * mu * grossFaktor;
         var share = cededShareErwartet(mu * d.tailLoading, d.shape, p);
         var reserveZediert = reserveBrutto * share;
         var reserveNetto = reserveBrutto - reserveZediert;
         var bezahlt = ultimate - reserveBrutto;
         zeilen.push({
            anfalljahr: y + 1,
            alter: alter,
            erwarteteSchaeden: erwarteteSchaeden,
            mittlereSchadenhoehe: mu,
            ultimate: ultimate,
            bezahlt: bezahlt,
            reserveBrutto: reserveBrutto,
            reserveZediert: reserveZediert,
            reserveNetto: reserveNetto,
            cededShare: share
         });
         summe.schaeden += erwarteteSchaeden;
         summe.ultimate += ultimate;
         summe.reserveBrutto += reserveBrutto;
         summe.reserveZediert += reserveZediert;
         summe.reserveNetto += reserveNetto;
      }
      return {
         parameter: p,
         abgeleitet: d,
         zeilen: zeilen,
         summe: summe
      };
   }

   // Deterministische Sensitivitätsvarianten der Erwartungskette.
   function sensitivitaet(eingabe) {
      var p = normiereParameter(eingabe);
      var varianten = [
         { name: "Basis", params: {} },
         { name: "ohne Indexierung", params: { indexierung: 0 } },
         { name: "ohne Tail-Faktor (t = 1)", params: { tailFaktor: 1 } },
         { name: "ohne Renten", params: { rentenAnteil: 0 } },
         { name: "ohne Rückversicherung", params: { quote: 0, xlLimit: 0 } },
         { name: "Sterblichkeit × 2", params: { sterblichkeit: Math.min(1, p.sterblichkeit * 2) } }
      ];
      return varianten.map(function (v) {
         var q = Object.assign({}, p, v.params);
         var r = deterministisch(q);
         return {
            name: v.name,
            reserveBrutto: r.summe.reserveBrutto,
            reserveZediert: r.summe.reserveZediert,
            reserveNetto: r.summe.reserveNetto,
            abweichungBrutto: null
         };
      }).map(function (v, i, arr) {
         v.abweichungBrutto = arr[0].reserveBrutto > 0 ?
            (v.reserveBrutto - arr[0].reserveBrutto) / arr[0].reserveBrutto : 0;
         return v;
      });
   }

   // --- Zufallszahlengenerator: Mulberry32 mit explizitem Zustand ---
   function erzeugeRng(seed) {
      var state = (Number(seed) >>> 0);
      function uniform() {
         state = (state + 0x6D2B79F5) >>> 0;
         var t = state;
         t = Math.imul(t ^ (t >>> 15), t | 1);
         t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
         return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
      }
      return { uniform: uniform };
   }

   var LANCZOS = [
      0.99999999999980993, 676.5203681218851, -1259.1392167224028,
      771.32342877765313, -176.61502916214059, 12.507343278686905,
      -0.13857109526572012, 9.9843695780195716e-6, 1.5056327351493116e-7
   ];
   function lgamma(x) {
      if (x < 0.5) {
         return Math.log(Math.PI / Math.sin(Math.PI * x)) - lgamma(1 - x);
      }
      x -= 1;
      var a = LANCZOS[0];
      var t = x + 7.5;
      for (var i = 1; i < LANCZOS.length; i++) a += LANCZOS[i] / (x + i);
      return 0.5 * Math.log(2 * Math.PI) + (x + 0.5) * Math.log(t) - t + Math.log(a);
   }

   function normal(rng) {
      var u1 = rng.uniform();
      while (u1 <= 0) u1 = rng.uniform();
      var u2 = rng.uniform();
      return Math.sqrt(-2 * Math.log(u1)) * Math.cos(2 * Math.PI * u2);
   }

   // Gamma mit Form shape und Skala 1 (Mittelwert shape).
   function gammaForm(rng, shape) {
      if (shape < 1) {
         var u = rng.uniform();
         if (u <= 0) u = 1e-300;
         return gammaForm(rng, shape + 1) * Math.pow(u, 1 / shape);
      }
      var d = shape - 1 / 3;
      var c = 1 / Math.sqrt(9 * d);
      while (true) {
         var x, v;
         do {
            x = normal(rng);
            v = 1 + c * x;
         } while (v <= 0);
         v = v * v * v;
         var w = rng.uniform();
         if (w < 1 - 0.0331 * x * x * x * x) return d * v;
         if (Math.log(w) < 0.5 * x * x + d * (1 - v + Math.log(v))) return d * v;
      }
   }

   // Gamma mit Mittelwert 1 (Form shape, Skala 1/shape).
   function gammaEinheit(rng, shape) {
      return gammaForm(rng, shape) / shape;
   }

   function poisson(rng, lambda) {
      if (lambda <= 0) return 0;
      if (lambda < 30) {
         var L = Math.exp(-lambda);
         var k = 0;
         var p = 1;
         do {
            k++;
            p *= rng.uniform();
         } while (p > L);
         return k - 1;
      }
      var slam = Math.sqrt(lambda);
      var loglam = Math.log(lambda);
      var b = 0.931 + 2.53 * slam;
      var a = -0.059 + 0.02483 * b;
      var invalpha = 1.1239 + 1.1328 / (b - 3.4);
      var vr = 0.9277 - 3.6224 / (b - 2);
      while (true) {
         var u = rng.uniform() - 0.5;
         var v = rng.uniform();
         var us = 0.5 - Math.abs(u);
         var kk = Math.floor((2 * a / us + b) * u + lambda + 0.43);
         if (us >= 0.07 && v <= vr) return Math.max(0, kk);
         if (kk < 0 || (us < 0.013 && v > us)) continue;
         var vv = v <= 0 ? 1e-300 : v;
         if (Math.log(vv) + Math.log(invalpha) -
             Math.log(a / (us * us) + b) <=
             -lambda + kk * loglam - lgamma(kk + 1)) {
            return kk;
         }
      }
   }

   function geometrischAbgeschnitten(rng, q, T) {
      if (q >= 1) return 1;
      var s = 1 - q;
      var u = rng.uniform();
      if (u <= 0) return 1;
      var n = 1 + Math.floor(Math.log(1 - u) / Math.log(s));
      if (!isFinite(n) || n < 1) n = 1;
      return Math.min(T, n);
   }

   function quantilWert(sortiert, p) {
      if (!sortiert.length) return NaN;
      if (p <= 0) return sortiert[0];
      if (p >= 1) return sortiert[sortiert.length - 1];
      var h = (sortiert.length - 1) * p;
      var lo = Math.floor(h);
      var hi = Math.ceil(h);
      if (lo === hi) return sortiert[lo];
      return sortiert[lo] + (h - lo) * (sortiert[hi] - sortiert[lo]);
   }

   function risikomasse(werte, niveau, referenz) {
      if (!werte || werte.length === 0) {
         throw new Error("risikomasse braucht mindestens einen Wert.");
      }
      var n = werte.length;
      var sortiert = werte.slice().sort(function (a, b) { return a - b; });
      var summe = 0;
      for (var i = 0; i < n; i++) summe += sortiert[i];
      var mittel = summe / n;
      var varianz = 0;
      if (n > 1) {
         for (var j = 0; j < n; j++) {
            var diff = sortiert[j] - mittel;
            varianz += diff * diff;
         }
         varianz /= (n - 1);
      }
      var sd = Math.sqrt(varianz);
      var lvl = niveau === undefined ? 0.95 : niveau;
      var q = quantilWert(sortiert, lvl);
      var tail = sortiert.filter(function (v) { return v >= q; });
      var tvar = tail.length ? tail.reduce(function (a, b) { return a + b; }, 0) / tail.length : q;
      var ref = (referenz === undefined || referenz === null || !isFinite(referenz)) ? mittel : referenz;
      var ueber = 0;
      for (var k = 0; k < n; k++) if (sortiert[k] > ref) ueber++;
      var levels = QUANTILE_LEVELS.slice();
      if (levels.indexOf(lvl) < 0) levels.push(lvl);
      levels.sort(function (a, b) { return a - b; });
      var quantile = levels.map(function (lv) {
         return { level: lv, value: quantilWert(sortiert, lv) };
      });
      return {
         n: n,
         level: lvl,
         mean: mittel,
         sd: sd,
         mcSeMean: sd / Math.sqrt(n),
         var: q,
         tvar: tvar,
         quantiles: quantile,
         reference: ref,
         underfundingProbability: ueber / n
      };
   }

   // Prozessverteilung der zukünftigen Reserve (Bewertung am Ende des letzten Anfalljahres).
   function simuliere(eingabe) {
      var p = normiereParameter(eingabe);
      var d = leiteAb(p);
      var rng = erzeugeRng(p.seed);
      var gross = new Array(p.simulationen);
      var ceded = new Array(p.simulationen);
      var net = new Array(p.simulationen);
      var alters = [];
      for (var y = 0; y < p.jahre; y++) alters.push(p.jahre - y);
      var mus = [];
      var futureWeights = [];
      var futureYears = [];
      for (var yy = 0; yy < p.jahre; yy++) {
         mus.push(p.mittlereSchadenhoehe * Math.pow(1 + p.indexierung, yy));
         futureWeights.push(d.futureWeight(alters[yy]));
         futureYears.push(d.annuityFutureYears(alters[yy]));
      }
      var fixeAnzahl = Math.max(0, Math.round(p.schaedenProJahr));
      for (var s = 0; s < p.simulationen; s++) {
         var gSum = 0;
         var cSum = 0;
         var nSum = 0;
         for (var j = 0; j < p.jahre; j++) {
            var anzahl = p.schadenzahlStochastisch ?
               poisson(rng, p.schaedenProJahr) : fixeAnzahl;
            var alter = alters[j];
            if (anzahl === 0) continue;
            var mu = mus[j];
            var fw = futureWeights[j];
            var fy = futureYears[j];
            var annualFaktor = p.rentenAnteil > 0 && alter < d.T && d.Dq > 0 ?
               p.rentenAnteil * d.tailLoading / d.Dq : 0;
            for (var c = 0; c < anzahl; c++) {
               var Gdraw = gammaEinheit(rng, d.shape);
               var Ubase = mu * Gdraw;
               var Uult = Ubase * d.tailLoading;
               var xl = 0;
               if (p.xlLimit > 0 && Uult >= p.grossschadenSchwelle) {
                  xl = Math.min(p.xlLimit, Math.max(0, (1 - p.quote) * Uult - p.xlPrioritaet));
               }
               var cededShare = Uult > 0 ? Math.min(1, p.quote + xl / Uult) : 0;
               var nonAnnuity = (1 - p.rentenAnteil) * Ubase * fw;
               var annuity = 0;
               if (annualFaktor > 0 && fy > 0) {
                  var Npay = geometrischAbgeschnitten(rng, p.sterblichkeit, d.T);
                  var futureN = Math.max(0, Math.min(Npay, d.T) - alter);
                  annuity = Ubase * annualFaktor * futureN;
               }
               var reserve = nonAnnuity + annuity;
               gSum += reserve;
               cSum += cededShare * reserve;
               nSum += (1 - cededShare) * reserve;
            }
         }
         gross[s] = gSum;
         ceded[s] = cSum;
         net[s] = nSum;
      }
      return { parameter: p, abgeleitet: d, gross: gross, ceded: ceded, net: net };
   }

   function rechne(eingabe) {
      var p = normiereParameter(eingabe);
      var det = deterministisch(p);
      var sim = simuliere(p);
      var referenz = {
         gross: det.summe.reserveBrutto,
         ceded: det.summe.reserveZediert,
         net: det.summe.reserveNetto
      };
      var risiko = {
         gross: risikomasse(sim.gross, p.niveau, referenz.gross),
         ceded: risikomasse(sim.ceded, p.niveau, referenz.ceded),
         net: risikomasse(sim.net, p.niveau, referenz.net)
      };
      return {
         parameter: p,
         abgeleitet: det.abgeleitet,
         deterministisch: det,
         simulation: {
            n: p.simulationen,
            seed: p.seed,
            level: p.niveau,
            referenz: referenz,
            risiko: risiko
         },
         sensitivitaet: sensitivitaet(p)
      };
   }

   var PRESETS = {
      basis: {
         name: "Basisbeispiel (illustrativ)",
         beschreibung: "Mittlerer Bestand, 10 Anfalljahre, Quote 20 %, XL ab 200 Tsd. (Limit 1 Mio.), 2.000 Simulationen, Seed 12345.",
         params: {
            jahre: 10, schaedenProJahr: 40, mittlereSchadenhoehe: 20000,
            schadenCv: 1.2, grossschadenSchwelle: 100000,
            abwicklungsFaktor: 0.25, startOfTail: 17, endOfTail: 50,
            tailFaktor: 1.05, indexierung: 0.02, rentenAnteil: 0.15,
            sterblichkeit: 0.04, quote: 0.2, xlPrioritaet: 200000,
            xlLimit: 1000000, simulationen: 2000, seed: 12345,
            niveau: 0.95, schadenzahlStochastisch: true
         }
      },
      xlStress: {
         name: "XL-Stress (Priorität 500 Tsd.)",
         beschreibung: "Höhere Schadenhöhe und XL-Priorität 500 Tsd.; zeigt die nichtlineare Wirkung von Schwelle G und XL auf zedierte/netto Reserve.",
         params: {
            jahre: 10, schaedenProJahr: 25, mittlereSchadenhoehe: 50000,
            schadenCv: 1.5, grossschadenSchwelle: 400000,
            abwicklungsFaktor: 0.25, startOfTail: 17, endOfTail: 50,
            tailFaktor: 1.05, indexierung: 0.02, rentenAnteil: 0.1,
            sterblichkeit: 0.04, quote: 0.1, xlPrioritaet: 500000,
            xlLimit: 1500000, simulationen: 2000, seed: 12345,
            niveau: 0.95, schadenzahlStochastisch: true
         }
      },
      langlebigkeit: {
         name: "Renten und Langlebigkeit",
         beschreibung: "Hoher Rentenanteil und niedrige Sterblichkeit; längere Auszahlungsdauer erhöht die zukünftige Reserve und ihre Streuung.",
         params: {
            jahre: 10, schaedenProJahr: 30, mittlereSchadenhoehe: 25000,
            schadenCv: 1.0, grossschadenSchwelle: 100000,
            abwicklungsFaktor: 0.25, startOfTail: 17, endOfTail: 50,
            tailFaktor: 1.1, indexierung: 0.025, rentenAnteil: 0.4,
            sterblichkeit: 0.01, quote: 0.2, xlPrioritaet: 200000,
            xlLimit: 1000000, simulationen: 2000, seed: 12345,
            niveau: 0.95, schadenzahlStochastisch: true
         }
      },
      duenn: {
         name: "Dünner Bestand (hohe Volatilität)",
         beschreibung: "Wenige Anfalljahre und Schäden, hohe Schadenstreuung und feste Schadenzahl (M6-Vergleichsfall ohne Poisson-Zählrisiko).",
         params: {
            jahre: 3, schaedenProJahr: 5, mittlereSchadenhoehe: 50000,
            schadenCv: 1.8, grossschadenSchwelle: 100000,
            abwicklungsFaktor: 0.3, startOfTail: 17, endOfTail: 50,
            tailFaktor: 1.05, indexierung: 0.02, rentenAnteil: 0.1,
            sterblichkeit: 0.04, quote: 0.2, xlPrioritaet: 200000,
            xlLimit: 1000000, simulationen: 3000, seed: 12345,
            niveau: 0.95, schadenzahlStochastisch: false
         }
      }
   };

   return {
      DEFAULT_PARAMS: DEFAULT_PARAMS,
      QUANTILE_LEVELS: QUANTILE_LEVELS,
      PRESETS: PRESETS,
      normiereParameter: normiereParameter,
      leiteAb: leiteAb,
      deterministisch: deterministisch,
      sensitivitaet: sensitivitaet,
      erzeugeRng: erzeugeRng,
      gammaEinheit: gammaEinheit,
      poisson: poisson,
      gammaQ: gammaQ,
      erwarteterXl: erwarteterXl,
      quantilWert: quantilWert,
      risikomasse: risikomasse,
      simuliere: simuliere,
      rechne: rechne
   };
});
