"""SP-40 — Réception fournisseur : stock augmenté, prix d'achat moyen recalculé."""

from decimal import ROUND_HALF_UP, Decimal

from rest_framework import serializers

from boutiques.permissions import role_autorise
from catalogue.models import Produit
from commun.erreurs import ErreurMetier
from sync.models import noter_changement
from tiers.models import Fournisseur

from .models import LigneReception, MouvementStock, Reception, StockProduit
from .services import ajouter_mouvement


class LigneReceptionSerializer(serializers.Serializer):
    ligne_id = serializers.UUIDField()
    produit_id = serializers.UUIDField()
    quantite = serializers.DecimalField(max_digits=12, decimal_places=3, min_value=Decimal("0.001"))
    prix_achat_unitaire = serializers.IntegerField(min_value=0, max_value=100_000_000)


class ReceptionSerializer(serializers.Serializer):
    reception_id = serializers.UUIDField()
    fournisseur_id = serializers.UUIDField(required=False, allow_null=True)
    lignes = LigneReceptionSerializer(many=True, allow_empty=False, max_length=200)


def _arrondi(valeur: Decimal) -> int:
    return int(valeur.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def nouveau_prix_moyen(stock_avant: Decimal, pam_avant: int, quantite: Decimal, prix: int) -> int:
    """Coût unitaire moyen pondéré (doc 02, règles de calcul). Stock nul ou négatif : prix reçu."""
    if stock_avant <= 0:
        return prix
    return _arrondi((stock_avant * pam_avant + quantite * prix) / (stock_avant + quantite))


def enregistrer_reception(membre, payload, *, occurred_at, appareil_id=None):
    if not role_autorise(membre.role, "receptions.enregistrer"):
        raise ErreurMetier("Votre rôle ne permet pas de réception.", "permission_refusee", 403)
    donnees = ReceptionSerializer(data=payload)
    donnees.is_valid(raise_exception=True)
    d = donnees.validated_data
    boutique = membre.boutique

    if Reception.objects.filter(pk=d["reception_id"]).exists():
        raise serializers.ValidationError({"reception_id": "Cette réception existe déjà."})
    fournisseur = None
    if d.get("fournisseur_id"):
        fournisseur = Fournisseur.objects.filter(boutique=boutique, pk=d["fournisseur_id"]).first()
        if fournisseur is None:
            raise serializers.ValidationError({"fournisseur_id": "Fournisseur inconnu."})

    ids = [ligne["produit_id"] for ligne in d["lignes"]]
    produits = {
        p.pk: p
        for p in Produit.objects.select_for_update()
        .select_related("unite")
        .filter(boutique=boutique, pk__in=ids)
    }
    for i, ligne in enumerate(d["lignes"]):
        produit = produits.get(ligne["produit_id"])
        if produit is None:
            raise serializers.ValidationError({"lignes": f"Ligne {i + 1} : produit inconnu."})
        q = ligne["quantite"]
        if not produit.unite.decimale and q != q.to_integral_value():
            raise serializers.ValidationError(
                {"lignes": f"Ligne {i + 1} : « {produit.nom} » ne se fractionne pas."}
            )

    reception = Reception.objects.create(
        id=d["reception_id"],
        boutique=boutique,
        fournisseur=fournisseur,
        cree_par=membre,
        appareil_id=appareil_id,
        occurred_at=occurred_at,
        total=sum(_arrondi(lg["quantite"] * lg["prix_achat_unitaire"]) for lg in d["lignes"]),
    )
    for ligne in d["lignes"]:
        produit = produits[ligne["produit_id"]]
        stock = StockProduit.objects.filter(produit=produit).first()
        stock_avant = stock.quantite if stock else Decimal("0")
        pam = nouveau_prix_moyen(
            stock_avant, produit.prix_achat_moyen, ligne["quantite"], ligne["prix_achat_unitaire"]
        )
        lr = LigneReception.objects.create(
            id=ligne["ligne_id"],
            reception=reception,
            produit=produit,
            quantite=ligne["quantite"],
            prix_achat_unitaire=ligne["prix_achat_unitaire"],
            prix_achat_moyen_apres=pam,
        )
        if pam != produit.prix_achat_moyen:
            produit.prix_achat_moyen = pam
            produit.version += 1
            produit.save(update_fields=["prix_achat_moyen", "version", "modifie_le"])
            noter_changement(boutique, "produit", produit.pk, version=produit.version)
        ajouter_mouvement(
            produit,
            MouvementStock.Type.RECEPTION,
            ligne["quantite"],
            membre=membre,
            appareil_id=appareil_id,
            occurred_at=occurred_at,
            source=lr,
        )
    return reception
