@echo off
REM Lance le tableau de bord « Suivi des escales » : http://127.0.0.1:8000/
REM Prérequis : Python 3.13 avec Django, et le Data Warehouse de l'étape 4 (04_ETL\project_05_dwh.db).
cd /d "%~dp0"
python manage.py migrate --noinput
python manage.py creer_comptes_demo
echo.
echo  Tableau de bord : http://127.0.0.1:8000/   (comptes : direction, analyste, data)
echo.
python manage.py runserver 127.0.0.1:8000
