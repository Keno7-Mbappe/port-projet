"""Projet 05 - Exporte NOTRE entrepôt (04_ETL/project_05_dwh.db) vers le fichier JSON embarqué dans l'application mobile.

Usage (depuis 11_APP_FLUTTER, après le notebook 04_ETL/Etape4_ELT.ipynb) :
    python export_app_data.py
Écrit assets/dashboard_data.json. L'application recalcule les KPI à partir des escales, avec les mêmes formules
que le MART (total sur total), ce qui permet de filtrer hors connexion. L'entrepôt est ouvert en LECTURE SEULE.

La « base de test » de l'écran Règles métier est reconstruite ici : une copie en mémoire de STAGING est abîmée
(une donnée par règle, comme dans la section 3 du notebook ELT), puis les 7 règles de l'enseignant sont rejouées.
"""
import hashlib
import json
import sqlite3
import sys
from datetime import datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
DWH = HERE.parent / "04_ETL" / "project_05_dwh.db"
OUT = HERE / "assets" / "dashboard_data.json"

CRANE_WINDOWS = """
WITH w AS (SELECT crane_id AS crane, call_id, MIN(move_ts) AS debut, MAX(move_ts) AS fin FROM stg_crane_moves GROUP BY crane_id, call_id),
s AS (SELECT crane, call_id, debut, fin, LAG(call_id) OVER p AS prev_call,
             MAX(fin) OVER (PARTITION BY crane ORDER BY debut ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_fin
      FROM w WINDOW p AS (PARTITION BY crane ORDER BY debut))
"""
RULES = {  # règle -> requête qui renvoie (élément, autre élément, détail), sur STAGING
    "BERTH_NO_OVERLAP": """SELECT b.call_id, a.call_id, 'quai ' || a.berth_id || ' : deux escales en même temps' FROM stg_vessel_calls a JOIN stg_vessel_calls b
                           ON b.berth_id = a.berth_id AND a.call_id < b.call_id AND a.berth_start < b.atd AND b.berth_start < a.atd""",
    "VESSEL_NO_OVERLAP": """SELECT b.call_id, a.call_id, 'navire ' || a.vessel_id || ' dans deux escales en même temps' FROM stg_vessel_calls a JOIN stg_vessel_calls b
                            ON b.vessel_id = a.vessel_id AND a.call_id < b.call_id AND a.ata < b.atd AND b.ata < a.atd""",
    "WAITING_EXPLAINED": """SELECT c.call_id, '', 'attente de ' || c.waiting_hours || ' h alors que le quai est libre' FROM stg_vessel_calls c
                            WHERE c.waiting_hours > 0 AND NOT EXISTS (SELECT 1 FROM stg_vessel_calls o WHERE o.berth_id = c.berth_id
                                  AND o.call_id <> c.call_id AND o.berth_start <= c.ata AND o.atd > c.ata)""",
    "LOA_FIT": """SELECT c.call_id, c.vessel_id, 'navire ' || v.loa_m || ' m, quai ' || c.berth_id || ' ' || b.max_loa_m || ' m'
                  FROM stg_vessel_calls c JOIN stg_vessels v ON v.vessel_id = c.vessel_id JOIN stg_berths b ON b.berth_id = c.berth_id WHERE v.loa_m > b.max_loa_m""",
    "CRANE_NO_OVERLAP": CRANE_WINDOWS + "SELECT call_id, prev_call, crane || ' sur deux escales en même temps' FROM s WHERE prev_fin IS NOT NULL AND debut < prev_fin",
    "CRANE_TRANSFER_BUFFER": CRANE_WINDOWS + """SELECT call_id, prev_call, crane || ' : ' || CAST(ROUND((julianday(debut) - julianday(prev_fin)) * 1440) AS INTEGER) || ' min de transfert (15 exigées)'
                                                FROM s WHERE prev_fin IS NOT NULL AND debut >= prev_fin AND (julianday(debut) - julianday(prev_fin)) * 1440 < 15""",
    "CONTAINER_SINGLE_MOVE": "SELECT container_id, MIN(call_id), COUNT(*) || ' mouvements pour ce conteneur' FROM stg_crane_moves GROUP BY container_id HAVING COUNT(*) > 1",
}
TABLE_OF = {"CONTAINER_SINGLE_MOVE": "stg_crane_moves", "CRANE_NO_OVERLAP": "stg_crane_moves", "CRANE_TRANSFER_BUFFER": "stg_crane_moves"}


def rows(con, sql, *a):
    return [dict(r) for r in con.execute(sql, a)]


def base_de_test(src):
    """Copie en mémoire de l'entrepôt, une donnée abîmée par règle, puis les 7 règles rejouées."""
    mem = sqlite3.connect(":memory:")
    src.backup(mem)
    one = lambda sql, *a: mem.execute(sql, a).fetchone()
    x, y = one("""SELECT a.call_id, b.call_id FROM stg_vessel_calls a JOIN stg_vessel_calls b ON b.berth_id <> a.berth_id
                  AND a.berth_start < b.atd AND b.berth_start < a.atd JOIN stg_vessels v ON v.vessel_id = b.vessel_id
                  JOIN stg_berths ba ON ba.berth_id = a.berth_id WHERE v.loa_m <= ba.max_loa_m ORDER BY a.call_id LIMIT 1""")
    mem.execute("UPDATE stg_vessel_calls SET berth_id = (SELECT berth_id FROM stg_vessel_calls WHERE call_id = ?) WHERE call_id = ?", (x, y))
    used = (x, y)
    x, y = one("""SELECT a.call_id, b.call_id FROM stg_vessel_calls a JOIN stg_vessel_calls b ON b.vessel_id <> a.vessel_id AND a.ata < b.atd
                  AND b.ata < a.atd WHERE a.call_id NOT IN (?, ?) AND b.call_id NOT IN (?, ?) ORDER BY a.call_id DESC LIMIT 1""", *used, *used)
    mem.execute("UPDATE stg_vessel_calls SET vessel_id = (SELECT vessel_id FROM stg_vessel_calls WHERE call_id = ?) WHERE call_id = ?", (x, y))
    used = used + (x, y)
    w = one(f"SELECT call_id FROM stg_vessel_calls WHERE waiting_hours = 0 AND call_id NOT IN ({','.join('?' * len(used))}) ORDER BY call_id LIMIT 1", *used)[0]
    mem.execute("UPDATE stg_vessel_calls SET waiting_hours = 3 WHERE call_id = ?", (w,))
    used = used + (w,)
    v = one(f"SELECT vessel_id FROM stg_vessel_calls WHERE call_id NOT IN ({','.join('?' * len(used))}) ORDER BY call_id DESC LIMIT 1", *used)[0]
    mem.execute("UPDATE stg_vessels SET loa_m = 999 WHERE vessel_id = ?", (v,))
    x, y = one("""SELECT a.call_id, b.call_id FROM stg_vessel_calls a JOIN stg_vessel_calls b ON b.call_id > a.call_id
                  AND a.berth_start < b.atd AND b.berth_start < a.atd ORDER BY a.call_id DESC LIMIT 1""")
    crane = one("SELECT crane_id FROM stg_crane_moves WHERE call_id = ? LIMIT 1", x)[0]
    mem.execute("UPDATE stg_crane_moves SET crane_id = ? WHERE call_id = ?", (crane, y))
    cr, q_call, gap = one("""WITH w AS (SELECT crane_id, call_id, MIN(move_ts) AS debut, MAX(move_ts) AS fin FROM stg_crane_moves GROUP BY crane_id, call_id),
        s AS (SELECT crane_id, call_id, debut, LAG(fin) OVER p AS prev_fin FROM w WINDOW p AS (PARTITION BY crane_id ORDER BY debut))
        SELECT crane_id, call_id, (julianday(debut) - julianday(prev_fin)) * 1440 FROM s WHERE prev_fin IS NOT NULL ORDER BY 3 DESC LIMIT 1""")
    mem.execute("UPDATE stg_crane_moves SET move_ts = datetime(move_ts, ? || ' minutes') WHERE call_id = ? AND crane_id = ?", (f"-{gap - 10:.3f}", q_call, cr))
    c1 = one("SELECT container_id FROM stg_crane_moves WHERE move_id = 1")[0]
    mem.execute("UPDATE stg_crane_moves SET container_id = ? WHERE move_id = 2", (c1,))
    lines = []
    for rule, sql in RULES.items():
        for item, other, detail in mem.execute(sql):
            lines.append({"rule": rule, "kind": "Violation", "tbl": TABLE_OF.get(rule, "stg_vessel_calls"), "item": str(item), "other": str(other or ""), "detail": detail})
    mem.close()
    return {"status": "FAILED", "lines": sorted(lines, key=lambda l: (l["rule"], l["item"]))}


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    con = sqlite3.connect(DWH.as_uri() + "?mode=ro", uri=True)
    con.row_factory = sqlite3.Row
    run = rows(con, "SELECT * FROM etl_run WHERE status = 'SUCCESS' ORDER BY started_at DESC LIMIT 1")[0]
    rid = run["run_id"]
    raw_lot = con.execute("SELECT MAX(_run_id) FROM raw_vessel_calls").fetchone()[0]
    load_date = con.execute("SELECT substr(MAX(ingested_at), 1, 10) FROM etl_file WHERE run_id = ?", (raw_lot,)).fetchone()[0]
    # empreinte du MART : identique tant que les données ne changent pas (même idée que la signature de CORE dans le notebook)
    mart = con.execute("SELECT * FROM mart_call_kpi ORDER BY call_id").fetchall()
    empreinte = hashlib.md5("\n".join("|".join(map(str, tuple(r))) for r in mart).encode()).hexdigest()[:16]
    metric = dict(con.execute("SELECT metric, value FROM etl_metric WHERE run_id = ?", (rid,)).fetchall())

    calls = rows(con, """
        SELECT k.call_id AS id, v.vessel_name AS vessel, k.vessel_type AS type, k.loa_m AS loa, k.service_code AS service,
               k.berth_id AS berth, k.month_num AS month, k.ata, k.berth_start AS bs, k.atd,
               k.waiting_hours AS wait, k.berth_hours AS quay, k.n_moves AS moves, k.n_cranes AS cranes, r._row_no AS row
        FROM mart_call_kpi k
        JOIN dim_vessel v ON v.vessel_id = k.vessel_id
        JOIN raw_vessel_calls r ON r.call_id = k.call_id AND r._run_id = ?
        ORDER BY k.berth_start""", raw_lot)
    trace = {r["call_id"]: r for r in rows(con, """SELECT call_id, MIN(_row_no) AS first, MAX(_row_no) AS last FROM raw_crane_moves
                                                   WHERE _run_id = ? GROUP BY call_id""", raw_lot)}
    cranes = {}
    for r in con.execute("""SELECT DISTINCT m.call_id, c.crane_id FROM fact_crane_move m JOIN dim_crane c ON c.crane_key = m.crane_key ORDER BY 1, 2"""):
        cranes.setdefault(r["call_id"], []).append(r["crane_id"])
    for c in calls:
        t = trace[c["id"]]
        c.update(mrow=[t["first"], t["last"]], parts=[f"load_date={load_date}"], qc=cranes[c["id"]])

    dq = rows(con, "SELECT check_id, description, expected, observed, status, severity FROM etl_dq_result WHERE run_id = ? ORDER BY rowid", rid)
    data = {
        "meta": {"generated_at": datetime.now().isoformat(timespec="seconds"), "run_id": rid, "started_at": run["started_at"],
                 "status": "OK" if run["status"] == "SUCCESS" else run["status"], "hash": empreinte, "duration_s": round(run["duration_s"], 1),
                 "rows_raw": int(metric.get("raw_rows_total", 0)), "rows_rejected": int(metric.get("rejects_total", 0)),
                 "period_hours": con.execute("SELECT (julianday(MAX(atd)) - julianday(MIN(berth_start))) * 24 FROM mart_call_kpi").fetchone()[0],
                 "margin_loa_m": metric.get("margin_loa_min_m"), "margin_crane_min": metric.get("margin_crane_transfer_min")},
        "calls": calls,
        "berths": rows(con, """SELECT b.berth_id AS id, d.max_loa_m AS max_loa, b.occupation_pct AS occupancy, b.part_en_attente_pct AS waiting
                               FROM mart_berth_occupancy b JOIN dim_berth d ON d.berth_id = b.berth_id ORDER BY 1"""),
        "hours": [r["n"] for r in rows(con, """SELECT COUNT(*) AS n FROM fact_crane_move GROUP BY CAST(strftime('%H', move_ts) AS INTEGER)
                                                ORDER BY CAST(strftime('%H', move_ts) AS INTEGER)""")],
        "cranes": rows(con, """WITH w AS (SELECT c.crane_id, m.call_id, COUNT(*) AS n, (julianday(MAX(m.move_ts)) - julianday(MIN(m.move_ts))) * 24 AS h
                                         FROM fact_crane_move m JOIN dim_crane c ON c.crane_key = m.crane_key GROUP BY 1, 2)
                               SELECT crane_id AS id, SUM(n) AS moves, COUNT(*) AS calls, ROUND(SUM(n) / SUM(h), 2) AS rate FROM w GROUP BY 1 ORDER BY 1"""),
        # les 29 contrôles du pipeline : C1 à C19, dont les 7 règles métier de l'enseignant (C13 à C19)
        "rules": [{"id": d["check_id"], "name": d["description"], "action": d["severity"], "checked": d["expected"],
                   "failed": 0 if d["status"] == "OK" else 1} for d in dq],
        # la réconciliation entre couches : C1 à C12
        "checks": [{"name": d["description"], "expected": d["expected"], "actual": d["observed"], "status": d["status"]}
                   for d in dq if not d["check_id"].startswith(("C13", "C14", "C15", "C16", "C17", "C18", "C19"))],
        "runs": rows(con, """SELECT run_id AS id, started_at, ROUND(duration_s, 1) AS duration_s,
                                    CASE status WHEN 'SUCCESS' THEN 'OK' ELSE status END AS status, source_mode AS hash
                             FROM etl_run ORDER BY started_at DESC LIMIT 5"""),
        "test": base_de_test(con),
    }
    con.close()
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"assets/{OUT.name} : {len(calls)} escales, {len(data['rules'])} contrôles, {len(data['test']['lines'])} violations dans la base de test, "
          f"{OUT.stat().st_size // 1024} Ko")


if __name__ == "__main__":
    main()
