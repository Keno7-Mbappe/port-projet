# 11_APP_FLUTTER · Application mobile

La jumelle du tableau de bord Django (`10_DASHBOARD/`) : mêmes rôles, mêmes chiffres, même identité visuelle (photo du terminal de Djibouti, Skilla1st, Wikimedia Commons, CC BY-SA 4.0 ; police Archivo, licence OFL). Elle embarque un export du MART de notre entrepôt (`assets/dashboard_data.json`, 89 Ko) et recalcule les KPI sur le téléphone : elle fonctionne sans réseau.

Comptes : `direction`, `analyste`, `data`. Les écrans « Règles métier » et « Traçabilité » sont réservés à l'équipe data (ils peuvent citer un numéro de conteneur).

| Fichier | Rôle |
|---|---|
| `export_app_data.py` | Exporte `../04_ETL/project_05_dwh.db` (lecture seule) vers le JSON embarqué : 260 escales, 29 contrôles, et une copie abîmée de STAGING (en mémoire) où les 7 règles métier se déclenchent |
| `lib/data.dart` | Données, filtres, calcul des KPI |
| `lib/sea.dart` | L'identité visuelle : la photo du port en tête d'écran, couleurs (turquoise = ce qui avance, orange = ce qui attend), transitions douces, logo |
| `lib/charts.dart` | Graphiques dessinés sans dépendance |
| `lib/pages.dart` | Connexion, tableau de bord, qualité, règles métier, traçabilité |
| `test/widget_test.dart` | KPI identiques au MART ; 29 contrôles ; 7 règles déclenchées sur la copie abîmée ; zones confidentielles réservées à l'équipe data |

```
python export_app_data.py
flutter test
flutter build web --release --no-web-resources-cdn && python captures.py     # captures dans screenshots/
```

Version Android : `flutter build apk --release` demande le SDK Android, absent de notre poste ; elle n'a donc pas été construite. La version web (`build/web/`) montre exactement les mêmes écrans.

Application reprise de la version du binôme et adaptée à notre entrepôt (29 contrôles C1 à C19, archive HDFS datée en CSV).
