(function () {
   "use strict";

   var M = window.AktuarModell;
   if (!M) return;

   var FELDER = [
      "jahre", "schaedenProJahr", "mittlereSchadenhoehe", "schadenCv",
      "grossschadenSchwelle", "abwicklungsFaktor", "startOfTail", "endOfTail",
      "tailFaktor", "indexierung", "rentenAnteil", "sterblichkeit", "quote",
      "xlPrioritaet", "xlLimit", "simulationen", "seed", "niveau"
   ];
   var formular = document.getElementById("modell-formular");
   var fehlerBox = document.getElementById("fehler");
   var presetInfo = document.getElementById("preset-info");
   var hinweiseBox = document.getElementById("hinweise");
   var kartenBox = document.getElementById("karten");
   var aktiverPreset = "basis";

   function euro(x) {
      if (!isFinite(x)) return "–";
      var gerundet = Math.round(x);
      var s = String(Math.abs(gerundet));
      var teile = [];
      while (s.length > 3) {
         teile.unshift(s.slice(-3));
         s = s.slice(0, -3);
      }
      teile.unshift(s);
      return (gerundet < 0 ? "−" : "") + teile.join(".") + " €";
   }

   function zahl(x, dezimal) {
      if (!isFinite(x)) return "–";
      var d = dezimal === undefined ? 2 : dezimal;
      return x.toLocaleString("de-DE", {
         minimumFractionDigits: d,
         maximumFractionDigits: d
      });
   }

   function prozent(x, dezimal) {
      if (!isFinite(x)) return "–";
      var d = dezimal === undefined ? 1 : dezimal;
      return zahl(x * 100, d) + " %";
   }

   function fuelleFormular(params) {
      FELDER.forEach(function (name) {
         var el = document.getElementById(name);
         if (el && params[name] !== undefined) el.value = params[name];
      });
      var chk = document.getElementById("schadenzahlStochastisch");
      chk.checked = Boolean(params.schadenzahlStochastisch);
   }

   function leseFormular() {
      var params = {};
      FELDER.forEach(function (name) {
         params[name] = document.getElementById(name).value;
      });
      params.schadenzahlStochastisch =
         document.getElementById("schadenzahlStochastisch").checked;
      return params;
   }

   function setzePresetInfo(key) {
      var preset = M.PRESETS[key];
      presetInfo.textContent = preset ?
         preset.name + ": " + preset.beschreibung :
         "Eigene Eingabewerte.";
      document.querySelectorAll(".preset-knopf").forEach(function (b) {
         b.setAttribute("aria-pressed", b.getAttribute("data-preset") === key ? "true" : "false");
      });
   }

   function baueTabelle(tabelle, kopf, zeilen) {
      var thead = tabelle.querySelector("thead");
      var tbody = tabelle.querySelector("tbody");
      thead.textContent = "";
      tbody.textContent = "";
      var tr = document.createElement("tr");
      kopf.forEach(function (text) {
         var th = document.createElement("th");
         th.scope = "col";
         th.textContent = text;
         tr.appendChild(th);
      });
      thead.appendChild(tr);
      zeilen.forEach(function (zeile) {
         var row = document.createElement("tr");
         zeile.forEach(function (text, i) {
            var cell = document.createElement(i === 0 ? "th" : "td");
            if (i === 0) cell.scope = "row";
            cell.textContent = text;
            row.appendChild(cell);
         });
         tbody.appendChild(row);
      });
   }

   function baueKarten(r) {
      kartenBox.textContent = "";
      var det = r.deterministisch.summe;
      var risiko = r.simulation.risiko;
      var karten = [
         { label: "Best Estimate brutto (deterministisch)", wert: euro(det.reserveBrutto), zusatz: "Ultimate: " + euro(det.ultimate) },
         { label: "Best Estimate zediert", wert: euro(det.reserveZediert), zusatz: "Anteil brutto: " + prozent(det.reserveBrutto ? det.reserveZediert / det.reserveBrutto : 0) },
         { label: "Best Estimate netto", wert: euro(det.reserveNetto), zusatz: "brutto − zediert" },
         { label: "VaR " + prozent(r.parameter.niveau, 0) + " brutto (simuliert)", wert: euro(risiko.gross.var), zusatz: "TVaR: " + euro(risiko.gross.tvar) },
         { label: "Mittelwert brutto (simuliert)", wert: euro(risiko.gross.mean), zusatz: "MC-Standardfehler: " + euro(risiko.gross.mcSeMean) },
         { label: "Unterdeckung brutto", wert: prozent(risiko.gross.underfundingProbability), zusatz: "P(Reserve > Best Estimate)" }
      ];
      karten.forEach(function (k) {
         var div = document.createElement("div");
         div.className = "karte";
         var label = document.createElement("span");
         label.className = "label";
         label.textContent = k.label;
         var wert = document.createElement("span");
         wert.className = "wert";
         wert.textContent = k.wert;
         var zusatz = document.createElement("span");
         zusatz.className = "zusatz";
         zusatz.textContent = k.zusatz;
         div.appendChild(label);
         div.appendChild(wert);
         div.appendChild(zusatz);
         kartenBox.appendChild(div);
      });
   }

   function zeigeErgebnis(r) {
      var det = r.deterministisch.summe;
      var risiko = r.simulation.risiko;
      var level = r.parameter.niveau;
      var hinweise = r.parameter.hinweise || [];
      hinweiseBox.textContent = "";
      if (r.parameter.schadenzahlStochastisch) {
         hinweiseBox.appendChild(Object.assign(document.createElement("p"), {
            className: "hinweis-box",
            textContent: "M6-Motiv aktiv: Die Schadenzahl je Anfalljahr wird als Poisson(λ) gezogen; bei fester Schadenzahl sinkt die Streuung der Reserve."
         }));
      }
      hinweise.forEach(function (h) {
         var p = document.createElement("p");
         p.className = "hinweis-box";
         p.textContent = h;
         hinweiseBox.appendChild(p);
      });

      baueKarten(r);
      var sichten = [
         ["brutto", "gross"], ["zediert", "ceded"], ["netto", "net"]
      ];
      baueTabelle(
         document.getElementById("risiko-tabelle"),
         ["Sicht", "Mittelwert", "Standardabw.", "MC-Standardfehler", "VaR (" + prozent(level, 1) + ")", "TVaR (" + prozent(level, 1) + ")", "Unterdeckung"],
         sichten.map(function (s) {
            var v = risiko[s[1]];
            return [
               s[0], euro(v.mean), euro(v.sd), euro(v.mcSeMean), euro(v.var),
               euro(v.tvar), prozent(v.underfundingProbability)
            ];
         })
      );

      var quantilLevels = risiko.gross.quantiles.map(function (q) { return q.level; });
      baueTabelle(
         document.getElementById("quantil-tabelle"),
         ["Sicht"].concat(quantilLevels.map(function (lv) { return "Q" + prozent(lv, 0); })),
         sichten.map(function (s) {
            var v = risiko[s[1]];
            return [s[0]].concat(v.quantiles.map(function (q) { return euro(q.value); }));
         })
      );

      baueTabelle(
         document.getElementById("jahr-tabelle"),
         ["Anfalljahr", "Alter", "Erwartete Schäden", "Mittlere Schadenhöhe", "Ultimate", "Bezahlt", "Reserve brutto", "Reserve zediert", "Reserve netto"],
         r.deterministisch.zeilen.map(function (z) {
            return [
               String(z.anfalljahr), String(z.alter), zahl(z.erwarteteSchaeden, 1),
               euro(z.mittlereSchadenhoehe), euro(z.ultimate), euro(z.bezahlt),
               euro(z.reserveBrutto), euro(z.reserveZediert), euro(z.reserveNetto)
            ];
         })
      );

      baueTabelle(
         document.getElementById("sensitivitaet-tabelle"),
         ["Variante", "Reserve brutto", "Reserve zediert", "Reserve netto", "Abweichung brutto"],
         r.sensitivitaet.map(function (s) {
            return [
               s.name, euro(s.reserveBrutto), euro(s.reserveZediert),
               euro(s.reserveNetto),
               (s.abweichungBrutto === 0 ? "0,0 %" :
                  (s.abweichungBrutto > 0 ? "+" : "−") + prozent(Math.abs(s.abweichungBrutto), 1))
            ];
         })
      );
      return det;
   }

   function berechne(eingabe, presetKey) {
      try {
         var r = M.rechne(eingabe);
         fehlerBox.hidden = true;
         fehlerBox.textContent = "";
         setzePresetInfo(presetKey || null);
         zeigeErgebnis(r);
      } catch (err) {
         fehlerBox.hidden = false;
         fehlerBox.textContent = "Eingabefehler: " + (err && err.message ? err.message : String(err));
         fehlerBox.focus();
      }
   }

   function ladePreset(key, direktBerechnen) {
      var preset = M.PRESETS[key];
      if (!preset) return;
      aktiverPreset = key;
      fuelleFormular(Object.assign({}, M.DEFAULT_PARAMS, preset.params));
      if (direktBerechnen !== false) berechne(leseFormular(), key);
   }

   document.querySelectorAll(".preset-knopf").forEach(function (b) {
      b.addEventListener("click", function () {
         ladePreset(b.getAttribute("data-preset"));
      });
   });

   formular.addEventListener("submit", function (ev) {
      ev.preventDefault();
      berechne(leseFormular(), null);
      aktiverPreset = null;
      document.querySelectorAll(".preset-knopf").forEach(function (b) {
         b.setAttribute("aria-pressed", "false");
      });
   });

   ladePreset("basis", true);
})();
