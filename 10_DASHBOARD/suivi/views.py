from datetime import datetime

from django.http import JsonResponse
from django.shortcuts import redirect, render
from django.utils.html import format_html

from . import mart
from .access import tous_roles, zone_confidentielle


def fr(x, nd=2):
    """Nombre à la française : 1 234,56 (espace fine insécable)."""
    return f"{x:,.{nd}f}".replace(",", " ").replace(".", ",")


# (clé, libellé, icône, unité, décimales, « mieux » quand la valeur est plus : bas / haut / None, mise en avant)
TUILES = [
    ("escales", "Escales analysées", "anchor", "", 0, None, False),
    ("attente", "Waiting hours", "timer", "h", 2, "bas", False),
    ("quai", "Berth hours", "clock", "h", 2, "bas", False),
    ("rotation", "Turnaround vessel", "route", "h", 2, "bas", False),
    ("mph", "Moves per hour", "gauge", "", 2, "haut", False),
    ("mpc", "Moves per crane", "activity", "", 2, "haut", False),
    ("part_attente", "Escales qui attendent", "alert", "%", 0, "bas", True),
    ("attente_si", "Attente quand il y en a une", "timer", "h", 1, "bas", True),
]
HINTS = {
    "attente": "attente moyenne avant accostage", "quai": "temps moyen passé à quai", "rotation": "temps total au port : attente + quai",
    "mph": "mouvements par heure à quai (total ÷ total)", "mpc": "mouvements par grue et par heure à quai",
    "part_attente": "les autres accostent sans attendre", "attente_si": "attente moyenne parmi les escales qui attendent",
}


def _delta(valeur, ref, sens, dec):
    """Écart par rapport à l'ensemble : une flèche ET un signe (jamais la couleur seule)."""
    if valeur is None or ref is None:
        return None
    d = valeur - ref
    if abs(d) < 0.5 * 10 ** (-dec):
        return {"tone": "neutral", "icon": "minus", "texte": "= ensemble"}
    tone = "neutral" if sens is None else ("good" if (d < 0) == (sens == "bas") else "bad")
    return {"tone": tone, "icon": "up" if d > 0 else "down", "texte": f"{'+' if d > 0 else '−'}{fr(abs(d), dec)} vs ensemble"}


def _fraicheur(run):
    if not run or not run.get("finished_at"):
        return None
    age = datetime.now() - datetime.strptime(run["finished_at"], "%Y-%m-%d %H:%M:%S")
    h = age.total_seconds() / 3600
    texte = f"{int(age.total_seconds() // 60)} min" if h < 1 else (f"{int(h)} h" if h < 48 else f"{int(h // 24)} j")
    return {"texte": texte, "tard": h > 24}


def _contenu_tableau(f):
    """Tout ce qu'affiche le tableau de bord pour un jeu de filtres (réutilisé par l'API JSON de l'application mobile)."""
    ind = mart.indicateurs(f)
    ens = mart.indicateurs(mart.Filtres())
    donnees = {
        "services": mart.productivite_par_service(f), "mensuel": mart.evolution_mensuelle(f), "attente": mart.distribution_attente(f),
        "occupation": mart.occupation_quais(), "quai_libre": mart.quai_libre(f), "grues": mart.par_nombre_de_grues(f), "mph_ensemble": ens.get("mph"),
    }
    return ind, ens, donnees


def accueil(request):
    return redirect("tableau_de_bord")


@tous_roles
def tableau_de_bord(request):
    """KPI et graphiques lus dans le MART (zone INTERNE : aucun numéro de conteneur)."""
    opts = mart.options()
    f = mart.lire_filtres(request.GET, opts)
    ind, ens, donnees = _contenu_tableau(f)
    ql = donnees["quai_libre"]
    vals = ind
    filtre = bool(f.actifs())
    ref_ind = ens if filtre else None
    ref = ref_ind if filtre else {}

    tuiles = []
    for cle, libelle, icone, unite, dec, sens, alt in TUILES:
        if cle == "escales":
            hint = f"{fr(ind.get('mouvements') or 0, 0)} mouvements de grue" + (f" · sur {ref_ind['escales']} escales au total" if filtre else "")
            delta = None
        else:
            hint, delta = HINTS[cle], (_delta(vals.get(cle), ref.get(cle), sens, dec) if filtre else None)
        tuiles.append({"label": libelle, "icon": icone, "unit": unite, "dec": dec, "value": vals.get(cle), "hint": hint, "delta": delta, "alt": alt})

    lectures, services, grues = [], donnees["services"], donnees["grues"]
    if len(grues) >= 2:
        a, b = grues[0], grues[-1]
        lectures.append({"icon": "gauge", "titre": "Le nombre de grues fait la productivité", "texte": format_html(
            "Avec <b>{} grue</b> : {} mouvements par heure. Avec <b>{} grues</b> : {}. Par grue, la cadence reste voisine de <b>{}</b>.",
            a["grues"], fr(a["mph"], 1), b["grues"], fr(b["mph"], 1), fr(ind["mpc"], 1))})
    elif len(services) >= 2:
        haut, bas = services[0], services[-1]
        lectures.append({"icon": "activity", "titre": "Les services se valent, à grues égales", "texte": format_html(
            "<b>{}</b> ({}) devant <b>{}</b> ({}) par heure à quai, mais {} contre {} par grue : l'écart vient surtout du nombre de grues reçues.",
            haut["service"], fr(haut["mph"], 1), bas["service"], fr(bas["mph"], 1), fr(haut["mpc"], 1), fr(bas["mpc"], 1))})
    elif services:
        lectures.append({"icon": "gauge", "titre": "Productivité du service", "texte": format_html(
            "<b>{}</b> : <b>{}</b> mouvements par heure à quai sur {} escales.", services[0]["service"], fr(services[0]["mph"]), services[0]["escales"])})
    if ind.get("escales"):
        if ind.get("attente_si") is not None:
            lectures.append({"icon": "alert", "alt": True, "titre": "La moyenne cache deux situations", "texte": format_html(
                "<b>{} %</b> des escales attendent, en moyenne <b>{} h</b> ; les autres accostent tout de suite. L'attente moyenne de toutes les escales n'est que de <b>{} h</b>.",
                fr(ind["part_attente"], 0), fr(ind["attente_si"], 1), fr(ind["attente"]))})
        else:
            lectures.append({"icon": "check", "titre": "Aucune attente", "texte": format_html("Aucune des <b>{}</b> escales sélectionnées n'a attendu avant d'accoster.", ind["escales"])})
        lib, occ = ql["libre"], ql["occupe"]
        lectures.append({"icon": "check", "titre": "Le quai était-il libre ?", "texte": format_html(
            "À l'arrivée, le quai était libre dans <b>{} %</b> des cas ({} escales). Attente ensuite : <b>{} h</b> (libre) contre <b>{} h</b> (occupé).",
            fr(ql["part_libre"], 0), lib["escales"], fr(lib["attente"], 1) if lib["attente"] is not None else "—", fr(occ["attente"], 1) if occ["attente"] is not None else "—")})

    if not ind.get("escales"):
        phrase = None
    elif ind.get("attente_si") is not None:
        phrase = format_html("Sur <b>{}</b> escales, <b>{} %</b> ont attendu un quai occupé : <b>{} h</b> en moyenne. Les autres ont accosté sans attendre.",
                             ind["escales"], fr(ind["part_attente"], 0), fr(ind["attente_si"], 1))
    else:
        phrase = format_html("Aucune des <b>{}</b> escales retenues n'a attendu avant d'accoster.", ind["escales"])
    plan = {"escales": mart.plan_des_quais(f), "quais": [f.quai] if f.quai else opts["quais"], "mois": f.mois}

    aria = {}
    if services:
        aria["service"] = f"Barres horizontales : productivité par service, de {services[0]['service']} ({fr(services[0]['mph'])}) à {services[-1]['service']} ({fr(services[-1]['mph'])}) mouvements par heure."
    if donnees["mensuel"]:
        m = donnees["mensuel"]
        aria["mensuel"] = f"Courbe : productivité par mois, de {fr(min(x['mph'] for x in m))} à {fr(max(x['mph'] for x in m))} mouvements par heure."
        aria["escales"] = f"Barres : de {min(x['escales'] for x in m)} à {max(x['escales'] for x in m)} escales par mois."

    aria["plan"] = (f"Plan des quais : {len(plan['escales'])} escales sur {len(plan['quais'])} quai(s), une barre par escale, "
                    f"orange pendant l'attente et turquoise à quai. Le détail est dans les tableaux de données et la liste des escales les plus attendues.")
    return render(request, "suivi/dashboard.html", {"phrase": phrase, "plan": plan,
        "page": "tableau", "classification": "interne", "opts": opts, "filtres": f, "tuiles": tuiles, "ind": ind, "donnees": donnees, "lectures": lectures, "aria": aria,
        "longues": mart.escales_longues(f), "run": mart.derniere_execution_reussie(), "fraicheur": _fraicheur(mart.derniere_execution_reussie()),
        "chips": [{"label": "Service", "value": f.service}, {"label": "Quai", "value": f.quai}, {"label": "Mois", "value": mart.MOIS[f.mois] if f.mois else None}],
    })


@tous_roles
def qualite(request):
    """Fraîcheur, SLA et résultat des contrôles : la synthèse du pilotage (zone INTERNE)."""
    s = mart.sla()
    run = s["run"]
    controles = mart.controles(run["run_id"]) if run else []
    n_ok, n_alerte = sum(c["status"] == "OK" for c in controles), sum(c["status"] == "ALERTE" for c in controles)
    bloquants_en_alerte = [c for c in controles if c["severity"] == "Bloquante" and c["status"] == "ALERTE"]
    par_gravite = []                                    # contrôles réussis, par gravité
    for nom in ("Bloquante", "Haute"):
        du_niveau = [c for c in controles if c["severity"] == nom and c["status"] in ("OK", "ALERTE")]
        if du_niveau:
            reussis = sum(c["status"] == "OK" for c in du_niveau)
            par_gravite.append({"nom": nom, "ok": reussis, "total": len(du_niveau), "pct": round(100 * reussis / len(du_niveau))})
    return render(request, "suivi/qualite.html", {
        "page": "qualite", "classification": "interne", "sla": s["lignes"], "run": run, "controles": controles, "n_ok": n_ok, "n_alerte": n_alerte,
        "par_gravite": par_gravite, "porte_ouverte": not bloquants_en_alerte,
        "ok_pct": round(100 * n_ok / (n_ok + n_alerte)) if (n_ok + n_alerte) else 0, "executions": mart.executions(), "fraicheur": _fraicheur(run),
    })


@zone_confidentielle
def anomalies(request):
    """Les 7 règles métier et leurs violations : une violation peut citer un numéro de conteneur, donc CONFIDENTIEL (équipe data uniquement)."""
    regle = request.GET.get("regle")
    return render(request, "suivi/anomalies.html", {"page": "anomalies", "classification": "confidentiel", "regle": regle, **mart.anomalies(regle)})


@zone_confidentielle
def tracabilite(request):
    """Lineage d'une escale : MART -> CORE -> RAW -> fichier HDFS (zones CONFIDENTIELLES)."""
    exemple = mart.escale_exemple()
    call_id = (request.GET.get("call_id") or exemple).strip().upper()
    trace = mart.tracabilite(call_id)
    return render(request, "suivi/tracabilite.html", {"page": "tracabilite", "classification": "confidentiel", "call_id": call_id,
                                                       "trace": trace, "introuvable": trace is None, "exemple": exemple})


@tous_roles
def api_tableau(request):
    """Les mêmes chiffres que le tableau de bord, en JSON (zone INTERNE, aucun conteneur) : c'est ce que lirait l'application mobile en production."""
    f = mart.lire_filtres(request.GET, mart.options())
    ind, _ens, donnees = _contenu_tableau(f)
    return JsonResponse({"filtres": f.actifs(), "indicateurs": ind, **donnees})
