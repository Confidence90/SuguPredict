"""SP-53 — Rapport de caisse journalier et clôture.

Solde théorique = ventes réglées en espèces + remboursements reçus en espèces − dépenses du jour.
Les ventes annulées ne comptent pas : l'argent est supposé rendu au client.
"""

from django.db import transaction
from django.db.models import Count, Sum
from django.utils import timezone
from rest_framework import serializers

from audit.services import journaliser
from boutiques.permissions import role_autorise
from commun.erreurs import ErreurMetier
from commun.periodes import AVERTISSEMENT, aujourd_hui, bornes, lire_jour
from ventes.models import Reglement, Vente

from .models import ClotureCaisse, Depense, Remboursement

ESPECES = "especes"


def calculer_caisse(boutique, jour) -> dict:
    debut, fin = bornes(boutique, jour, jour)
    ventes = Vente.objects.filter(boutique=boutique, occurred_at__gte=debut, occurred_at__lt=fin)
    validees = ventes.filter(statut=Vente.Statut.VALIDEE)
    par_mode = dict(
        Reglement.objects.filter(vente__in=validees)
        .values("mode")
        .annotate(total=Sum("montant"))
        .values_list("mode", "total")
    )
    stats = validees.aggregate(
        nombre=Count("id"), total=Sum("total_net"), credit=Sum("montant_credit")
    )
    remb = dict(
        Remboursement.objects.filter(boutique=boutique, occurred_at__gte=debut, occurred_at__lt=fin)
        .values("mode")
        .annotate(total=Sum("montant"))
        .values_list("mode", "total")
    )
    depenses = (
        Depense.objects.filter(boutique=boutique, date=jour, archive=False).aggregate(
            t=Sum("montant")
        )["t"]
        or 0
    )
    ventes_comptant = par_mode.get(ESPECES, 0)
    remboursements_especes = remb.get(ESPECES, 0)
    return {
        "jour": jour,
        "ventes_nombre": stats["nombre"],
        "ventes_total": stats["total"] or 0,
        "ventes_annulees": ventes.filter(statut=Vente.Statut.ANNULEE).count(),
        "ventes_comptant": ventes_comptant,
        "ventes_mobile_money": par_mode.get("mobile_money_declare", 0),
        "ventes_autre": par_mode.get("autre", 0),
        "ventes_credit": stats["credit"] or 0,
        "remboursements_recus": remboursements_especes,
        "remboursements_autres": sum(v for k, v in remb.items() if k != ESPECES),
        "depenses": depenses,
        "solde_theorique": ventes_comptant + remboursements_especes - depenses,
        "avertissement": AVERTISSEMENT,
    }


def etat_cloture(cloture):
    if cloture is None:
        return None
    return {
        "id": str(cloture.pk),
        "jour": cloture.jour.isoformat(),
        "ventes_comptant": cloture.ventes_comptant,
        "remboursements_recus": cloture.remboursements_recus,
        "depenses": cloture.depenses,
        "solde_theorique": cloture.solde_theorique,
        "montant_compte": cloture.montant_compte,
        "ecart": cloture.ecart,
        "note": cloture.note,
        "cloturee_par": cloture.cloturee_par.utilisateur.nom_complet,
        "occurred_at": cloture.occurred_at.isoformat(),
        "version": cloture.version,
    }


def rapport_caisse(boutique, jour) -> dict:
    calcul = calculer_caisse(boutique, jour)
    cloture = (
        ClotureCaisse.objects.select_related("cloturee_par__utilisateur")
        .filter(boutique=boutique, jour=jour)
        .first()
    )
    calcul["cloture"] = etat_cloture(cloture)
    # Des opérations arrivées après la clôture (téléphone resté hors ligne) changent le calcul.
    calcul["modifie_depuis_cloture"] = bool(
        cloture and cloture.solde_theorique != calcul["solde_theorique"]
    )
    return calcul


class ClotureSerializer(serializers.Serializer):
    jour = serializers.DateField()
    montant_compte = serializers.IntegerField(min_value=0, max_value=10_000_000_000)
    note = serializers.CharField(max_length=255, required=False, allow_blank=True, default="")


def cloturer_caisse(membre, payload, *, occurred_at=None, appareil_id=None) -> ClotureCaisse:
    if not role_autorise(membre.role, "caisse.cloturer"):
        raise ErreurMetier(
            "Votre rôle ne permet pas de clôturer la caisse.", "permission_refusee", 403
        )
    donnees = ClotureSerializer(data=payload)
    donnees.is_valid(raise_exception=True)
    d = donnees.validated_data
    boutique = membre.boutique
    jour = lire_jour(d["jour"], boutique)
    if jour > aujourd_hui(boutique):
        raise ErreurMetier("On ne clôture pas une journée à venir.", "jour_futur")
    occurred_at = occurred_at or timezone.now()
    with transaction.atomic():
        calcul = calculer_caisse(boutique, jour)
        valeurs = {
            "ventes_comptant": calcul["ventes_comptant"],
            "remboursements_recus": calcul["remboursements_recus"],
            "depenses": calcul["depenses"],
            "solde_theorique": calcul["solde_theorique"],
            "montant_compte": d["montant_compte"],
            "ecart": d["montant_compte"] - calcul["solde_theorique"],
            "note": d["note"],
            "cloturee_par": membre,
            "appareil_id": appareil_id,
            "occurred_at": occurred_at,
        }
        cloture = (
            ClotureCaisse.objects.select_for_update().filter(boutique=boutique, jour=jour).first()
        )
        if cloture is None:
            cloture = ClotureCaisse.objects.create(boutique=boutique, jour=jour, **valeurs)
        else:
            journaliser(
                membre,
                "caisse.cloture_remplacee",
                cloture,
                avant=etat_cloture(cloture),
                appareil_id=appareil_id,
                occurred_at=occurred_at,
            )
            for champ, valeur in valeurs.items():
                setattr(cloture, champ, valeur)
            cloture.version += 1
            cloture.save()
        journaliser(
            membre,
            "caisse.cloturee",
            cloture,
            apres=etat_cloture(cloture),
            appareil_id=appareil_id,
            occurred_at=occurred_at,
        )
    return cloture
