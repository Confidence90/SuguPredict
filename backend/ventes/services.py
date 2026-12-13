"""Enregistrement d'une vente : même service pour le téléphone (/sync/push) et la console."""

import re
from decimal import ROUND_HALF_UP, Decimal

from django.db.models import F
from django.utils import timezone
from rest_framework import serializers

from audit.services import journaliser
from boutiques.models import Membre
from boutiques.permissions import role_autorise
from catalogue.models import Produit
from commun.erreurs import ErreurMetier
from stock.models import MouvementStock
from stock.services import ajouter_mouvement
from sync.models import noter_changement
from tiers.models import Client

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
    remise_autorisee_par = serializers.UUIDField(required=False, allow_null=True)
    reglements = ReglementSerializer(many=True, allow_empty=True)
    montant_credit = serializers.IntegerField(min_value=0, default=0)


def arrondir_fcfa(montant: Decimal) -> int:
    return int(montant.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def _refus(message, champ):
    return serializers.ValidationError({champ: message})


def _gerant_autorisant(boutique, membre_id):
    """Remise au-delà du plafond : il faut le PIN d'un gérant actif, saisi sur le téléphone."""
    gerant = (
        Membre.objects.filter(boutique=boutique, pk=membre_id, actif=True).first()
        if membre_id
        else None
    )
    if gerant is None or not role_autorise(gerant.role, "ventes.remise_hors_plafond"):
        raise ErreurMetier(
            "Remise au-delà du plafond : le PIN du gérant est nécessaire.",
            "permission_refusee",
            403,
        )
    return gerant


def _ajuster_solde(client, montant, membre, vente, appareil_id, occurred_at):
    """Fait varier la dette du client. Un plafond dépassé n'annule pas une vente déjà faite au
    comptoir : il est signalé dans l'audit (même logique que le stock négatif)."""
    Client.objects.filter(pk=client.pk).update(
        solde_du=F("solde_du") + montant, version=F("version") + 1
    )
    client.refresh_from_db()
    noter_changement(client.boutique, "client", client.pk, version=client.version)
    if (
        montant > 0
        and client.plafond_credit is not None
        and client.solde_du > client.plafond_credit
    ):
        journaliser(
            membre,
            "client.plafond_depasse",
            client,
            apres={
                "solde_du": client.solde_du,
                "plafond": client.plafond_credit,
                "vente": str(vente.pk),
            },
            appareil_id=appareil_id,
            occurred_at=occurred_at,
        )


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
    client = None
    if d.get("client_id"):
        client = (
            Client.objects.select_for_update().filter(boutique=boutique, pk=d["client_id"]).first()
        )
        if client is None:
            raise _refus("Client inconnu.", champ="client_id")
    if d["montant_credit"]:
        if client is None:
            raise _refus("Une vente à crédit demande un client.", champ="client_id")
        if not role_autorise(membre.role, "ventes.credit"):
            raise ErreurMetier(
                "Votre rôle ne permet pas de vendre à crédit.", "permission_refusee", 403
            )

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
    autorisee_par = None
    if remise:
        if not role_autorise(membre.role, "ventes.remise"):
            raise ErreurMetier("Votre rôle ne permet pas de remise.", "permission_refusee", 403)
        plafond = total_brut * boutique.plafond_remise_pct / 100
        if remise > plafond and not role_autorise(membre.role, "ventes.remise_hors_plafond"):
            autorisee_par = _gerant_autorisant(boutique, d.get("remise_autorisee_par"))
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
        client=client,
        remise_autorisee_par=autorisee_par,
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
    if autorisee_par is not None:
        journaliser(
            membre,
            "vente.remise_hors_plafond",
            vente,
            apres={
                "remise": remise,
                "total_brut": total_brut,
                "plafond_pct": boutique.plafond_remise_pct,
                "autorisee_par": str(autorisee_par.pk),
            },
            appareil_id=appareil_id,
            occurred_at=occurred_at,
        )
    if client is not None and d["montant_credit"]:
        _ajuster_solde(client, d["montant_credit"], membre, vente, appareil_id, occurred_at)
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


class AnnulationSerializer(serializers.Serializer):
    vente_id = serializers.UUIDField()
    motif = serializers.CharField(max_length=255)

    def validate_motif(self, valeur):
        valeur = valeur.strip()
        if len(valeur) < 3:
            raise serializers.ValidationError("Indiquez le motif de l'annulation.")
        return valeur


def annuler_vente(membre, payload, *, occurred_at=None, appareil_id=None):
    """SP-35 — Annule une vente : stock et dette rétablis, annulation inscrite à l'audit.

    Une deuxième annulation de la même vente ne fait rien (doc 04, « première annulation reçue
    gagne »).
    """
    if not role_autorise(membre.role, "ventes.annuler"):
        raise ErreurMetier("Seul le gérant peut annuler une vente.", "permission_refusee", 403)
    donnees = AnnulationSerializer(data=payload)
    donnees.is_valid(raise_exception=True)
    d = donnees.validated_data
    vente = (
        Vente.objects.select_for_update().filter(boutique=membre.boutique, pk=d["vente_id"]).first()
    )
    if vente is None:
        raise _refus("Vente inconnue.", champ="vente_id")
    if vente.statut == Vente.Statut.ANNULEE:
        return vente, False

    occurred_at = occurred_at or timezone.now()
    vente.statut = Vente.Statut.ANNULEE
    vente.annulee_par = membre
    vente.motif_annulation = d["motif"]
    vente.annulee_le = occurred_at
    vente.save(update_fields=["statut", "annulee_par", "motif_annulation", "annulee_le"])
    for ligne in vente.lignes.select_related("produit"):
        ajouter_mouvement(
            ligne.produit,
            MouvementStock.Type.ANNULATION_VENTE,
            ligne.quantite,
            membre=membre,
            appareil_id=appareil_id,
            occurred_at=occurred_at,
            source=ligne,
        )
    if vente.client is not None and vente.montant_credit:
        _ajuster_solde(vente.client, -vente.montant_credit, membre, vente, appareil_id, occurred_at)
    journaliser(
        membre,
        "vente.annulee",
        vente,
        avant={"statut": "validee", "total_net": vente.total_net},
        apres={"statut": "annulee", "motif": d["motif"]},
        appareil_id=appareil_id,
        occurred_at=occurred_at,
    )
    return vente, True
