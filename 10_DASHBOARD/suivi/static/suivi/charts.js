/* Graphiques du tableau de bord (Chart.js, embarqué localement : aucun accès internet nécessaire).
   Les données viennent du MART via json_script. Les couleurs sont lues dans les jetons CSS : le thème sombre redessine les graphiques.
   Choix de forme : barres classées qui partent de zéro pour comparer, ligne pour une évolution, jamais deux axes verticaux. */
(function () {
  const node = document.getElementById("donnees");
  if (!node || typeof Chart === "undefined") return;
  const D = JSON.parse(node.textContent);
  const css = (n) => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
  const fr = (v, d = 2) => (v === null || v === undefined ? "—" : Number(v).toLocaleString("fr-FR", { minimumFractionDigits: d, maximumFractionDigits: d }));
  const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const get = (id) => document.getElementById(id);
  let charts = [];

  // Valeurs écrites au bout des barres (étiquetage direct : moins d'aller-retour de l'œil)
  const valueLabels = {
    id: "valueLabels",
    afterDatasetsDraw(chart, _args, opts) {
      if (!opts.format) return;
      const ctx = chart.ctx;
      ctx.save();
      ctx.font = '650 11.5px Archivo, "Segoe UI", sans-serif';
      ctx.fillStyle = opts.color;
      ctx.textBaseline = "middle";
      chart.data.datasets.forEach((ds, i) => {
        const meta = chart.getDatasetMeta(i);
        if (meta.hidden) return;
        meta.data.forEach((bar, k) => {
          const v = ds.data[k];
          if (v === null || v === undefined) return;
          const txt = opts.format(v);
          const [x, y] = chart.options.indexAxis === "y" ? [bar.x + 8, bar.y] : [bar.x, bar.y - 10];
          ctx.textAlign = chart.options.indexAxis === "y" ? "left" : "center";
          ctx.lineWidth = 4; ctx.lineJoin = "round"; ctx.strokeStyle = css("--panel-solid"); ctx.strokeText(txt, x, y);
          ctx.fillStyle = opts.color; ctx.fillText(txt, x, y);
        });
      });
      ctx.restore();
    },
  };
  // Trait pointillé vertical : la valeur de l'ensemble, pour situer chaque barre
  const refLine = {
    id: "refLine",
    afterDatasetsDraw(chart, _args, opts) {
      if (opts.value === null || opts.value === undefined) return;
      const { ctx, chartArea: a, scales } = chart;
      const x = scales.x.getPixelForValue(opts.value);
      ctx.save();
      ctx.setLineDash([5, 4]);
      ctx.strokeStyle = opts.color;
      ctx.lineWidth = 1.5;
      ctx.beginPath(); ctx.moveTo(x, a.top); ctx.lineTo(x, a.bottom); ctx.stroke();
      ctx.setLineDash([]);
      ctx.fillStyle = opts.color;
      ctx.font = '650 11.5px Archivo, "Segoe UI", sans-serif';
      ctx.textAlign = "center";
      ctx.fillText(opts.label, x, a.top - 7);
      ctx.restore();
    },
  };

  function build() {
    charts.forEach((c) => c.destroy());
    charts = [];
    const C = { c1: css("--teal"), c2: css("--orange"), grey: css("--bar-neutral"), grid: css("--grid"), text: css("--ink"), muted: css("--ink-2") };
    Chart.defaults.color = C.muted;
    Chart.defaults.font.family = 'Archivo, "Segoe UI", system-ui, sans-serif';
    Chart.defaults.font.size = 12;
    Chart.defaults.maintainAspectRatio = false;
    Chart.defaults.animation = reduce ? false : { duration: 900, easing: "easeOutQuart", delay: (c) => (c.type === "data" ? 380 + c.dataIndex * 55 : 0) };
    Chart.defaults.plugins.legend.labels.usePointStyle = true;
    Chart.defaults.plugins.legend.labels.boxWidth = 8;
    Chart.defaults.plugins.tooltip.backgroundColor = "#04121e";
    Chart.defaults.plugins.tooltip.borderColor = "rgba(255,255,255,.2)";
    Chart.defaults.plugins.tooltip.borderWidth = 1;
    Chart.defaults.plugins.tooltip.titleColor = "#ffffff";
    Chart.defaults.plugins.tooltip.bodyColor = "#e2e8f0";
    Chart.defaults.plugins.tooltip.padding = 12;
    Chart.defaults.plugins.tooltip.cornerRadius = 10;
    Chart.defaults.plugins.tooltip.boxPadding = 4;
    const grid = { color: C.grid, drawTicks: false };
    const yAxis = (extra = {}) => Object.assign({ beginAtZero: true, grid, border: { display: false }, ticks: { padding: 8 }, afterFit: (s) => { s.width = extra.title ? 66 : 50; } }, extra);
    const xAxis = (extra = {}) => Object.assign({ grid: { display: false }, border: { color: C.grid }, ticks: { padding: 6 } }, extra);
    const make = (id, cfg) => { const el = get(id); if (el) charts.push(new Chart(el, cfg)); };
    const vide = (id) => { const el = get(id); if (el && !el.dataset.vide) { el.parentElement.innerHTML = '<div class="empty">Aucune escale pour ces filtres</div>'; } };

    // 1. Productivité par service : barres classées (partent de zéro), valeur au bout, trait de l'ensemble
    if (D.services.length) {
      const maxV = Math.max(...D.services.map((s) => s.mph), D.mph_ensemble || 0);
      make("c-service", {
        type: "bar",
        data: { labels: D.services.map((s) => s.service + " (" + s.escales + ")"), datasets: [{ data: D.services.map((s) => s.mph), backgroundColor: C.c1, borderRadius: 6, barThickness: 22 }] },
        options: { indexAxis: "y", layout: { padding: { top: 18, right: 36 } },
          plugins: { legend: { display: false }, valueLabels: { format: (v) => fr(v), color: C.text }, refLine: { value: D.mph_ensemble, color: C.muted, label: "ensemble " + fr(D.mph_ensemble) },
                     tooltip: { callbacks: { label: (c) => fr(c.parsed.x) + " mouvements par heure à quai" } } },
          scales: { x: Object.assign(yAxis({ suggestedMax: maxV * 1.12, afterFit: undefined }), { border: { display: false } }), y: { grid: { display: false }, border: { display: false }, ticks: { color: C.text, font: { weight: 600 } } } } },
        plugins: [refLine, valueLabels],
      });
    } else vide("c-service");

    // 2. Évolution mensuelle (ligne) et 3. nombre d'escales par mois (barres), alignés : jamais deux axes sur un même graphique
    if (D.mensuel.length) {
      const labels = D.mensuel.map((m) => m.nom);
      make("c-mensuel", {
        type: "line",
        data: { labels, datasets: [{ data: D.mensuel.map((m) => m.mph), borderColor: C.c1, backgroundColor: C.c1, borderWidth: 2.5, pointRadius: 5, pointHoverRadius: 7, pointBackgroundColor: C.c1, pointBorderColor: css("--panel-solid"), pointBorderWidth: 2, tension: 0 }] },
        options: { layout: { padding: { top: 6, right: 10 } }, plugins: { legend: { display: false }, tooltip: { callbacks: { label: (c) => fr(c.parsed.y) + " mouvements par heure" } } },
          scales: { x: xAxis({ ticks: { display: false } }), y: yAxis({ beginAtZero: false, title: { display: true, text: "mouvements / h" } }) } },
      });
      make("c-escales", {
        type: "bar",
        data: { labels, datasets: [{ data: D.mensuel.map((m) => m.escales), backgroundColor: C.grey, borderRadius: 5 }] },
        options: { layout: { padding: { top: 18, right: 10 } }, plugins: { legend: { display: false }, valueLabels: { format: (v) => String(v), color: C.muted }, tooltip: { callbacks: { label: (c) => c.parsed.y + " escales" } } },
          scales: { x: xAxis(), y: yAxis({ ticks: { display: false }, title: { display: true, text: "escales" } }) } },
        plugins: [valueLabels],
      });
    } else { vide("c-mensuel"); vide("c-escales"); }

    // 4. Occupation des quais : part du temps pendant laquelle chaque quai est occupé (une seule série)
    make("c-occupation", {
      type: "bar",
      data: { labels: D.occupation.map((o) => o.quai), datasets: [
        { label: "Quai occupé (% du temps)", data: D.occupation.map((o) => o.occupation), backgroundColor: C.c1, borderRadius: 5 },
        { label: "Escales qui attendent (%)", data: D.occupation.map((o) => o.part_attente), backgroundColor: C.c2, borderRadius: 5 }] },
      options: { layout: { padding: { top: 18 } }, plugins: { legend: { position: "bottom" }, valueLabels: { format: (v) => fr(v, 1), color: C.muted },
                 tooltip: { callbacks: { label: (c) => c.dataset.label + " : " + fr(c.parsed.y, 1) + " %" } } },
        scales: { x: xAxis(), y: yAxis({ suggestedMax: 40, ticks: { padding: 8, callback: (v) => v + " %" } }) } },
      plugins: [valueLabels],
    });

    // 5. Distribution de l'attente
    if (D.attente.some((a) => a.n)) {
      make("c-attente", {
        type: "bar",
        data: { labels: D.attente.map((a) => a.h), datasets: [{ data: D.attente.map((a) => a.n), backgroundColor: C.c1, borderRadius: 4, categoryPercentage: 1, barPercentage: 0.86 }] },
        options: { plugins: { legend: { display: false }, tooltip: { callbacks: { title: (i) => i[0].label + " h d'attente", label: (c) => c.parsed.y + " escales" } } },
          scales: { x: xAxis({ ticks: { padding: 6, maxRotation: 0, autoSkip: true }, title: { display: true, text: "heures d'attente" } }), y: yAxis({ title: { display: true, text: "escales" } }) } },
      });
    } else vide("c-attente");

    // 6 bis. Productivité selon le nombre de grues affectées à l'escale
    if (D.grues && D.grues.length) {
      make("c-grues", {
        type: "bar",
        data: { labels: D.grues.map((g) => g.grues + (g.grues > 1 ? " grues (" : " grue (") + g.escales + ")"), datasets: [{ data: D.grues.map((g) => g.mph), backgroundColor: C.c1, borderRadius: 8, barThickness: 54 }] },
        options: { layout: { padding: { top: 22 } }, plugins: { legend: { display: false }, valueLabels: { format: (v) => fr(v, 1), color: C.text }, tooltip: { callbacks: { label: (c) => fr(c.parsed.y) + " mouvements par heure à quai" } } },
          scales: { x: xAxis({ ticks: { color: C.text, font: { weight: 600 }, padding: 8 } }), y: yAxis({ title: { display: true, text: "mouvements / h" } }) } },
        plugins: [valueLabels],
      });
    } else vide("c-grues");

    // 6. Le quai était-il libre à l'arrivée ? L'attente qui a suivi
    const q = D.quai_libre;
    if (q.total) {
      make("c-quai", {
        type: "bar",
        data: { labels: ["Quai libre (" + q.libre.escales + ")", "Quai occupé (" + q.occupe.escales + ")"], datasets: [{ data: [q.libre.attente, q.occupe.attente], backgroundColor: [C.c1, C.c2], borderRadius: 8, barThickness: 64 }] },
        options: { layout: { padding: { top: 22 } }, plugins: { legend: { display: false }, valueLabels: { format: (v) => fr(v, 1) + " h", color: C.text }, tooltip: { callbacks: { label: (c) => "attente moyenne : " + fr(c.parsed.y, 1) + " h" } } },
          scales: { x: xAxis({ ticks: { color: C.text, font: { weight: 600 }, padding: 8 } }), y: yAxis({ title: { display: true, text: "attente moyenne (h)" } }) } },
        plugins: [valueLabels],
      });
    } else vide("c-quai");
  }

  build();
  window.addEventListener("themechange", build);
})();
