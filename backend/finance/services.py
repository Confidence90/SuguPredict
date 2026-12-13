from rest_framework import serializers

from audit.services import journaliser
from boutiques.permissions import role_autorise
from commun.erreurs import ErreurMetier
from tiers.models import Client
from tiers.services import ajuster_solde_client

from .models import Depense, Remboursement


class RemboursementSerializer(serializers.Serializer):
    remboursement_id = serializers.UUIDField()
    client_id = serializers.UUIDField()
    montant = serializers.IntegerField(min_value=1, max_value=100_000_000)
    mode = serializers.ChoiceField(choices=Remboursement.Mode.choices, default="especes")


def enregistrer_remboursement(membre, payload, *, occurred_at, appareil_id=None):
    """SP-52 — Remboursement partiel ou total. Le solde peut passer sous zéro (avance du client,
    ou double saisie hors ligne) : c'est signalé à l'audit, jamais refusé."""
    if not role_autorise(membre.role, "remboursements.enregistrer"):
        raise ErreurMetier(
            "Votre rôle ne permet pas d'encaisser un remboursement.", "permission_refusee", 403
        )
    donnees = RemboursementSerializer(data=payload)
    donnees.is_valid(raise_exception=True)
    d = donnees.validated_data
    if Remboursement.objects.filter(pk=d["remboursement_id"]).exists():
        raise serializers.ValidationError({"remboursement_id": "Ce remboursement existe déjà."})
    client = Client.objects.filter(boutique=membre.boutique, pk=d["client_id"]).first()
    if client is None:
        raise serializers.ValidationError({"client_id": "Client inconnu."})
    remboursement = Remboursement(
        id=d["remboursement_id"],
        boutique=membre.boutique,
        client=client,
        montant=d["montant"],
        mode=d["mode"],
        solde_apres=0,
        cree_par=membre,
        appareil_id=appareil_id,
        occurred_at=occurred_at,
    )
    remboursement.save()
    ajuster_solde_client(
        client,
        -d["montant"],
        membre,
        source=remboursement,
        appareil_id=appareil_id,
        occurred_at=occurred_at,
    )
    remboursement.solde_apres = client.solde_du
    Remboursement.objects.filter(pk=remboursement.pk).update(solde_apres=client.solde_du)
    return remboursement


class DepenseSerializer(serializers.ModelSerializer):
    class Meta:
        model = Depense
        fields = ["id", "categorie", "montant", "date", "note", "archive"]
        extra_kwargs = {"id": {"read_only": False}}


def enregistrer_depense(membre, payload, *, occurred_at, appareil_id=None):
    """SP-50 — Crée ou modifie une dépense ; seul le gérant le peut. Chaque modification et
    chaque suppression (archive) laisse une trace avant / après dans l'audit."""
    if not role_autorise(membre.role, "depenses.enregistrer"):
        raise ErreurMetier("Seul le gérant note les dépenses.", "permission_refusee", 403)
    identifiant = payload.get("id")
    instance = Depense.objects.filter(pk=identifiant).first() if identifiant else None
    if instance is not None and instance.boutique_id != membre.boutique_id:
        raise serializers.ValidationError({"id": "Cet identifiant est déjà utilisé."})
    donnees = DepenseSerializer(instance, data=payload, partial=instance is not None)
    donnees.is_valid(raise_exception=True)
    if instance is None:
        depense = donnees.save(boutique=membre.boutique, cree_par=membre, occurred_at=occurred_at)
    else:
        avant = DepenseSerializer(instance).data
        depense = donnees.save(version=instance.version + 1)
        apres = DepenseSerializer(depense).data
        journaliser(
            membre,
            "depense.archivee" if depense.archive and not avant["archive"] else "depense.modifiee",
            depense,
            avant={k: str(v) for k, v in avant.items() if apres[k] != v},
            apres={k: str(v) for k, v in apres.items() if avant[k] != v},
            appareil_id=appareil_id,
            occurred_at=occurred_at,
        )
    return depense
