"""Réglages du tableau de bord « Suivi des escales » (Projet 05).

Deux bases de données, volontairement séparées :
  * le MART (project_05_dwh.db) : lu en LECTURE SEULE par suivi/mart.py, jamais déclaré ici ;
  * comptes.sqlite3 : uniquement les comptes, les groupes (rôles) et les sessions de Django.
"""
import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent

# Laboratoire : ces valeurs par défaut ne conviennent PAS à une mise en production
# (en production : clé secrète en variable d'environnement, DEBUG à 0, HTTPS, vrais comptes).
SECRET_KEY = os.environ.get("DASHBOARD_SECRET_KEY", "labo-projet05-ne-pas-utiliser-en-production")
DEBUG = os.environ.get("DASHBOARD_DEBUG", "1") == "1"
ALLOWED_HOSTS = ["127.0.0.1", "localhost", "testserver"]

# Hébergement sur Render : Render donne l'adresse publique du service dans RENDER_EXTERNAL_HOSTNAME.
RENDER_HOST = os.environ.get("RENDER_EXTERNAL_HOSTNAME")
if RENDER_HOST:
    ALLOWED_HOSTS.append(RENDER_HOST)
    CSRF_TRUSTED_ORIGINS = [f"https://{RENDER_HOST}"]
    SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
    SESSION_COOKIE_SECURE = True
    CSRF_COOKIE_SECURE = True

# Le Data Warehouse produit par l'étape 4 (ELT).
DWH_PATH = Path(os.environ.get("DASHBOARD_DWH", BASE_DIR.parent / "04_ETL" / "project_05_dwh.db"))

INSTALLED_APPS = [
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "suivi",
]

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "whitenoise.middleware.WhiteNoiseMiddleware",     # sert les fichiers statiques (CSS, JS, photo) en production
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"
WSGI_APPLICATION = "config.wsgi.application"

TEMPLATES = [{
    "BACKEND": "django.template.backends.django.DjangoTemplates",
    "DIRS": [],
    "APP_DIRS": True,
    "OPTIONS": {"context_processors": [
        "django.template.context_processors.request",
        "django.contrib.auth.context_processors.auth",
        "django.contrib.messages.context_processors.messages",
        "suivi.context.roles",
    ]},
}]

DATABASES = {"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": BASE_DIR / "comptes.sqlite3"}}

AUTH_PASSWORD_VALIDATORS = []                       # comptes de démonstration : mots de passe simples (laboratoire)
LANGUAGE_CODE = "fr-fr"
TIME_ZONE = "UTC"
USE_I18N = True
USE_TZ = True

STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

LOGIN_URL = "connexion"
LOGIN_REDIRECT_URL = "tableau_de_bord"
LOGOUT_REDIRECT_URL = "connexion"

SESSION_COOKIE_AGE = 8 * 3600                       # une journée de travail
SESSION_COOKIE_HTTPONLY = True
X_FRAME_OPTIONS = "DENY"
