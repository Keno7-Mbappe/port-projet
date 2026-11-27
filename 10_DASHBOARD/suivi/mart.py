"""Accès au Data Warehouse : LECTURE SEULE.

Règle de sécurité du projet (étape 6) : un consommateur lit le MART et ne peut rien y écrire.
La connexion est ouverte avec `mode=ro` : une écriture est refusée par la base elle-même (voir tests.py).
Toutes les requêtes sont paramétrées (jamais de texte de l'utilisateur collé dans le SQL).

Définitions des KPI (catalogue de l'étape 7) : les ratios se calculent TOTAL SUR TOTAL, jamais en moyenne de ratios.
"""
import re
import sqlite3
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

from django.conf import settings

MOIS = ["", "janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]


def connect():
    """Connexion au MART en lecture seule."""
    uri = Path(settings.DWH_PATH).resolve().as_uri() + "?mode=ro"
    con = sqlite3.connect(uri, uri=True)
    con.row_factory = sqlite3.Row
    return con


def _rows(sql, params=()):
    con = connect()
    try:
        return [dict(r) for r in con.execute(sql, params).fetchall()]
    finally:
        con.close()


def _one(sql, params=()):
    rows = _rows(sql, params)
    return rows[0] if rows else {}


# ----------------------------------------------------------------------------- filtres
@dataclass(frozen=True)
class Filtres:
    service: str | None = None
    quai: str | None = None
    mois: int | None = None

    def where(self, alias=""):
        parts, params = [], []
        if self.service:
            parts.append(f"{alias}service_code = ?")
            params.append(self.service)
        if self.quai:
            parts.append(f"{alias}berth_id = ?")
            params.append(self.quai)
        if self.mois:
            parts.append(f"{alias}month_num = ?")
            params.append(self.mois)
        return (" WHERE " + " AND ".join(parts)) if parts else "", params

    def actifs(self):
        return {k: v for k, v in (("service", self.service), ("quai", self.quai), ("mois", self.mois)) if v}


def options():
    """Valeurs possibles des filtres, lues dans le MART (donc toujours à jour)."""
    return {
        "services": [r["service_code"] for r in _rows("SELECT DISTINCT service_code FROM mart_call_kpi ORDER BY 1")],
        "quais": [r["berth_id"] for r in _rows("SELECT DISTINCT berth_id FROM mart_call_kpi ORDER BY 1")],
        "mois": [{"num": r["month_num"], "nom": MOIS[r["month_num"]]} for r in _rows("SELECT DISTINCT month_num FROM mart_call_kpi ORDER BY 1")],
    }


def lire_filtres(get, opts):
    """Lit les filtres de l'URL ; toute valeur inconnue est ignorée (jamais d'erreur, jamais d'injection)."""
    service = get.get("service") if get.get("service") in opts["services"] else None
    quai = get.get("quai") if get.get("quai") in opts["quais"] else None
    try:
        mois = int(get.get("mois"))
    except (TypeError, ValueError):
        mois = None
    mois = mois if mois in [m["num"] for m in opts["mois"]] else None
    return Filtres(service, quai, mois)


# ----------------------------------------------------------------------------- KPI et graphiques
def indicateurs(f):
    w, p = f.where()
    return _one(f"""
        SELECT COUNT(*) AS escales, COALESCE(SUM(n_moves), 0) AS mouvements,
               AVG(waiting_hours) AS attente, AVG(berth_hours) AS quai, AVG(turnaround_hours) AS rotation,
               SUM(n_moves) * 1.0 / NULLIF(SUM(berth_hours), 0) AS mph,
               SUM(n_moves) * 1.0 / NULLIF(SUM(n_cranes * berth_hours), 0) AS mpc,
               SUM(waited) * 100.0 / NULLIF(COUNT(*), 0) AS part_attente,
               SUM(waiting_hours) * 1.0 / NULLIF(SUM(waited), 0) AS attente_si
        FROM mart_call_kpi{w}""", p)


def productivite_par_service(f):
    w, p = f.where()
    return _rows(f"""SELECT service_code AS service, COUNT(*) AS escales, SUM(n_moves) * 1.0 / SUM(berth_hours) AS mph,
                            SUM(n_moves) * 1.0 / SUM(n_cranes * berth_hours) AS mpc, AVG(n_cranes) AS grues
                     FROM mart_call_kpi{w} GROUP BY service_code ORDER BY mph DESC""", p)


def evolution_mensuelle(f):
    w, p = f.where()
    rows = _rows(f"""SELECT month_num AS mois, COUNT(*) AS escales, SUM(n_moves) * 1.0 / SUM(berth_hours) AS mph,
                            AVG(waiting_hours) AS attente
                     FROM mart_call_kpi{w} GROUP BY month_num ORDER BY month_num""", p)
    for r in rows:
        r["nom"] = MOIS[r["mois"]]
    return rows


def distribution_attente(f):
    w, p = f.where()
    got = {r["h"]: r["n"] for r in _rows(f"SELECT waiting_hours AS h, COUNT(*) AS n FROM mart_call_kpi{w} GROUP BY waiting_hours", p)}
    hmax = max(got) if got else 0
    return [{"h": h, "n": got.get(h, 0)} for h in range(0, max(hmax, 8) + 1)]


def occupation_quais():
    """Occupation de chaque quai sur TOUTE la période (le MART ne la détaille pas par mois), et part de ses escales qui attendent."""
    return _rows("""SELECT berth_id AS quai, escales, occupation_pct AS occupation, part_en_attente_pct AS part_attente,
                           attente_totale_h * 1.0 / NULLIF(escales_en_attente, 0) AS attente_si_attente
                    FROM mart_berth_occupancy ORDER BY berth_id""")


def par_nombre_de_grues(f):
    """Le levier principal : une, deux ou trois grues affectées à l'escale."""
    w, p = f.where()
    return _rows(f"""SELECT n_cranes AS grues, COUNT(*) AS escales, AVG(n_moves) AS mouvements, AVG(berth_hours) AS quai,
                            SUM(n_moves) * 1.0 / SUM(berth_hours) AS mph, SUM(n_moves) * 1.0 / SUM(n_cranes * berth_hours) AS mpc
                     FROM mart_call_kpi{w} GROUP BY n_cranes ORDER BY n_cranes""", p)


def quai_libre(f):
    """À l'arrivée du navire, une autre escale occupait-elle déjà le même quai ? Et l'attente qui a suivi."""
    w, p = f.where("c.")
    rows = _rows(f"""
        SELECT c.waiting_hours AS attente,
               EXISTS (SELECT 1 FROM mart_call_kpi o WHERE o.berth_id = c.berth_id AND o.call_id <> c.call_id
                       AND o.berth_start <= c.ata AND o.atd > c.ata) AS occupe
        FROM mart_call_kpi c{w}""", p)
    out = {}
    for label, flag in (("libre", 0), ("occupe", 1)):
        sel = [r["attente"] for r in rows if r["occupe"] == flag]
        out[label] = {"escales": len(sel), "attente": (sum(sel) / len(sel)) if sel else None}
    out["total"] = len(rows)
    out["part_libre"] = (100.0 * out["libre"]["escales"] / len(rows)) if rows else None
    return out


def plan_des_quais(f):
    """Une ligne par escale (arrivée, accostage, départ, attente) : de quoi dessiner le plan des quais. Aucun numéro de conteneur."""
    w, p = f.where()
    return _rows(f"""SELECT call_id AS id, berth_id AS quai, service_code AS service, ata, berth_start AS debut, atd AS fin,
                            waiting_hours AS attente, berth_hours AS a_quai, n_moves AS mouvements, n_cranes AS grues
                     FROM mart_call_kpi{w} ORDER BY berth_id, berth_start""", p)


def escales_longues(f, n=10):
    w, p = f.where()
    return _rows(f"""SELECT call_id, service_code AS service, berth_id AS quai, month_num AS mois, waiting_hours AS attente, berth_hours AS a_quai,
                            n_moves AS mouvements, n_cranes AS grues
                     FROM mart_call_kpi{w} ORDER BY waiting_hours DESC, call_id LIMIT {int(n)}""", p)


# ----------------------------------------------------------------------------- pilotage (qualité, fraîcheur)
def derniere_execution_reussie():
    return _one("SELECT * FROM etl_run WHERE status = 'SUCCESS' ORDER BY started_at DESC LIMIT 1")


def executions(limit=10):
    return _rows(f"SELECT run_id, started_at, duration_s, status, source_mode, note FROM etl_run ORDER BY started_at DESC LIMIT {int(limit)}")


def controles(run_id):
    return _rows("""SELECT check_id, description, expected, observed, status, severity FROM etl_dq_result WHERE run_id = ? ORDER BY rowid""", (run_id,))


def metriques(run_id):
    return {r["metric"]: r["value"] for r in _rows("SELECT metric, value FROM etl_metric WHERE run_id = ?", (run_id,))}


def sla():
    """Engagements de service mesurés dans le journal (mêmes cibles que l'étape 6)."""
    last = derniere_execution_reussie()
    if not last:
        return {"lignes": [], "run": None}
    m = metriques(last["run_id"])
    age_h = (datetime.now() - datetime.strptime(last["finished_at"], "%Y-%m-%d %H:%M:%S")).total_seconds() / 3600
    dmax = _one("SELECT MAX(duration_s) AS d FROM etl_run WHERE status = 'SUCCESS'")["d"] or 0
    echecs = _one("SELECT COUNT(*) AS n FROM etl_dq_result WHERE run_id = ? AND status NOT IN ('OK', 'SIGNALEMENT')", (last["run_id"],))["n"]
    ok = lambda b: "OK" if b else "DÉPASSÉ"
    lignes = [
        {"engagement": "Fraîcheur du MART (âge du dernier chargement réussi)", "cible": "≤ 24 h", "mesure": f"{age_h:.1f} h", "statut": ok(age_h <= 24)},
        {"engagement": "Durée du pipeline", "cible": "≤ 5 min", "mesure": f"{dmax:.1f} s au plus", "statut": ok(dmax <= 300)},
        {"engagement": "Taux de rejet", "cible": "≤ 1 %", "mesure": f"{100 * m.get('reject_rate', 0):.1f} %", "statut": ok(m.get("reject_rate", 0) <= 0.01)},
        {"engagement": "Écart de réconciliation", "cible": "0", "mesure": str(int(m.get("dq_alerts", 0))), "statut": ok(m.get("dq_alerts", 0) == 0)},
        {"engagement": "Contrôles de qualité en échec", "cible": "0", "mesure": str(echecs), "statut": ok(echecs == 0)},
    ]
    return {"lignes": lignes, "run": last, "age_h": age_h}


# ----------------------------------------------------------------------------- zones CONFIDENTIELLES (équipe data uniquement)
# Les 7 règles métier de l'enseignant : (contrôle du pipeline, règle, ce qu'elle exige, marge de sécurité mesurée par le pipeline)
REGLES = [
    ("C13", "BERTH_NO_OVERLAP", "Un quai n'accueille qu'un navire à la fois", lambda m: f"écart minimal entre deux escales d'un même quai : {m.get('margin_berth_gap_min_h', 0):.1f} h".replace(".", ",")),
    ("C14", "VESSEL_NO_OVERLAP", "Un navire n'a pas deux escales en même temps", lambda m: "—"),
    ("C15", "LOA_FIT", "Un navire est plus court que son quai", lambda m: f"{m.get('margin_loa_min_m', 0):.0f} m d'écart pour le navire le plus long"),
    ("C16", "CRANE_NO_OVERLAP", "Une grue n'est pas sur deux escales en même temps", lambda m: "—"),
    ("C17", "CONTAINER_SINGLE_MOVE", "Un conteneur n'a qu'un mouvement (choix pédagogique du jeu de données)", lambda m: "—"),
    ("C18", "WAITING_EXPLAINED", "Une attente n'existe que si le quai est occupé à l'arrivée", lambda m: "—"),
    ("C19", "CRANE_TRANSFER_BUFFER", "Au moins 15 minutes de transfert entre deux postes d'une grue", lambda m: f"transfert minimal observé : {m.get('margin_crane_transfer_min', 0):.0f} min"),
]


def anomalies(regle=None):
    """Résultat des 7 règles métier du dernier chargement + détail des violations (vide tant que les règles sont respectées)."""
    last = derniere_execution_reussie()
    if not last:
        return {"regles": [], "lignes": []}
    ctl = {c["check_id"]: c for c in controles(last["run_id"])}
    m = metriques(last["run_id"])
    regles = []
    for cid, nom, texte, marge in REGLES:
        c = ctl.get(cid, {})
        regles.append({"id": cid, "regle": nom, "texte": texte, "gravite": c.get("severity", "—"), "statut": c.get("status", "—"),
                       "violations": c.get("observed", "—"), "marge": marge(m)})
    sql, params = "SELECT rule_id AS regle, severity AS gravite, entity_id AS element, related_id AS autre, detail FROM dq_issue WHERE run_id = ?", [last["run_id"]]
    if regle in {r["regle"] for r in regles}:
        sql += " AND rule_id = ?"
        params.append(regle)
    return {"regles": regles, "lignes": _rows(sql + " ORDER BY rule_id, entity_id LIMIT 300", params), "run": last}


def escale_exemple():
    """L'escale qui a le plus attendu : un exemple parlant pour la traçabilité."""
    return _one("SELECT call_id FROM mart_call_kpi ORDER BY waiting_hours DESC, call_id LIMIT 1").get("call_id", "CALL00001")


CALL_RE = re.compile(r"^CALL\d{5}$")


def tracabilite(call_id):
    """MART -> CORE -> RAW -> fichier HDFS d'origine, pour une escale."""
    if not CALL_RE.match(call_id or ""):
        return None
    mart = _one("SELECT * FROM mart_call_kpi WHERE call_id = ?", (call_id,))
    if not mart:
        return None
    core = _one("SELECT call_key, vessel_key, berth_key, etl_run_id FROM fact_vessel_call WHERE call_id = ?", (call_id,))
    raw = _one("""SELECT _run_id AS run_id, _source_uri AS fichier, _file_md5 AS signature, _row_no AS ligne, _ingested_at AS charge_le
                  FROM raw_vessel_calls WHERE call_id = ? ORDER BY _ingested_at DESC LIMIT 1""", (call_id,))
    return {"mart": mart, "core": core, "raw": raw}
