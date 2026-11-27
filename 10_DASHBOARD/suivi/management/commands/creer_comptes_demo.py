"""Crée les trois rôles (groupes) et trois comptes de DÉMONSTRATION. Idempotent : on peut le relancer sans risque.

Ces mots de passe sont volontairement simples : c'est un laboratoire. En production : vrais comptes, mots de passe forts,
authentification centralisée.
"""
from django.contrib.auth.models import Group, User
from django.core.management.base import BaseCommand

COMPTES = [
    ("direction", "Direction2026", "direction"),
    ("analyste", "Analyste2026", "analyste"),
    ("data", "Data2026", "equipe_data"),
]


class Command(BaseCommand):
    help = "Crée les rôles (direction, analyste, equipe_data) et les comptes de démonstration."

    def handle(self, *args, **options):
        for _, _, groupe in COMPTES:
            Group.objects.get_or_create(name=groupe)
        for nom, mdp, groupe in COMPTES:
            user, cree = User.objects.get_or_create(username=nom)
            user.set_password(mdp)
            user.save()
            user.groups.set([Group.objects.get(name=groupe)])
            self.stdout.write(f"{'créé' if cree else 'mis à jour'} : {nom} (rôle {groupe})")
