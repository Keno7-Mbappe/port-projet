@echo off
rem Recree le cluster HDFS du projet (1 master + 2 workers) et redepose les 4 fichiers, comme a l'etape 5,
rem puis applique les droits de l'etape 6 (proprietaire etl_service, 750, archive en lecture seule).
rem Prerequis : Docker Desktop demarre. Duree : 2 a 3 minutes.
chcp 65001 >nul
cd /d "%~dp0"
set IMAGE=liliasfaxi/hadoop-cluster:latest
set LAND=/port_exam/project_05/input
set ARCH=/port_exam/project_05/archive
set SNAP=%ARCH%/load_date=2026-11-15

echo [1/6] Reseau et conteneurs
docker rm -f hadoop-master hadoop-worker1 hadoop-worker2 >nul 2>&1
docker network inspect hadoop >nul 2>&1 || docker network create --driver bridge hadoop
docker run -itd --net=hadoop --name hadoop-master --hostname hadoop-master -p 9870:9870 -p 8088:8088 -p 7077:7077 %IMAGE% || goto :erreur
docker run -itd --net=hadoop --name hadoop-worker1 --hostname hadoop-worker1 -p 8040:8042 %IMAGE% || goto :erreur
docker run -itd --net=hadoop --name hadoop-worker2 --hostname hadoop-worker2 -p 8041:8042 %IMAGE% || goto :erreur

echo [2/6] Demarrage de Hadoop
ping -n 4 127.0.0.1 >nul
docker start hadoop-master hadoop-worker1 hadoop-worker2 >nul
ping -n 6 127.0.0.1 >nul
docker exec hadoop-master bash -c "cd /root && ./start-hadoop.sh" >nul 2>&1
set /a N=0
:attente
set /a N+=1
if %N% gtr 60 goto :erreur
ping -n 6 127.0.0.1 >nul
docker exec hadoop-master bash -c "hdfs dfsadmin -report 2>/dev/null | grep -q 'Live datanodes (2)' && hdfs dfsadmin -safemode get 2>/dev/null | grep -q OFF" || goto :attente
echo     HDFS pret : 2 DataNodes actifs

echo [3/6] Copie des 4 fichiers dans le master
docker exec hadoop-master mkdir -p /root/p05
for %%T in (vessels berths vessel_calls crane_moves) do docker cp "..\data\raw\%%T.csv" hadoop-master:/root/p05/%%T.csv

echo [4/6] Depot dans HDFS, drapeau _READY, archive datee
docker exec hadoop-master bash -c "hdfs dfs -rm -r -f -skipTrash /port_exam/project_05 >/dev/null 2>&1; hdfs dfs -mkdir -p %LAND% %ARCH% && hdfs dfs -put -f /root/p05/*.csv %LAND%/ && hdfs dfs -touchz %LAND%/_READY && hdfs dfs -mkdir -p %ARCH%/_tmp && hdfs dfs -cp %LAND%/*.csv %ARCH%/_tmp/ && hdfs dfs -mv %ARCH%/_tmp %SNAP%" 2>nul || goto :erreur

echo [5/6] Droits de l'etape 6
docker exec hadoop-master bash -c "hdfs dfs -chown -R etl_service:data_eng /port_exam/project_05 && hdfs dfs -chmod -R u=rwX,g=rX,o-rwx /port_exam/project_05 && hdfs dfs -chmod -R u=rX,g=rX '%ARCH%/load_date=*'" 2>nul || goto :erreur

echo [6/6] Verification
docker exec hadoop-master bash -c "hdfs dfs -ls -R -h /port_exam/project_05 2>/dev/null"
echo.
echo Cluster pret. Interface du NameNode : http://localhost:9870
pause
exit /b 0

:erreur
echo ECHEC : verifier que Docker Desktop est demarre, puis relancer ce fichier.
pause
exit /b 1
