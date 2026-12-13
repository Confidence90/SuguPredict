"""Enregistrement d'une vente : même service pour le téléphone (/sync/push) et la console."""

import re
from decimal import ROUND_HALF_UP, Decimal

from rest_framework import serializers

from audit.services import journaliser
from boutiques.permissions import role_autorise
from catalogue.models import Produit
from commun.erreurs import ErreurMetier
from stock.models import MouvementStock
from stock.services import ajouter_mouvement

from .models import LigneVente, Reglement, Vente

MAX_LIGNES = 200


class LigneSerializer(serializers.Serializer):
    ligne_id = serializers.UUIDField()
    produit_id = serializers.UUIDField()
    quantite = serializers.DecimalField(max_digits=12, decimal_places=3, min_value=Decimal("0.001"))
    prix_unitaire = serializers.IntegerField(min_value=0, max_value=100_000_000)


class ReglementSerializer(serializers.Serializer):
    reglement_id = serializers.UUIDField()
    mode = serializers.ChoiceField(choices=Reglement.Mode.choices)
    montant = serializers.IntegerField(min_value=1)
    reference = serializers.CharField(max_length=60, required=False, allow_blank=True)


class VenteSerializer(serializers.Serializer):
    vente_id = serializers.UUIDField()
    numero = serializers.CharField(max_length=20)
    client_id = serializers.UUIDField(required=False, allow_null=True)
    lignes = LigneSerializer(many=True, allow_empty=False, max_length=MAX_LIGNES)
    remise = serializers.IntegerField(min_value=0, default=0)
    reglements = ReglementSerializer(many=True, allow_empty=True)
    montant_credit = serializers.IntegerField(min_value=0, default=0)


def arrondir_fcfa(montant: Decimal) -> int:
    return int(montant.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def _refus(message, champ):
    return serializers.ValidationError({champ: message})


def enregistrer_vente(membre, payload, *, occurred_at, appareil_id=None):
    """Valide et écrit une vente. Les totaux sont recalculés ici, jamais crus du téléphone.

    À appeler dans une transaction. Lève ErreurMetier ou ValidationError en cas de refus.
    """
    if not role_autorise(membre.role, "ventes.enregistrer"):
        raise ErreurMetier("Votre rôle ne permet pas d'encaisser.", "permission_refusee", 403)

    donnees = VenteSerializer(data=payload)
    donnees.is_valid(raise_exception=True)
    d = donnees.validated_data
    boutique = membre.boutique

    if not re.fullmatch(rf"{re.escape(membre.prefixe_recu)}-\d{{6}}", d["numero"]):
        modele = f"{membre.prefixe_recu}-000001"
        raise _refus(f"Le numéro doit être de la forme {modele}.", champ="numero")
    if Vente.objects.filter(pk=d["vente_id"]).exists():
        raise _refus("Cette vente existe déjà.", champ="vente_id")
    if Vente.objects.filter(boutique=boutique, numero=d["numero"]).exists():
        raise _refus("Ce numéro de reçu est déjà utilisé.", champ="numero")
    if d["montant_credit"] or d.get("client_id"):
        # La vente à crédit (SP-33) arrive au sprint 3, avec la fiche client.
        raise _refus("La vente à crédit n'est pas encore disponible.", champ="montant_credit")

    ids = [ligne["produit_id"] for ligne in d["lignes"]]
    trouves = Produit.objects.select_related("unite").filter(boutique=boutique, pk__in=ids)
    produits = {p.pk: p for p in trouves}

    lignes, total_brut = [], 0
    for i, ligne in enumerate(d["lignes"]):
        produit = produits.get(ligne["produit_id"])
        if produit is None:
            raise _refus(f"Ligne {i + 1} : produit inconnu.", champ="lignes")
        q = ligne["quantite"]
        if not produit.unite.decimale and q != q.to_integral_value():
            message = f"Ligne {i + 1} : « {produit.nom} » ne se vend pas au détail."
            raise _refus(message, champ="lignes")
        total = arrondir_fcfa(q * ligne["prix_unitaire"])
        total_brut += total
        lignes.append((ligne, produit, total))

    remise = d["remise"]
    if remise > total_brut:
        raise _refus("La remise dépasse le total.", champ="remise")
    if remise and not role_autorise(membre.role, "ventes.remise_hors_plafond"):
        plafond = total_brut * boutique.plafond_remise_pct / 100
        if remise > plafond:
            raise ErreurMetier(
                "Remise au-delà du plafond : le PIN du gérant est nécessaire.",
                "permission_refusee",
                403,
            )
    total_net = total_brut - remise
    paye = sum(r["montant"] for r in d["reglements"])
    if paye + d["montant_credit"] != total_net:
        raise _refus(
            f"Les règlements ({paye} FCFA) ne correspondent pas au total ({total_net} FCFA).",
            champ="reglements",
        )

    vente = Vente.objects.create(
        id=d["vente_id"],
        boutique=boutique,
        numero=d["numero"],
        cree_par=membre,
        appareil_id=appareil_id,
        occurred_at=occurred_at,
        total_brut=total_brut,
        remise=remise,
        total_net=total_net,
        montant_credit=d["montant_credit"],
    )
    prix_differents = []
    for ligne, produit, total in lignes:
        lv = LigneVente.objects.create(
            id=ligne["ligne_id"],
            vente=vente,
            produit=produit,
            libelle=produit.nom,
            quantite=ligne["quantite"],
            prix_unitaire=ligne["prix_unitaire"],
            prix_catalogue=produit.prix_vente,
            cout_unitaire=produit.prix_achat_moyen,
            total_ligne=total,
        )
        if lv.prix_different:
            prix_differents.append(
                {
                    "produit": str(produit.pk),
                    "catalogue": lv.prix_catalogue,
                    "vendu": lv.prix_unitaire,
                }
            )
        ajouter_mouvement(
            produit,
            MouvementStock.Type.VENTE,
            -ligne["quantite"],
            membre=membre,
            appareil_id=appareil_id,
            occurred_at=occurred_at,
            source=lv,
        )
    for r in d["reglements"]:
        Reglement.objects.create(
            id=r["reglement_id"],
            vente=vente,
            mode=r["mode"],
            montant=r["montant"],
            reference=r.get("reference", ""),
        )
    if prix_differents:
        # Prix du comptoir différent du catalogue (vente hors ligne avant un changement de prix,
        # ou prix modifié à la main) : on garde le prix appliqué au client et on le signale.
        journaliser(
            membre,
            "vente.prix_different",
            vente,
            apres={"lignes": prix_differents},
            appareil_id=appareil_id,
            occurred_at=occurred_at,
        )
    return vente
