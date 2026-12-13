"""Écriture d'un produit, commune à l'API (console, téléphone connecté) et à la synchronisation."""

from django.db import transaction
from rest_framework import serializers

from audit.services import journaliser
from boutiques.permissions import role_autorise
from commun.contexte import contexte_membre
from commun.erreurs import ErreurMetier
from stock.models import MouvementStock
from stock.services import ajouter_mouvement, initialiser_stock
from sync.models import noter_changement

from .models import Produit
from .serializers import ProduitSerializer

CHAMPS_PRIX = ("prix_vente", "prix_achat_moyen")


def _serialisable(donnees):
    return {k: (str(v.pk) if hasattr(v, "pk") else str(v)) for k, v in donnees.items()}


@transaction.atomic
def sauver_produit(membre, serializer, *, appareil_id=None, occurred_at=None):
    """Crée ou modifie le produit d'un `ProduitSerializer` validé.

    Création : stock initial éventuel en mouvement. Modification : la version monte ; un
    changement de prix demande `prix.modifier` et va au journal ; une version de base
    dépassée est notée comme conflit (la dernière modification l'emporte).
    """
    d = serializer.validated_data
    version_base = d.pop("version_base", None)
    if serializer.instance is None:
        stock_initial = d.pop("stock_initial", None)
        produit = serializer.save(boutique=membre.boutique)
        noter_changement(produit.boutique, "produit", produit.pk, version=produit.version)
        if stock_initial:
            ajouter_mouvement(
                produit,
                MouvementStock.Type.STOCK_INITIAL,
                stock_initial,
                membre=membre,
                appareil_id=appareil_id,
                occurred_at=occurred_at,
            )
        else:
            initialiser_stock(produit)
        return produit

    produit = Produit.objects.select_for_update().get(pk=serializer.instance.pk)
    serializer.instance = produit
    prix_avant = {c: getattr(produit, c) for c in CHAMPS_PRIX}
    prix_apres = {c: d.get(c, prix_avant[c]) for c in CHAMPS_PRIX}
    if prix_apres != prix_avant and not role_autorise(membre.role, "prix.modifier"):
        raise ErreurMetier(
            "Votre rôle ne permet pas de changer un prix.", "permission_refusee", 403
        )
    if version_base is not None and version_base != produit.version:
        journaliser(
            membre,
            "sync.conflit",
            produit,
            avant={"version": produit.version},
            apres={"version_base": version_base, **_serialisable(d)},
            appareil_id=appareil_id,
        )
    etait_archive = produit.archive
    produit = serializer.save(version=produit.version + 1)
    if produit.archive and not etait_archive:
        journaliser(membre, "produit.archive", produit, appareil_id=appareil_id)
    if prix_apres != prix_avant:
        journaliser(
            membre,
            "produit.prix_modifie",
            produit,
            avant=prix_avant,
            apres=prix_apres,
            appareil_id=appareil_id,
            occurred_at=occurred_at,
        )
    noter_changement(produit.boutique, "produit", produit.pk, version=produit.version)
    return produit


def enregistrer_produit(membre, payload, *, appareil_id=None, occurred_at=None):
    """Opération `produit.enregistrer` du téléphone : création ou modification hors ligne."""
    if not role_autorise(membre.role, "catalogue.modifier"):
        raise ErreurMetier("Votre rôle ne permet pas cette action.", "permission_refusee", 403)
    identifiant = payload.get("id")
    if not identifiant:
        raise serializers.ValidationError({"id": "Identifiant obligatoire."})
    instance = Produit.objects.filter(pk=identifiant).first()
    if instance is not None and instance.boutique_id != membre.boutique_id:
        raise serializers.ValidationError({"id": "Cet identifiant est déjà utilisé."})
    donnees = ProduitSerializer(
        instance, data=payload, partial=instance is not None, context=contexte_membre(membre)
    )
    donnees.is_valid(raise_exception=True)
    return sauver_produit(membre, donnees, appareil_id=appareil_id, occurred_at=occurred_at)
