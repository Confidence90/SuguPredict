from decimal import Decimal

from django.db import transaction
from django.db.models import F, Sum
from django.utils import timezone

from sync.models import noter_changement

from .models import MouvementStock, StockProduit


def ajouter_mouvement(
    produit,
    type,
    quantite,
    *,
    membre=None,
    appareil_id=None,
    occurred_at=None,
    motif="",
    note="",
    source=None,
    identifiant=None,
):
    """Écrit un mouvement et met à jour le cache du stock dans la même transaction.

    Le stock peut devenir négatif : une vente faite hors ligne n'est jamais refusée après coup
    (docs/conception/04-synchronisation.md, « Stock négatif »).
    """
    if not transaction.get_connection().in_atomic_block:
        raise RuntimeError("ajouter_mouvement() doit être appelé dans une transaction.")
    quantite = Decimal(quantite)
    mouvement = MouvementStock.objects.create(
        **({"id": identifiant} if identifiant else {}),
        note=note,
        boutique_id=produit.boutique_id,
        produit=produit,
        type=type,
        quantite=quantite,
        motif=motif,
        source_type=source._meta.model_name if source is not None else "",
        source_id=source.pk if source is not None else None,
        cree_par=membre,
        appareil_id=appareil_id,
        occurred_at=occurred_at or timezone.now(),
    )
    stock, cree = StockProduit.objects.get_or_create(
        produit=produit, defaults={"boutique_id": produit.boutique_id, "quantite": quantite}
    )
    if not cree:
        StockProduit.objects.filter(pk=stock.pk).update(
            quantite=F("quantite") + quantite, version=F("version") + 1
        )
        stock.refresh_from_db()
    noter_changement(produit.boutique, "stock", produit.id, version=stock.version)
    return mouvement


def initialiser_stock(produit):
    """Crée la ligne de stock à zéro d'un nouveau produit, pour qu'il apparaisse au pull."""
    stock, cree = StockProduit.objects.get_or_create(
        produit=produit, defaults={"boutique_id": produit.boutique_id}
    )
    if cree:
        noter_changement(produit.boutique, "stock", produit.id, version=stock.version)
    return stock


def quantite_recalculee(produit) -> Decimal:
    """Quantité issue du journal : sert à vérifier le cache."""
    total = MouvementStock.objects.filter(produit=produit).aggregate(t=Sum("quantite"))["t"]
    return total or Decimal("0")
