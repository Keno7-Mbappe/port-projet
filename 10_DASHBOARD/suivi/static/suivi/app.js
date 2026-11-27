/* Comportements de l'interface : thème clair / sombre, filtres automatiques, comptes de démonstration,
   photo qui s'assombrit en descendant, chiffres clés qui montent à leur valeur.
   Tout est une amélioration progressive : sans JavaScript, les pages restent lisibles et le bouton « Appliquer » reste visible. */
(function () {
  const root = document.documentElement;
  const calme = window.matchMedia("(prefers-reduced-motion: reduce)").matches;          // l'utilisateur demande moins d'animations
  const still = root.dataset.still === "1";                                                // page figée (captures d'écran)
  const reduce = calme || still;

  // 1. Thème : sombre par défaut (c'est un poste de pilotage), clair sur demande.
  const syncIcons = () => {
    const dark = root.dataset.theme === "dark";
    document.querySelectorAll("[data-icon-light]").forEach((e) => (e.hidden = dark));      // la lune : proposée quand on est en clair
    document.querySelectorAll("[data-icon-dark]").forEach((e) => (e.hidden = !dark));      // le soleil : proposé quand on est en sombre
  };
  syncIcons();
  document.querySelectorAll("[data-theme-toggle]").forEach((b) =>
    b.addEventListener("click", () => {
      const next = root.dataset.theme === "dark" ? "light" : "dark";
      root.dataset.theme = next;
      try { localStorage.setItem("theme", next); } catch (e) { /* stockage indisponible : le thème vaut pour cette page seulement */ }
      syncIcons();
      window.dispatchEvent(new CustomEvent("themechange"));
    })
  );

  // 1 bis. Menu latéral : réduit en icônes ou déployé, et le choix est mémorisé.
  document.querySelectorAll("[data-rail-toggle]").forEach((b) => {
    const sync = () => {
      const on = root.classList.contains("rail");
      b.setAttribute("aria-pressed", String(on));
      b.setAttribute("aria-label", on ? "Agrandir le menu" : "Réduire le menu");
      const lbl = b.querySelector(".lbl");
      if (lbl) lbl.textContent = on ? "Agrandir le menu" : "Réduire le menu";
    };
    sync();
    b.addEventListener("click", () => {
      root.classList.toggle("rail");
      try { localStorage.setItem("rail", root.classList.contains("rail") ? "1" : "0"); } catch (e) { /* le choix vaut pour cette page seulement */ }
      sync();
    });
  });

  // 2. Les filtres s'appliquent dès qu'on change une valeur.
  document.querySelectorAll("form[data-autosubmit] select").forEach((s) => s.addEventListener("change", () => s.form.submit()));

  // 3. Comptes de démonstration : un clic remplit le formulaire de connexion.
  const user = document.getElementById("id_username");
  const pass = document.getElementById("id_password");
  document.querySelectorAll(".demo-btn").forEach((b) =>
    b.addEventListener("click", () => {
      if (!user || !pass) return;
      user.value = b.dataset.user;
      pass.value = b.dataset.pass;
      const submit = user.form && user.form.querySelector('button[type="submit"]');
      if (submit) submit.focus();
    })
  );

  // 4. La photo du port s'assombrit en douceur quand on descend : le texte reste lisible, la photo reste là.
  const page = document.body.classList.contains("app");
  if (page && !still) {
    let waiting = false;
    const dim = () => {
      waiting = false;
      const p = Math.min(1, window.scrollY / 560);
      const base = root.dataset.theme === "light" ? 0.04 : 0.1;
      root.style.setProperty("--dim", (base + (0.92 - base) * p).toFixed(3));
    };
    if (calme) root.style.setProperty("--dim", ".78");
    else {
      window.addEventListener("scroll", () => { if (!waiting) { waiting = true; requestAnimationFrame(dim); } }, { passive: true });
      dim();
      window.addEventListener("themechange", dim);
    }
  }

  // 5. Les chiffres clés montent jusqu'à leur valeur, une seule fois, à la première arrivée.
  const seen = root.classList.contains("seen");
  if (!reduce && !seen) {
    document.querySelectorAll(".gauges .gauge-value").forEach((el, k) => {
      const node = el.firstChild;
      if (!node || node.nodeType !== 3) return;
      const text = node.textContent.trim();
      const target = parseFloat(text.replace(/\s/g, "").replace(",", "."));
      if (!isFinite(target)) return;
      const dec = (text.split(",")[1] || "").length;
      const fmt = (v) => v.toLocaleString("fr-FR", { minimumFractionDigits: dec, maximumFractionDigits: dec }).replace(/ /g, " ");
      const t0 = performance.now() + 500 + k * 70, dur = 1200;
      node.textContent = fmt(0);
      const step = (t) => {
        const p = Math.max(0, Math.min(1, (t - t0) / dur));
        node.textContent = fmt(target * (1 - Math.pow(1 - p, 4)));
        if (p < 1) requestAnimationFrame(step); else node.textContent = text;
      };
      requestAnimationFrame(step);
      setTimeout(() => { node.textContent = text; }, 3500);     // filet de sécurité : la vraie valeur s'affiche même si l'animation ne tourne pas (onglet en arrière-plan)
    });
  }
  if (page) { try { sessionStorage.setItem("seen", "1"); } catch (e) { /* sans importance */ } }      // l'entrée en scène n'a lieu qu'une fois par visite, après la connexion
})();
