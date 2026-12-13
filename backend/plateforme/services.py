"""SP-91, SP-92 — Actions de l'admin plateforme, chacune inscrite au journal de la boutique."""

import secrets
from datetime import timedelta

from django.db import transaction
from django.utils import timezone
from rest_framework_simplejwt.token_blacklist.models import BlacklistedToken, OutstandingToken

from audit.services import journaliser
from boutiques.models import Boutique, Membre, Role
from commun.erreurs import ErreurMetier
from comptes import sms

from .models import Abonnement

ALPHABET = "abcdefghjkmnpqrstuvwxyz23456789"  # sans 0/o, 1/l/i : se dicte au téléphone
DELAI_RAPPEL = timedelta(days=7)


def _par(admin):
    return {"admin": admin.nom_complet, "admin_id": str(admin.pk)}


def abonnement_de(boutique) -> Abonnement:
    return Abonnement.objects.get_or_create(boutique=boutique)[0]


@transaction.atomic
def suspendre(boutique, admin, motif):
    if len((motif or "").strip()) < 3:
        raise ErreurMetier("Indiquez le motif de la suspension.", "motif_obligatoire")
    if boutique.statut == Boutique.Statut.SUSPENDUE:
        raise ErreurMetier("La boutique est déjà suspendue.", "deja_suspendue", 409)
    avant = boutique.statut
    boutique.statut = Boutique.Statut.SUSPENDUE
    boutique.save(update_fields=["statut"])
    journaliser(
        None,
        "plateforme.boutique_suspendue",
        boutique,
        avant={"statut": avant},
        apres={"statut": boutique.statut, "motif": motif.strip(), **_par(admin)},
        boutique=boutique,
    )
    return boutique


@transaction.atomic
def reactiver(boutique, admin):
    if boutique.statut != Boutique.Statut.SUSPENDUE:
        raise ErreurMetier("La boutique n'est pas suspendue.", "non_suspendue", 409)
    abonnement = abonnement_de(boutique)
    boutique.statut = (
        Boutique.Statut.ACTIVE
        if abonnement.statut == Abonnement.Statut.PAYANT
        else Boutique.Statut.ESSAI
    )
    boutique.save(update_fields=["statut"])
    journaliser(
        None,
        "plateforme.boutique_reactivee",
        boutique,
        avant={"statut": Boutique.Statut.SUSPENDUE},
        apres={"statut": boutique.statut, **_par(admin)},
        boutique=boutique,
    )
    return boutique


def gerant_principal(boutique, membre_id=None) -> Membre:
    gerants = Membre.objects.select_related("utilisateur").filter(
        boutique=boutique, role=Role.GERANT, actif=True
    )
    if membre_id:
        gerants = gerants.filter(pk=membre_id)
    gerant = gerants.order_by("cree_le").first()
    if gerant is None:
        raise ErreurMetier("Aucun gérant actif dans cette boutique.", "gerant_introuvable", 404)
    return gerant


@transaction.atomic
def reinitialiser_acces_gerant(boutique, admin, membre_id=None) -> tuple[Membre, str]:
    """Donne un mot de passe provisoire au gérant, à changer à la connexion, et ferme ses
    sessions ouvertes. Son code PIN et ses données ne changent pas."""
    gerant = gerant_principal(boutique, membre_id)
    utilisateur = gerant.utilisateur
    provisoire = "".join(secrets.choice(ALPHABET) for _ in range(10))
    utilisateur.set_password(provisoire)
    utilisateur.doit_changer_mot_de_passe = True
    utilisateur.est_verifie = True
    utilisateur.save(update_fields=["password", "doit_changer_mot_de_passe", "est_verifie"])
    for jeton in OutstandingToken.objects.filter(user=utilisateur):
        BlacklistedToken.objects.get_or_create(token=jeton)
    journaliser(
        None,
        "plateforme.acces_gerant_reinitialise",
        gerant,
        apres={"gerant": utilisateur.nom_complet, **_par(admin)},
        boutique=boutique,
    )
    return gerant, provisoire


CHAMPS_ABONNEMENT = ("statut", "formule", "fin", "note")


@transaction.atomic
def modifier_abonnement(boutique, admin, donnees: dict) -> Abonnement:
    abonnement = abonnement_de(boutique)
    avant = {c: _texte(getattr(abonnement, c)) for c in CHAMPS_ABONNEMENT}
    avant["fin_essai"] = _texte(boutique.fin_essai)
    for champ in CHAMPS_ABONNEMENT:
        if champ in donnees:
            setattr(abonnement, champ, donnees[champ])
    abonnement.modifie_par = admin
    abonnement.save()
    if "fin_essai" in donnees:
        boutique.fin_essai = donnees["fin_essai"]
    if boutique.statut != Boutique.Statut.SUSPENDUE:
        boutique.statut = (
            Boutique.Statut.ACTIVE
            if abonnement.statut == Abonnement.Statut.PAYANT
            else Boutique.Statut.ESSAI
        )
    boutique.save(update_fields=["fin_essai", "statut"])
    apres = {c: _texte(getattr(abonnement, c)) for c in CHAMPS_ABONNEMENT}
    apres["fin_essai"] = _texte(boutique.fin_essai)
    journaliser(
        None,
        "plateforme.abonnement_modifie",
        boutique,
        avant={k: v for k, v in avant.items() if apres[k] != v},
        apres={**{k: v for k, v in apres.items() if avant[k] != v}, **_par(admin)},
        boutique=boutique,
    )
    return abonnement


def _texte(valeur):
    return None if valeur is None else str(valeur)


JOURS_AVANT_RELANCE = 3


def jours_sans_vente(boutique, derniere_vente, maintenant=None) -> int:
    """Jours depuis la dernière vente, ou depuis la création si aucune vente."""
    maintenant = maintenant or timezone.now()
    reference = derniere_vente or boutique.cree_le
    return max(0, (maintenant - reference).days)


def a_relancer(boutiques, maintenant=None):
    """Boutiques à appeler : ouvertes depuis 3 jours au moins et sans vente depuis 3 jours
    (mesure du backlog contre l'abandon après l'installation). `boutiques` doit porter
    l'annotation `derniere_vente`."""
    maintenant = maintenant or timezone.now()
    seuil = maintenant - timedelta(days=JOURS_AVANT_RELANCE)
    candidates = boutiques.exclude(statut=Boutique.Statut.SUSPENDUE).filter(cree_le__lte=seuil)
    return sorted(
        (b for b in candidates if b.derniere_vente is None or b.derniere_vente <= seuil),
        key=lambda b: -jours_sans_vente(b, b.derniere_vente, maintenant),
    )


def essais_bientot_finis(aujourd_hui=None):
    """Boutiques en essai dont l'essai finit dans 7 jours ou moins (déjà fini compris)."""
    aujourd_hui = aujourd_hui or timezone.localdate()
    return Boutique.objects.filter(
        statut=Boutique.Statut.ESSAI,
        fin_essai__isnull=False,
        fin_essai__lte=aujourd_hui + DELAI_RAPPEL,
    ).order_by("fin_essai")


def envoyer_rappels_fin_essai(aujourd_hui=None) -> list[Boutique]:
    """SP-92 — Rappel J-7 au gérant, une seule fois par date de fin d'essai."""
    aujourd_hui = aujourd_hui or timezone.localdate()
    envoyes = []
    for boutique in essais_bientot_finis(aujourd_hui).filter(fin_essai__gte=aujourd_hui):
        abonnement = abonnement_de(boutique)
        if abonnement.rappel_essai_pour == boutique.fin_essai:
            continue
        jours = (boutique.fin_essai - aujourd_hui).days
        texte = (
            f"SuguPredict : l'essai de {boutique.nom} se termine dans {jours} jour(s), "
            f"le {boutique.fin_essai:%d/%m/%Y}. Contactez le support pour continuer."
        )
        gerants = Membre.objects.select_related("utilisateur").filter(
            boutique=boutique, role=Role.GERANT, actif=True
        )
        for gerant in gerants:
            sms.envoyer_message(gerant.utilisateur.telephone, texte)
        abonnement.rappel_essai_pour = boutique.fin_essai
        abonnement.save(update_fields=["rappel_essai_pour", "modifie_le"])
        envoyes.append(boutique)
    return envoyes
