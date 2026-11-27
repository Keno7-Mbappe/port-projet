"""Tests du tableau de bord : ce qu'on affirme en soutenance (accès par rôle, lecture seule, KPI justes) est vérifié ici.

Lancer :  python manage.py test
Ils lisent le vrai Data Warehouse de l'étape 4 (project_05_dwh.db) : l'exécuter d'abord si le fichier est absent.
"""
import sqlite3

from django.core.management import call_command
from django.test import TestCase
from django.urls import reverse

from . import mart


class TableauDeBordTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        call_command("creer_comptes_demo", verbosity=0)

    def connecte(self, nom, mdp):
        self.assertTrue(self.client.login(username=nom, password=mdp), f"connexion impossible pour {nom}")

    # --- authentification --------------------------------------------------------------------------
    def test_connexion_obligatoire(self):
        for nom in ("tableau_de_bord", "qualite", "anomalies", "tracabilite", "api_tableau"):
            r = self.client.get(reverse(nom))
            self.assertEqual(r.status_code, 302, nom)
            self.assertIn("/connexion/", r["Location"], nom)

    def test_mauvais_mot_de_passe(self):
        self.assertFalse(self.client.login(username="direction", password="faux"))

    # --- les KPI affichés sont ceux du MART (et de l'étape 7) --------------------------------------
    def test_kpi_identiques_au_mart(self):
        self.connecte("direction", "Direction2026")
        ind = self.client.get(reverse("tableau_de_bord")).context["ind"]
        self.assertEqual(ind["escales"], 260)
        self.assertEqual(ind["mouvements"], 122884)
        self.assertAlmostEqual(ind["attente"], 0.89, places=2)
        self.assertAlmostEqual(ind["quai"], 23.42, places=2)
        self.assertAlmostEqual(ind["rotation"], 24.32, places=2)
        self.assertAlmostEqual(ind["mph"], 20.18, places=2)         # total sur total, pas 17,95
        self.assertAlmostEqual(ind["mpc"], 10.45, places=2)         # par grue et par heure
        self.assertAlmostEqual(ind["part_attente"], 20.0, places=1)   # 52 escales sur 260 attendent
        self.assertAlmostEqual(ind["attente_si"], 4.46, places=2)

    def test_filtre_par_service(self):
        self.connecte("analyste", "Analyste2026")
        ctx = self.client.get(reverse("tableau_de_bord"), {"service": "GULF"}).context
        self.assertEqual([s["service"] for s in ctx["donnees"]["services"]], ["GULF"])
        self.assertAlmostEqual(ctx["ind"]["mph"], 17.91, places=2)

    def test_filtre_invalide_ignore(self):
        self.connecte("direction", "Direction2026")
        r = self.client.get(reverse("tableau_de_bord"), {"service": "'; DROP TABLE mart_call_kpi; --", "mois": "abc", "quai": "Z9"})
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.context["ind"]["escales"], 260)            # filtres inconnus : ignorés
        self.assertEqual(mart.indicateurs(mart.Filtres())["escales"], 260)

    def test_quai_libre_a_l_arrivee(self):
        self.connecte("direction", "Direction2026")
        q = self.client.get(reverse("tableau_de_bord")).context["donnees"]["quai_libre"]
        self.assertEqual((q["libre"]["escales"], q["occupe"]["escales"]), (208, 52))       # étape 7 : 80 % de quais libres ; l'attente n'existe que si le quai est occupé
        self.assertAlmostEqual(q["libre"]["attente"], 0.0, places=6)
        self.assertAlmostEqual(q["occupe"]["attente"], 4.46, places=2)

    def test_nombre_de_grues(self):
        self.connecte("direction", "Direction2026")
        g = self.client.get(reverse("tableau_de_bord")).context["donnees"]["grues"]
        self.assertEqual([(x["grues"], x["escales"]) for x in g], [(1, 103), (2, 129), (3, 28)])
        self.assertAlmostEqual(g[0]["mph"], 10.68, places=1)

    def test_plan_des_quais(self):
        """Le plan des quais lit une ligne par escale dans le MART : 260 escales sur 4 quais, sans numéro de conteneur ; un filtre le réduit."""
        plan = mart.plan_des_quais(mart.Filtres())
        self.assertEqual(len(plan), 260)
        self.assertEqual(sorted({e["quai"] for e in plan}), ["B1", "B2", "B3", "B4"])
        self.assertEqual(len(mart.plan_des_quais(mart.Filtres(quai="B4"))), 78)
        self.assertTrue(all(e["debut"] >= e["ata"] and e["fin"] > e["debut"] for e in plan))      # arrivée <= accostage < départ
        self.assertNotIn("CONT0", str(plan))

    def test_phrase_du_bandeau(self):
        """La phrase du bandeau résume les chiffres : 52 escales sur 260 (20 %) ont attendu, 4,5 h en moyenne."""
        self.connecte("direction", "Direction2026")
        r = self.client.get(reverse("tableau_de_bord"))
        self.assertContains(r, "ont attendu un quai occupé")
        self.assertEqual(r.context["plan"]["mois"], None)
        self.assertEqual(len(r.context["plan"]["escales"]), 260)

    def test_api_json(self):
        self.connecte("analyste", "Analyste2026")
        d = self.client.get(reverse("api_tableau"), {"quai": "B4"}).json()
        self.assertEqual(d["filtres"], {"quai": "B4"})
        self.assertEqual(d["indicateurs"]["escales"], 78)
        self.assertNotIn("CONT0", str(d))                                # l'API ne sort aucun numéro de conteneur

    # --- règles d'accès par rôle (matrice de l'étape 6) --------------------------------------------
    def test_pages_internes_ouvertes_a_tous_les_roles(self):
        for nom, mdp in (("direction", "Direction2026"), ("analyste", "Analyste2026"), ("data", "Data2026")):
            self.client.logout()
            self.connecte(nom, mdp)
            for page in ("tableau_de_bord", "qualite"):
                self.assertEqual(self.client.get(reverse(page)).status_code, 200, f"{nom} / {page}")

    def test_zones_confidentielles_interdites_aux_autres_roles(self):
        for nom, mdp in (("direction", "Direction2026"), ("analyste", "Analyste2026")):
            self.client.logout()
            self.connecte(nom, mdp)
            for page in ("anomalies", "tracabilite"):
                self.assertEqual(self.client.get(reverse(page)).status_code, 403, f"{nom} / {page}")

    def test_equipe_data_voit_les_zones_confidentielles(self):
        self.connecte("data", "Data2026")
        anomalies = self.client.get(reverse("anomalies"))
        self.assertEqual(anomalies.status_code, 200)
        self.assertContains(anomalies, "CONTAINER_SINGLE_MOVE")          # le détail des règles métier (peut citer un conteneur)
        trace = self.client.get(reverse("tracabilite"), {"call_id": mart.escale_exemple()})
        self.assertEqual(trace.status_code, 200)
        self.assertContains(trace, "vessel_calls.csv")                   # on remonte jusqu'au fichier HDFS

    def test_aucun_conteneur_dans_les_pages_internes(self):
        self.connecte("direction", "Direction2026")
        for page in ("tableau_de_bord", "qualite"):
            self.assertNotContains(self.client.get(reverse(page)), "CONT0", msg_prefix=page)

    def test_tracabilite_refuse_un_format_invalide(self):
        self.connecte("data", "Data2026")
        r = self.client.get(reverse("tracabilite"), {"call_id": "1; DROP TABLE x"})
        self.assertEqual(r.status_code, 200)
        self.assertTrue(r.context["introuvable"])

    # --- lecture seule ------------------------------------------------------------------------------
    def test_le_mart_est_en_lecture_seule(self):
        con = mart.connect()
        with self.assertRaises(sqlite3.OperationalError):
            con.execute("INSERT INTO etl_run(run_id, status) VALUES ('ESSAI', 'SUCCESS')")
        con.close()
        self.assertEqual(mart._one("SELECT COUNT(*) AS n FROM etl_run WHERE run_id = 'ESSAI'")["n"], 0)

    # --- qualité ------------------------------------------------------------------------------------
    def test_page_qualite(self):
        self.connecte("analyste", "Analyste2026")
        ctx = self.client.get(reverse("qualite")).context
        self.assertEqual(ctx["n_ok"], 29)
        self.assertEqual(ctx["n_alerte"], 0)
        self.assertTrue(ctx["porte_ouverte"])

    def test_les_7_regles_metier_sont_respectees(self):
        self.connecte("data", "Data2026")
        regles = self.client.get(reverse("anomalies")).context["regles"]
        self.assertEqual(len(regles), 7)
        self.assertTrue(all(r["statut"] == "OK" and str(r["violations"]) == "0" for r in regles))
