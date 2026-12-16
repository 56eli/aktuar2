"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const M = require("../../docs/methode.js");

function nahe(a, b, tol, msg) {
   const diff = Math.abs(a - b);
   assert.ok(diff <= tol, (msg || "Wert") + ": " + a + " vs " + b + " (Abweichung " + diff + " > " + tol + ")");
}

test("PRNG: deterministisch, seedabhängig und in [0,1)", () => {
   const a = M.erzeugeRng(12345);
   const b = M.erzeugeRng(12345);
   const c = M.erzeugeRng(12346);
   let verschieden = false;
   for (let i = 0; i < 100; i++) {
      const x = a.uniform();
      const y = b.uniform();
      const z = c.uniform();
      assert.ok(x >= 0 && x < 1);
      assert.equal(x, y);
      if (x !== z) verschieden = true;
   }
   assert.ok(verschieden);
   assert.equal(M.erzeugeRng(0).uniform() >= 0, true);
});

test("unvollständige Gamma-Funktion Q(a,x) und XL-Erwartung", () => {
   nahe(M.gammaQ(1, 1), Math.exp(-1), 1e-12);
   nahe(M.gammaQ(1, 2), Math.exp(-2), 1e-12);
   nahe(M.gammaQ(2, 1), 2 * Math.exp(-1), 1e-12);
   nahe(M.gammaQ(3, 2), 1 - (1 - 5 * Math.exp(-2)), 1e-11);
   assert.equal(M.gammaQ(2, 0), 1);
   assert.equal(M.gammaQ(2, 1e-12) > 0.999999, true);

   const basis = M.PRESETS.basis.params;
   const xl0 = M.erwarteterXl(50000, 0.7, basis);
   const xlHochP = M.erwarteterXl(50000, 0.7, { ...basis, xlPrioritaet: 1e9 });
   const xlHochL = M.erwarteterXl(50000, 0.7, { ...basis, xlLimit: 1e9 });
   assert.ok(xl0 > 0);
   assert.ok(xlHochP <= xl0);
   assert.ok(xlHochL >= xl0);
   assert.equal(M.erwarteterXl(50000, 0.7, { ...basis, xlLimit: 0 }), 0);
   assert.equal(M.erwarteterXl(50000, 0.7, { ...basis, quote: 1 }), 0);
   assert.equal(M.erwarteterXl(50000, 0.7, { ...basis, grossschadenSchwelle: 1e12 }), 0);
});

test("Gamma- und Poisson-Sampler: Momente und Determinismus", () => {
   const rngG = M.erzeugeRng(777);
   const shape = 1 / (1.2 * 1.2);
   let sumG = 0, sumG2 = 0;
   const ng = 30000;
   for (let i = 0; i < ng; i++) {
      const g = M.gammaEinheit(rngG, shape);
      assert.ok(g > 0 && isFinite(g));
      sumG += g;
      sumG2 += g * g;
   }
   const mittelG = sumG / ng;
   const varG = sumG2 / ng - mittelG * mittelG;
   nahe(mittelG, 1, 0.04, "Gamma-Mittel");
   nahe(varG, 1 / shape, 0.08, "Gamma-Varianz");

   for (const lambda of [5, 60]) {
      const rngP = M.erzeugeRng(999 + lambda);
      const n = 40000;
      let sum = 0, sum2 = 0;
      for (let i = 0; i < n; i++) {
         const k = M.poisson(rngP, lambda);
         assert.ok(Number.isInteger(k) && k >= 0);
         sum += k;
         sum2 += k * k;
      }
      const mittel = sum / n;
      const varianz = sum2 / n - mittel * mittel;
      nahe(mittel, lambda, lambda < 10 ? 0.08 : 0.35, "Poisson-Mittel " + lambda);
      nahe(varianz, lambda, lambda < 10 ? 0.2 : 1.6, "Poisson-Varianz " + lambda);
   }
   // gleicher Seed -> gleiche Sequenz
   const r1 = M.erzeugeRng(42), r2 = M.erzeugeRng(42);
   for (let i = 0; i < 20; i++) {
      assert.equal(M.gammaEinheit(r1, 0.8), M.gammaEinheit(r2, 0.8));
      assert.equal(M.poisson(r1, 12), M.poisson(r2, 12));
   }
});

test("Quantile, VaR, TVaR und Unterdeckung wie in M1.R", () => {
   const x = [10, 20, 30, 40, 50];
   assert.equal(M.quantilWert(x, 0.5), 30);
   assert.equal(M.quantilWert(x, 0.9), 46);
   assert.equal(M.quantilWert([1, 2, 3, 4], 0.25), 1.75);

   const rm = M.risikomasse(x, 0.5, 35);
   assert.equal(rm.mean, 30);
   assert.equal(rm.var, 30);
   assert.equal(rm.tvar, 40);
   assert.equal(rm.underfundingProbability, 0.4);
   assert.equal(rm.quantiles.find(q => q.level === 0.9).value, 46);
   nahe(rm.mcSeMean, rm.sd / Math.sqrt(5), 1e-12);
   const r95 = M.risikomasse(x, 0.95, 35);
   assert.equal(r95.var, 48);
   assert.equal(r95.tvar, 50);
   assert.equal(r95.quantiles.find(q => q.level === 0.95).value, 48);
   const rDefault = M.risikomasse(x, 0.5);
   assert.equal(rDefault.reference, 30);
   assert.equal(rDefault.underfundingProbability, 0.4);
   const single = M.risikomasse([42], 0.95, 42);
   assert.equal(single.mean, 42);
   assert.equal(single.sd, 0);
   assert.equal(single.tvar, 42);
   assert.equal(single.underfundingProbability, 0);
});

test("Eingabeprüfung lehnt ungültige Werte mit klaren Meldungen ab", () => {
   const basis = M.PRESETS.basis.params;
   const fehler = [
      ["jahre", 0, /Anfalljahre/],
      ["jahre", 1.5, /Anfalljahre/],
      ["schaedenProJahr", 0, /Schäden pro Jahr/],
      ["mittlereSchadenhoehe", -1, /Mittlere Schadenhöhe/],
      ["schadenCv", 0, /Schadenstreuung/],
      ["grossschadenSchwelle", 0, /Großschadenschwelle/],
      ["abwicklungsFaktor", 0, /Abwicklungsfaktor/],
      ["abwicklungsFaktor", 1.1, /Abwicklungsfaktor/],
      ["startOfTail", 1, /Start des Nachlaufs/],
      ["endOfTail", 5, /Ende des Nachlaufs/],
      ["tailFaktor", 0, /Tail-Faktor/],
      ["indexierung", 0.9, /Indexierung/],
      ["rentenAnteil", 1.2, /Rentenanteil/],
      ["sterblichkeit", 0, /Sterblichkeit/],
      ["quote", 1.1, /Quotenanteil/],
      ["xlPrioritaet", -1, /XL-Priorität/],
      ["xlLimit", -1, /XL-Limit/],
      ["simulationen", 0, /Simulationen/],
      ["seed", -1, /Seed/],
      ["niveau", 1, /Niveau/]
   ];
   for (const [feld, wert, muster] of fehler) {
      assert.throws(() => M.normiereParameter({ ...basis, [feld]: wert }), muster);
   }
   const mitKomma = M.normiereParameter({ ...basis, quote: "0,2", niveau: "0,95" });
   assert.equal(mitKomma.quote, 0.2);
   assert.equal(mitKomma.niveau, 0.95);
   const warn = M.normiereParameter({ ...basis, grossschadenSchwelle: 500000, xlPrioritaet: 200000, xlLimit: 100000 });
   assert.equal(warn.hinweise.length, 1);
   assert.match(warn.hinweise[0], /XL-Priorität/);
});

test("Deterministische Erwartungskette: Formeln und Invarianten", () => {
   const einfach = {
      ...M.PRESETS.basis.params,
      jahre: 2, schaedenProJahr: 10, mittlereSchadenhoehe: 1000,
      schadenCv: 1, indexierung: 0, grossschadenSchwelle: 1e9,
      abwicklungsFaktor: 0.5, startOfTail: 3, endOfTail: 5, tailFaktor: 1,
      rentenAnteil: 0, sterblichkeit: 0.1, quote: 0, xlPrioritaet: 0,
      xlLimit: 0, simulationen: 10, seed: 1, niveau: 0.95,
      schadenzahlStochastisch: false
   };
   const det = M.deterministisch(einfach);
   assert.equal(det.zeilen.length, 2);
   assert.equal(det.zeilen[0].alter, 2);
   assert.equal(det.zeilen[1].alter, 1);
   nahe(det.summe.ultimate, 2 * 10 * 1000, 1e-9);
   // Gewichte: Alter 2 -> (1-a)^2 = 0.25; Alter 1 -> 0.5
   nahe(det.zeilen[0].reserveBrutto, 10 * 1000 * 0.25, 1e-9);
   nahe(det.zeilen[1].reserveBrutto, 10 * 1000 * 0.5, 1e-9);
   nahe(det.summe.reserveBrutto, 7500, 1e-9);
   assert.equal(det.summe.reserveZediert, 0);
   assert.equal(det.summe.reserveNetto, det.summe.reserveBrutto);

   for (const [key, preset] of Object.entries(M.PRESETS)) {
      const r = M.rechne(preset.params);
      const s = r.deterministisch.summe;
      assert.ok(s.reserveBrutto >= 0 && s.reserveZediert >= 0 && s.reserveNetto >= 0);
      nahe(s.reserveZediert + s.reserveNetto, s.reserveBrutto, 1e-8 * Math.max(1, s.reserveBrutto), key);
      let paid = 0;
      for (const z of r.deterministisch.zeilen) {
         nahe(z.bezahlt + z.reserveBrutto, z.ultimate, 1e-8 * Math.max(1, z.ultimate), key);
         nahe(z.reserveZediert + z.reserveNetto, z.reserveBrutto, 1e-8 * Math.max(1, z.reserveBrutto), key);
         assert.ok(z.bezahlt >= -1e-8 && z.reserveBrutto >= -1e-8);
         paid += z.bezahlt;
      }
      nahe(paid + s.reserveBrutto, s.ultimate, 1e-8 * Math.max(1, s.ultimate), key);
      nahe(s.schaeden, preset.params.jahre * preset.params.schaedenProJahr, 1e-9, key);
   }
});

test("Deterministische Wirkungen: Tail, Index, Sterblichkeit, RV", () => {
   const basis = M.PRESETS.basis.params;
   const base = M.deterministisch(basis).summe;
   const ohneIndex = M.deterministisch({ ...basis, indexierung: 0 }).summe;
   const ohneTail = M.deterministisch({ ...basis, tailFaktor: 1 }).summe;
   const hoheSterb = M.deterministisch({ ...basis, sterblichkeit: 0.2 }).summe;
   const niedrigeSterb = M.deterministisch({ ...basis, sterblichkeit: 0.01 }).summe;
   assert.ok(base.reserveBrutto > ohneIndex.reserveBrutto);
   assert.ok(base.reserveBrutto > ohneTail.reserveBrutto);
   assert.ok(niedrigeSterb.reserveBrutto > base.reserveBrutto);
   assert.ok(base.reserveBrutto > hoheSterb.reserveBrutto);

   const ohneRv = M.deterministisch({ ...basis, quote: 0, xlLimit: 0 }).summe;
   assert.equal(ohneRv.reserveZediert, 0);
   assert.equal(ohneRv.reserveNetto, ohneRv.reserveBrutto);
   assert.equal(ohneRv.reserveBrutto, base.reserveBrutto);
   assert.ok(base.reserveZediert > 0);

   const sens = M.sensitivitaet(basis);
   assert.equal(sens.length, 6);
   assert.equal(sens[0].name, "Basis");
   assert.equal(sens[0].abweichungBrutto, 0);
   assert.ok(sens.some(v => v.name === "ohne Rückversicherung" && v.reserveZediert === 0));
});

test("Simulation: Invarianten, Reproduzierbarkeit und Seed", () => {
   const p = { ...M.PRESETS.basis.params, simulationen: 200, jahre: 4, schaedenProJahr: 10 };
   const s1 = M.simuliere(p);
   const s2 = M.simuliere(p);
   assert.deepEqual(s1.gross, s2.gross);
   assert.deepEqual(s1.ceded, s2.ceded);
   assert.deepEqual(s1.net, s2.net);
   const s3 = M.simuliere({ ...p, seed: p.seed + 1 });
   assert.notDeepEqual(s1.gross, s3.gross);
   for (let i = 0; i < s1.gross.length; i++) {
      assert.ok(s1.gross[i] >= 0 && s1.ceded[i] >= 0 && s1.net[i] >= 0);
      nahe(s1.ceded[i] + s1.net[i], s1.gross[i],
         1e-8 * Math.max(1, s1.gross[i]), "Reconciliation");
   }
   const r = M.rechne(p);
   assert.equal(r.simulation.n, 200);
   assert.equal(r.simulation.seed, p.seed);
   assert.equal(r.simulation.risiko.gross.n, 200);
   const g = r.simulation.risiko.gross;
   assert.ok(g.var <= g.tvar + 1e-9);
   assert.ok(g.quantiles.find(q => q.level === 0.5).value <=
      g.quantiles.find(q => q.level === 0.95).value);
});

test("M6-Vergleich: Poisson-Schadenzahl erhöht die Streuung gegenüber fester Zahl", () => {
   const p = {
      ...M.PRESETS.basis.params,
      jahre: 6, schaedenProJahr: 20, mittlereSchadenhoehe: 10000,
      schadenCv: 0.1, rentenAnteil: 0, indexierung: 0, tailFaktor: 1,
      quote: 0, xlLimit: 0, simulationen: 1500, seed: 12345,
      schadenzahlStochastisch: true
   };
   const stoch = M.rechne(p).simulation.risiko.gross;
   const fest = M.rechne({ ...p, schadenzahlStochastisch: false }).simulation.risiko.gross;
   assert.ok(stoch.sd > fest.sd * 1.5);
   assert.ok(stoch.var > fest.var);
   assert.ok(fest.sd > 0);
});

test("Deterministische Erwartung und Simulationsmittel stimmen im Monte-Carlo-Rahmen überein", () => {
   for (const key of ["basis", "xlStress", "langlebigkeit", "duenn"]) {
      const r = M.rechne(M.PRESETS[key].params);
      const det = r.deterministisch.summe;
      const rg = r.simulation.risiko.gross;
      const rc = r.simulation.risiko.ceded;
      const rn = r.simulation.risiko.net;
      nahe(rg.mean, det.reserveBrutto, 4 * rg.mcSeMean + 1, key + " brutto");
      nahe(rc.mean, det.reserveZediert, 4 * rc.mcSeMean + 1, key + " zediert");
      nahe(rn.mean, det.reserveNetto, 4 * rn.mcSeMean + 1, key + " netto");
   }
});

test("Dokumentierte Preset-Rechenbeispiele werden reproduziert", () => {
   const erwartet = {
      basis: {
         det: [8764167, 3227096, 646127, 2580970],
         gross: [3221051, 3728793, 3862666, 0.49],
         net: [2576131, 2980514, 3087344]
      },
      xlStress: {
         det: [13694010, 4709541, 493880, 4215661],
         gross: [4720100, 5829467, 6151244, 0.4885],
         net: [4224735, 5192061, 5479696]
      },
      langlebigkeit: {
         det: [8410958, 4433143, 887303, 3545840],
         gross: [4457796, 5139237, 5326399, 0.498],
         net: [3565412, 4105935, 4259584]
      },
      duenn: {
         det: [765227, 423324, 122822, 300502],
         gross: [419613, 785820, 943849, 0.4307],
         net: [298267, 503097, 569616]
      }
   };
   for (const [key, preset] of Object.entries(M.PRESETS)) {
      const r = M.rechne(preset.params);
      const s = r.deterministisch.summe;
      const e = erwartet[key];
      assert.ok(e, key);
      assert.deepEqual(
         [s.ultimate, s.reserveBrutto, s.reserveZediert, s.reserveNetto].map(Math.round),
         e.det,
         key + " deterministisch"
      );
      const g = r.simulation.risiko.gross;
      assert.deepEqual(
         [g.mean, g.var, g.tvar].map(Math.round).concat([Number(g.underfundingProbability.toFixed(4))]),
         e.gross,
         key + " brutto"
      );
      const n = r.simulation.risiko.net;
      assert.deepEqual(
         [n.mean, n.var, n.tvar].map(Math.round),
         e.net,
         key + " netto"
      );
      const r2 = M.rechne(preset.params);
      assert.equal(r2.simulation.risiko.gross.mean, g.mean);
      assert.equal(r2.deterministisch.summe.reserveBrutto, s.reserveBrutto);
   }
});
