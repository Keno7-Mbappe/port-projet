# Projet 05 · Vessel Performance & Berth Productivity

Master 2 IAMD · Gestion des Données Massives · enseignant : Mohamed Aden Ali
Binôme : Kenedid Yacin Boulaleh · Abdoulrazak Houssein Abdi

**Question métier : où les navires perdent-ils du temps au port ?**
De 4 fichiers bruts (123 268 lignes, données synthétiques fournies pour l'enseignement) à 8 indicateurs fiables, publiés seulement si les 29 contrôles qualité sont au vert.

| Étape | Dossier | Contenu |
|---|---|---|
| Cadrage | `00_Cadrage` | besoin, questions métier |
| Exploration | `01_EDA` | notebook d'exploration |
| SQL | `02_SQL` | base source, clés, 11 contrôles, piège d'agrégation (× 550) |
| ELT | `04_ETL` | RAW → STAGING → CORE (étoile : 2 faits, 5 dimensions) → MART |
| HDFS | `05_HDFS` | cluster Docker, `_READY`, archive datée, réplication × 2 |
| Gouvernance | `06_GOUVERNANCE` | rôles, lineage, SLA |
| Indicateurs | `07_KPI_GRAPHIQUES` | attente 0,89 h · 20,18 mouvements/h |
| Architecture | `08_ARCHITECTURE` | schémas |
| Livrables | `09_LIVRABLES` | dossier, diaporama, vidéo, fiche, mind map |
| Web | `10_DASHBOARD` | tableau de bord Django (3 rôles, 18 tests) |
| Mobile | `11_APP_FLUTTER` | application Flutter (hors connexion) |

## Lancer le tableau de bord en local
```
cd 10_DASHBOARD
pip install -r requirements.txt
python manage.py migrate
python manage.py creer_comptes_demo
python manage.py runserver
```
Comptes de démonstration : `direction`, `analyste`, `data` (mots de passe affichés sur la page de connexion, laboratoire uniquement).

Photo : terminal de Djibouti, Skilla1st, Wikimedia Commons, CC BY-SA 4.0.
