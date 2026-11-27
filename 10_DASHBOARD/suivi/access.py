"""Rôles et règles d'accès : la matrice de l'étape 6, appliquée dans l'application.

| Page                          | Zone du DWH                       | Classification | direction | analyste | equipe_data |
|-------------------------------|-----------------------------------|----------------|-----------|----------|-------------|
| Tableau de bord               | MART                              | interne        | oui       | oui      | oui         |
| Qualité et fraîcheur          | pilotage (synthèse)               | interne        | oui       | oui      | oui         |
| Règles métier (détail)        | dq_issue : peut citer un conteneur| CONFIDENTIEL   | non       | non      | oui         |
| Traçabilité d'une escale      | CORE et RAW                       | CONFIDENTIEL   | non       | non      | oui         |
"""
from functools import wraps

from django.contrib.auth.decorators import login_required
from django.core.exceptions import PermissionDenied

ROLES = {
    "direction": "Direction des opérations",
    "analyste": "Analyste",
    "equipe_data": "Équipe data",
}
CONFIDENTIEL = {"equipe_data"}                  # rôles habilités aux zones confidentielles


def role_of(user):
    """Rôle principal de l'utilisateur (premier groupe reconnu), ou None."""
    if not user.is_authenticated:
        return None
    noms = set(user.groups.values_list("name", flat=True))
    for nom in ROLES:
        if nom in noms:
            return nom
    return None


def role_label(user):
    r = role_of(user)
    return ROLES.get(r, "Sans rôle")


def roles_requis(*roles):
    """Décorateur : connexion obligatoire, puis rôle parmi `roles` (sinon 403)."""
    def deco(view):
        @login_required
        @wraps(view)
        def wrapper(request, *args, **kwargs):
            if role_of(request.user) not in roles:
                raise PermissionDenied("Votre rôle n'a pas accès à cette zone (voir la matrice d'accès de l'étape 6).")
            return view(request, *args, **kwargs)
        return wrapper
    return deco


def tous_roles(view):
    return roles_requis(*ROLES)(view)


def zone_confidentielle(view):
    return roles_requis(*CONFIDENTIEL)(view)
