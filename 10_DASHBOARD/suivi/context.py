from .access import CONFIDENTIEL, role_label, role_of


def roles(request):
    """Rôle de l'utilisateur, disponible dans tous les gabarits."""
    r = role_of(request.user)
    return {"role": r, "role_libelle": role_label(request.user), "voit_confidentiel": r in CONFIDENTIEL}
