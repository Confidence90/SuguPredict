import pytest
from django.core.exceptions import PermissionDenied
from django.db import transaction

from audit.models import JournalAudit
from audit.services import journaliser
from boutiques.models import Role

pytestmark = pytest.mark.django_db


def test_journal_ni_modifiable_ni_supprimable(boutique_et_gerant):
    boutique, gerant = boutique_et_gerant
    with transaction.atomic():
        entree = journaliser(gerant, "test", boutique)
    entree.action = "autre"
    with pytest.raises(PermissionDenied):
        entree.save()
    with pytest.raises(PermissionDenied):
        entree.delete()


def test_changement_de_role_et_desactivation_audites(boutique_et_gerant, ajouter_membre, client_de):
    boutique, gerant = boutique_et_gerant
    caissier = ajouter_membre(boutique, Role.CAISSIER)
    api = client_de(gerant)
    api.patch(f"/api/v1/membres/{caissier.pk}", {"role": "magasinier"}, format="json")
    api.patch(f"/api/v1/membres/{caissier.pk}", {"actif": False}, format="json")
    actions = list(JournalAudit.objects.order_by("occurred_at").values_list("action", flat=True))
    assert actions == ["membre.role_modifie", "membre.desactive"]
    role = JournalAudit.objects.get(action="membre.role_modifie")
    assert role.avant == {"role": "caissier"} and role.apres == {"role": "magasinier"}
    assert role.membre == gerant


def test_modification_de_la_boutique_auditee(boutique_et_gerant, client_de):
    _, gerant = boutique_et_gerant
    client_de(gerant).patch("/api/v1/boutique", {"plafond_remise_pct": 10}, format="json")
    entree = JournalAudit.objects.get(action="boutique.modifiee")
    assert entree.avant == {"plafond_remise_pct": 0} and entree.apres == {"plafond_remise_pct": 10}
