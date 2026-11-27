/* Le plan des quais : une ligne par quai, une barre par escale, le temps de gauche à droite.
   C'est l'outil des planificateurs de quai : on y voit d'un coup d'œil quels quais sont chargés, où les navires ont attendu (orange) et quand.
   Dessiné à la main en SVG (aucune bibliothèque). Les données viennent du MART via json_script. Un clic sur un mois zoome sur ce mois. */
(function () {
  const holder = document.getElementById("plan");
  const node = document.getElementById("plan-data");
  if (!holder || !node) return;
  const P = JSON.parse(node.textContent);
  const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches || document.documentElement.dataset.still === "1";
  const css = (n) => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
  const MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"];
  const MC = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."];
  const JOURS = ["dim.", "lun.", "mar.", "mer.", "jeu.", "ven.", "sam."];
  const date = (s) => new Date(s.replace(" ", "T"));
  const fr = (v, d = 0) => Number(v).toLocaleString("fr-FR", { minimumFractionDigits: d, maximumFractionDigits: d }).replace(/ /g, " ");
  const two = (n) => String(n).padStart(2, "0");
  const hhmm = (d) => `${two(d.getDate())}/${two(d.getMonth() + 1)} ${two(d.getHours())}:${two(d.getMinutes())}`;
  const DAY = 86400000;

  const calls = P.escales.map((e) => ({ ...e, t0: date(e.ata), t1: date(e.debut), t2: date(e.fin) }));
  if (!calls.length) return;

  // Fenêtre de temps : le mois choisi, ou toute la période des données
  let from, to;
  if (P.mois) {
    const y = calls[0].t1.getFullYear();
    from = new Date(y, P.mois - 1, 1); to = new Date(y, P.mois, 1);
  } else {
    from = new Date(Math.min(...calls.map((c) => c.t0)));  from.setHours(0, 0, 0, 0);
    to = new Date(Math.max(...calls.map((c) => c.t2)));    to.setHours(24, 0, 0, 0);
  }
  const span = to - from;
  const lienMois = (m) => {
    const q = new URLSearchParams(location.search);
    q.set("mois", m + 1);
    return "?" + q.toString();
  };

  const tip = document.createElement("div");
  tip.className = "tip"; tip.setAttribute("aria-hidden", "true");
  holder.appendChild(tip);

  function draw(animate) {
    holder.querySelectorAll("svg").forEach((s) => s.remove());
    const W = Math.max(320, Math.round(holder.clientWidth));
    const small = W < 620;
    const L = small ? 46 : 74, R = 6, T = 50, rowH = small ? 40 : 50, gap = 10;
    const rows = P.quais;
    const H = T + rows.length * (rowH + gap) + 4;
    const x = (d) => L + ((d - from) / span) * (W - L - R);
    const ink3 = css("--ink-3");
    let g = "";

    // Quadrillage du temps : jours si on regarde un mois, mois si on regarde l'année
    let ticks = "";
    if (P.mois) {
      const n = Math.round(span / DAY), step = (W - L - R) / n < 24 ? 2 : 1;
      for (let i = 0; i < n; i++) {
        const d = new Date(from.getTime() + i * DAY), px = x(d), w = x(new Date(d.getTime() + DAY)) - px;
        if (d.getDay() === 0 || d.getDay() === 6) ticks += `<rect class="weekend" x="${px}" y="${T - 6}" width="${w}" height="${H - T + 2}"/>`;
        ticks += `<line class="grid-line" x1="${px}" x2="${px}" y1="${T - 6}" y2="${H}"/>`;
        if (i % step === 0) ticks += `<text class="tick" x="${px + w / 2}" y="${T - 24}" text-anchor="middle">${d.getDate()}</text>` +
          (w > 30 ? `<text class="tick" x="${px + w / 2}" y="${T - 11}" text-anchor="middle" opacity=".7" font-size="10.5">${JOURS[d.getDay()]}</text>` : "");
      }
      ticks += `<text class="tick" x="${L}" y="9" font-weight="700" font-size="13" fill="currentColor">${MOIS[P.mois - 1]} ${from.getFullYear()}</text>`;
    } else {
      for (let m = new Date(from.getFullYear(), from.getMonth(), 1); m < to; m = new Date(m.getFullYear(), m.getMonth() + 1, 1)) {
        const px = Math.max(L, x(m)), nxt = new Date(m.getFullYear(), m.getMonth() + 1, 1), w = Math.min(x(nxt), W - R) - px;
        if (m.getMonth() % 2 === 0) ticks += `<rect class="weekend" x="${px}" y="${T - 6}" width="${w}" height="${H - T + 2}"/>`;
        const nom = small ? MOIS[m.getMonth()][0].toUpperCase() : MC[m.getMonth()];
        ticks += `<a class="tick-link" href="${lienMois(m.getMonth())}" aria-label="Voir ${MOIS[m.getMonth()]}"><rect x="${px}" y="${T - 30}" width="${Math.max(w, 6)}" height="26" fill="transparent"/><text class="tick" x="${px + w / 2}" y="${T - 12}" text-anchor="middle">${nom}</text></a>`;
      }
    }

    // Une ligne par quai
    let lanes = "", bars = "";
    rows.forEach((q, i) => {
      const y = T + i * (rowH + gap);
      const mine = calls.filter((c) => c.quai === q);
      lanes += `<rect class="lane" x="${L}" y="${y}" width="${W - L - R}" height="${rowH}" rx="6"/>` +
        `<text class="row-label" x="0" y="${y + rowH / 2 + (small ? 1 : -2)}" dominant-baseline="middle">${q}</text>` +
        (small ? "" : `<text class="row-sub" x="0" y="${y + rowH / 2 + 15}">${mine.length} escales</text>`);
      mine.forEach((c) => {
        const lo = L, hi = W - R, cl = (v) => Math.min(hi, Math.max(lo, v));      // une escale à cheval sur deux mois est coupée au bord de la fenêtre
        const xa = cl(x(c.t0)), xb = cl(x(c.t1)), xc = cl(x(c.t2)), w = Math.max(1.6, xc - xb), wa = c.attente > 0 ? Math.max(1.4, xb - xa) : 0;
        const idx = calls.indexOf(c);
        bars += `<g class="call" data-i="${idx}">` +
          (wa ? `<rect class="wait" x="${xa}" y="${y + 2}" width="${Math.max(2.6, wa)}" height="${rowH - 4}" rx="1.5"/>` : "") +
          `<rect class="go" x="${xb}" y="${y + 6}" width="${w}" height="${rowH - 12}" rx="2.5"/>` +
          (w > 38 ? `<text class="call-id" x="${xb + w / 2}" y="${y + rowH / 2 + 0.5}" text-anchor="middle" dominant-baseline="middle">${c.id.slice(-3)}</text>` : "") +
          `<rect class="hit" x="${xa - 2}" y="${y}" width="${Math.max(7, xc - xa + 4)}" height="${rowH}"/></g>`;
      });
    });
    const svg = `<svg viewBox="0 0 ${W} ${H}" width="${W}" height="${H}" role="presentation" focusable="false">${ticks}${lanes}<g class="rows">${bars}</g></svg>`;
    holder.insertAdjacentHTML("afterbegin", svg);
    holder.querySelector("svg").style.color = ink3;

    if (animate && !reduce) {
      const gr = holder.querySelector(".rows");
      gr.animate([{ clipPath: "inset(0 100% 0 0)" }, { clipPath: "inset(0 0 0 0)" }], { duration: 1300, easing: "cubic-bezier(.2,.7,.2,1)", delay: 500, fill: "backwards" });
    }
  }

  // Infobulle : au survol, les détails de l'escale
  const show = (c, ev) => {
    tip.innerHTML = `<b>${c.id}</b> · ${c.service} · quai ${c.quai}<br>Arrivée ${hhmm(c.t0)}<br>` +
      (c.attente > 0 ? `<span class="t-wait">Attente ${fr(c.attente)} h</span> (accostage ${hhmm(c.t1)})<br>` : `Accostage immédiat<br>`) +
      `À quai ${fr(c.a_quai)} h (départ ${hhmm(c.t2)})<br>${fr(c.mouvements)} mouvements · ${c.grues} grue${c.grues > 1 ? "s" : ""}`;
    const r = holder.getBoundingClientRect();
    let px = ev.clientX - r.left + 16, py = ev.clientY - r.top + 14;
    if (px + 270 > r.width) px = ev.clientX - r.left - 270 - 12;
    tip.style.left = Math.max(0, px) + "px"; tip.style.top = py + "px";
    tip.classList.add("on");
  };
  holder.addEventListener("pointermove", (ev) => {
    const g = ev.target.closest && ev.target.closest(".call");
    if (g) show(calls[+g.dataset.i], ev); else tip.classList.remove("on");
  });
  holder.addEventListener("pointerleave", () => tip.classList.remove("on"));

  draw(!document.documentElement.classList.contains("seen"));
  let raf = 0, lastW = holder.clientWidth;
  new ResizeObserver(() => {
    if (Math.abs(holder.clientWidth - lastW) < 2) return;
    lastW = holder.clientWidth;
    cancelAnimationFrame(raf); raf = requestAnimationFrame(() => draw(false));
  }).observe(holder);
  window.addEventListener("themechange", () => draw(false));
})();
