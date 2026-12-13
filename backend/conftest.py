import pytest
from django.core.cache import cache
from rest_framework.test import APIClient

from boutiques.jetons import jetons_membre
from boutiques.models import Boutique, Membre, Role
from comptes.models import Utilisateur

MOT_DE_PASSE = "Sugu-2027-test"


@pytest.fixture(autouse=True)
def _reglages_tests(settings):
    settings.PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]
    settings.SMS_BACKEND = "console"
    settings.SECURE_SSL_REDIRECT = False
    cache.clear()


@pytest.fixture
def api():
    return APIClient()


@pytest.fixture
def creer_utilisateur(db):
    compteur = iter(range(10_000_000, 99_999_999))

    def _creer(telephone=None, verifie=True, nom="Awa Traoré", mot_de_passe=MOT_DE_PASSE):
        telephone = telephone or f"+223{next(compteur)}"
        return Utilisateur.objects.create_user(
            telephone, mot_de_passe, nom_complet=nom, est_verifie=verifie
        )

    return _creer


@pytest.fixture
def creer_boutique(creer_utilisateur):
    def _creer(nom="Boutique Awa"):
        boutique = Boutique.objects.create(nom=nom)
        gerant = Membre.creer(boutique, creer_utilisateur(), Role.GERANT)
        return boutique, gerant

    return _creer


@pytest.fixture
def ajouter_membre(creer_utilisateur):
    def _ajouter(boutique, role):
        return Membre.creer(boutique, creer_utilisateur(nom=f"Employé {role}"), role)

    return _ajouter


@pytest.fixture
def client_de():
    """Client API authentifié avec un jeton de boutique pour ce membre."""

    def _client(membre):
        client = APIClient()
        client.credentials(HTTP_AUTHORIZATION=f"Bearer {jetons_membre(membre)['acces']}")
        return client

    return _client


@pytest.fixture
def boutique_et_gerant(creer_boutique):
    return creer_boutique()


@pytest.fixture
def creer_produit():
    """Crée un produit et son stock initial par les services, comme le ferait l'API."""
    from decimal import Decimal

    from django.db import transaction

    from catalogue.models import Produit, Unite
    from stock.models import MouvementStock
    from stock.services import ajouter_mouvement, initialiser_stock
    from sync.models import noter_changement

    def _creer(boutique, nom="Lait Nido 400 g", prix=2500, stock="10", unite="piece", **extra):
        with transaction.atomic():
            produit = Produit.objects.create(
                boutique=boutique,
                nom=nom,
                prix_vente=prix,
                unite=Unite.objects.get(boutique=boutique, code=unite),
                **extra,
            )
            noter_changement(boutique, "produit", produit.pk)
            if Decimal(stock):
                ajouter_mouvement(produit, MouvementStock.Type.STOCK_INITIAL, stock)
            else:
                initialiser_stock(produit)
        return produit

    return _creer


@pytest.fixture
def appareil_de():
    import uuid

    from comptes.models import Appareil

    def _appareil(membre):
        return Appareil.objects.create(id=uuid.uuid4(), boutique=membre.boutique, membre=membre)

    return _appareil
