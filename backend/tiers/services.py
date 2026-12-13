from django.db.models import F
from rest_framework import serializers

from audit.services import journaliser
from boutiques.permissions import role_autorise
from commun.contexte import contexte_membre
from commun.erreurs import ErreurMetier
from sync.models import noter_changement

from .models import Client


def enregistrer_referentiel(membre, classe_serializer, entite, droit, payload):
    """Crée ou modifie un référentiel à partir d'une opération du téléphone.

    La dernière modification l'emporte ; une version de base dépassée est notée comme conflit
    dans l'audit (docs/conception/04-synchronisation.md, « Résolution des conflits »).
    """
    if not role_autorise(membre.role, droit):
        raise ErreurMetier("Votre rôle ne permet pas cette action.", "permission_refusee", 403)
    modele = classe_serializer.Meta.model
    identifiant = payload.get("id")
    if not identifiant:
        raise serializers.ValidationError({"id": "Identifiant obligatoire."})
    instance = modele.objects.filter(pk=identifiant).first()
    if instance is not None and instance.boutique_id != membre.boutique_id:
        raise serializers.ValidationError({"id": "Cet identifiant est déjà utilisé."})

    donnees = classe_serializer(
        instance, data=payload, partial=instance is not None, context=contexte_membre(membre)
    )
    donnees.is_valid(raise_exception=True)
    version_base = donnees.validated_data.pop("version_base", None)
    if instance is None:
        objet = donnees.save(boutique=membre.boutique)
    else:
        if version_base is not None and version_base != instance.version:
            journaliser(
                membre,
                "sync.conflit",
                instance,
                avant={"version": instance.version},
                apres={"version_base": version_base},
            )
        etait_archive = instance.archive
        objet = donnees.save(version=instance.version + 1)
        if objet.archive and not etait_archive:
            journaliser(membre, f"{entite}.archive", objet)
    noter_changement(objet.boutique, entite, objet.pk, version=objet.version)
    return objet


def ajuster_solde_client(client, montant, membre, *, source, appareil_id=None, occurred_at=None):
    """Fait varier la dette d'un client (vente à crédit, annulation, remboursement).

    Un plafond dépassé ou un solde négatif (remboursement de plus que la dette, fait hors ligne
    sur deux téléphones) ne sont pas refusés : l'argent a déjà changé de main. Ils sont signalés
    au journal d'audit, comme le stock négatif.
    """
    avant = Client.objects.select_for_update().get(pk=client.pk)
    Client.objects.filter(pk=client.pk).update(
        solde_du=F("solde_du") + montant, version=F("version") + 1
    )
    client.refresh_from_db()
    if avant.solde_du <= 0 < client.solde_du:
        client.dette_depuis = occurred_at
    elif client.solde_du <= 0:
        client.dette_depuis = None
    client.save(update_fields=["dette_depuis"])
    noter_changement(client.boutique, "client", client.pk, version=client.version)
    reference = {"source": source._meta.model_name, "source_id": str(source.pk)}
    if (
        montant > 0
        and client.plafond_credit is not None
        and client.solde_du > client.plafond_credit
    ):
        journaliser(
            membre,
            "client.plafond_depasse",
            client,
            apres={"solde_du": client.solde_du, "plafond": client.plafond_credit, **reference},
            appareil_id=appareil_id,
            occurred_at=occurred_at,
        )
    if montant < 0 and client.solde_du < 0:
        journaliser(
            membre,
            "client.solde_negatif",
            client,
            apres={"solde_du": client.solde_du, **reference},
            appareil_id=appareil_id,
            occurred_at=occurred_at,
        )
    return client
