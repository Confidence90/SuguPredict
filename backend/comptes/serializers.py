from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers

from .models import Utilisateur
from .telephone import normaliser_telephone


class ChampTelephone(serializers.CharField):
    """Champ téléphone normalisé en E.164 (+223XXXXXXXX)."""

    def __init__(self, **kwargs):
        kwargs.setdefault("max_length", 25)
        super().__init__(**kwargs)

    def to_internal_value(self, data):
        valeur = super().to_internal_value(data)
        try:
            return normaliser_telephone(valeur)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(exc.messages[0], code="telephone_invalide") from exc


def valider_mot_de_passe(valeur, utilisateur=None):
    try:
        validate_password(valeur, utilisateur)
    except DjangoValidationError as exc:
        raise serializers.ValidationError(list(exc.messages)) from exc
    return valeur


class UtilisateurSerializer(serializers.ModelSerializer):
    class Meta:
        model = Utilisateur
        fields = [
            "id",
            "telephone",
            "nom_complet",
            "est_verifie",
            "doit_changer_mot_de_passe",
            "est_admin_plateforme",
        ]
        read_only_fields = fields


class InscriptionSerializer(serializers.Serializer):
    telephone = ChampTelephone()
    nom_complet = serializers.CharField(max_length=120)
    mot_de_passe = serializers.CharField(write_only=True, style={"input_type": "password"})

    def validate_mot_de_passe(self, valeur):
        return valider_mot_de_passe(valeur)


class InscriptionReponseSerializer(serializers.Serializer):
    statut = serializers.ChoiceField(choices=["code_envoye", "en_attente_activation"])
    message = serializers.CharField()
    utilisateur = UtilisateurSerializer()


class VerificationSerializer(serializers.Serializer):
    telephone = ChampTelephone()
    code = serializers.RegexField(r"^\d{6}$", error_messages={"invalid": "Code à 6 chiffres."})


class ConnexionSerializer(serializers.Serializer):
    telephone = ChampTelephone()
    mot_de_passe = serializers.CharField(write_only=True, style={"input_type": "password"})
    code_mfa = serializers.CharField(
        required=False, allow_blank=True, max_length=8, help_text="Admins plateforme (SP-83)."
    )


class ConfigurationMfaReponseSerializer(serializers.Serializer):
    secret = serializers.CharField()
    uri = serializers.CharField(
        help_text="À scanner en QR code dans l'application d'authentification."
    )


class JetonsSerializer(serializers.Serializer):
    acces = serializers.CharField()
    rafraichissement = serializers.CharField()


class AdhesionSerializer(serializers.Serializer):
    boutique_id = serializers.UUIDField(source="boutique.id")
    boutique_nom = serializers.CharField(source="boutique.nom")
    membre_id = serializers.UUIDField(source="id")
    role = serializers.CharField()


class ConnexionReponseSerializer(serializers.Serializer):
    jetons = JetonsSerializer()
    utilisateur = UtilisateurSerializer()
    boutiques = AdhesionSerializer(many=True)


class ChoixBoutiqueSerializer(serializers.Serializer):
    boutique_id = serializers.UUIDField()


class RafraichissementSerializer(serializers.Serializer):
    rafraichissement = serializers.CharField()


class AccesSerializer(serializers.Serializer):
    acces = serializers.CharField()


class ChangementMotDePasseSerializer(serializers.Serializer):
    ancien_mot_de_passe = serializers.CharField(write_only=True)
    nouveau_mot_de_passe = serializers.CharField(write_only=True)

    def validate_nouveau_mot_de_passe(self, valeur):
        return valider_mot_de_passe(valeur, self.context["request"].user)
