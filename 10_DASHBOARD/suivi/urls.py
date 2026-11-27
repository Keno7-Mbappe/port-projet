from django.contrib.auth import views as auth_views
from django.urls import path

from . import views

urlpatterns = [
    path("", views.accueil, name="accueil"),
    path("connexion/", auth_views.LoginView.as_view(redirect_authenticated_user=True), name="connexion"),
    path("deconnexion/", auth_views.LogoutView.as_view(), name="deconnexion"),
    path("tableau-de-bord/", views.tableau_de_bord, name="tableau_de_bord"),
    path("qualite/", views.qualite, name="qualite"),
    path("anomalies/", views.anomalies, name="anomalies"),
    path("api/tableau/", views.api_tableau, name="api_tableau"),
    path("tracabilite/", views.tracabilite, name="tracabilite"),
]
