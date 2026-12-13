from rest_framework import serializers

from audit.services import journaliser
from boutiques.permissions import role_autorise
from commun.contexte import contexte_membre
from commun.erreurs import ErreurMetier
from sync.models import noter_changement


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
