from rest_framework import serializers

from comptes.models import Utilisateur
from comptes.serializers import ChampTelephone, valider_mot_de_passe

from .models import Boutique, Membre, Role


class BoutiqueSerializer(serializers.ModelSerializer):
    plafond_remise_pct = serializers.IntegerField(min_value=0, max_value=100, required=False)

    class Meta:
        model = Boutique
        fields = [
            "id",
            "nom",
            "adresse",
            "telephone",
            "devise",
            "fuseau",
            "plafond_remise_pct",
            "statut",
            "fin_essai",
        ]
        read_only_fields = ["id", "devise", "fuseau", "statut", "fin_essai"]


class MembreResumeSerializer(serializers.ModelSerializer):
    class Meta:
        model = Membre
        fields = ["id", "role", "prefixe_recu", "actif"]
        read_only_fields = fields


class MembreSerializer(serializers.ModelSerializer):
    telephone = serializers.CharField(source="utilisateur.telephone", read_only=True)
    nom_complet = serializers.CharField(source="utilisateur.nom_complet", read_only=True)

    class Meta:
        model = Membre
        fields = [
            "id",
            "telephone",
            "nom_complet",
            "role",
            "actif",
            "prefixe_recu",
            "cree_le",
            "desactive_le",
        ]
        read_only_fields = [
            "id",
            "telephone",
            "nom_complet",
            "prefixe_recu",
            "cree_le",
            "desactive_le",
        ]


class CreationMembreSerializer(serializers.Serializer):
    """SP-12 — Le gérant ajoute un employé. Un compte par personne, jamais partagé."""

    telephone = ChampTelephone()
    nom_complet = serializers.CharField(max_length=120)
    role = serializers.ChoiceField(choices=Role.choices)
    mot_de_passe_provisoire = serializers.CharField(
        write_only=True,
        required=False,
        help_text="Obligatoire si la personne n'a pas encore de compte SuguPredict.",
    )

    def validate(self, attrs):
        existant = Utilisateur.objects.filter(telephone=attrs["telephone"]).first()
        if existant is None:
            mdp = attrs.get("mot_de_passe_provisoire")
            if not mdp:
                raise serializers.ValidationError(
                    {"mot_de_passe_provisoire": "Obligatoire pour une nouvelle personne."}
                )
            valider_mot_de_passe(mdp)
        attrs["utilisateur_existant"] = existant
        return attrs


class MiseAJourMembreSerializer(serializers.ModelSerializer):
    class Meta:
        model = Membre
        fields = ["role", "actif"]


class MoiSerializer(serializers.Serializer):
    utilisateur = serializers.DictField()
    boutique = BoutiqueSerializer(allow_null=True)
    membre = MembreResumeSerializer(allow_null=True)
    permissions = serializers.ListField(child=serializers.CharField())
    pin_defini = serializers.BooleanField()
    dernier_numero_recu = serializers.CharField(allow_null=True)


class PinSerializer(serializers.Serializer):
    pin = serializers.RegexField(r"^\d{4}$", error_messages={"invalid": "4 chiffres."})

    def validate_pin(self, valeur):
        chiffres = [int(c) for c in valeur]
        ecarts = {b - a for a, b in zip(chiffres, chiffres[1:], strict=False)}
        if len(set(chiffres)) == 1 or ecarts in ({1}, {-1}):
            raise serializers.ValidationError("Code trop facile à deviner (0000, 1234…).")
        return valeur


class AppareilSerializer(serializers.Serializer):
    id = serializers.UUIDField()
    modele = serializers.CharField(max_length=120, required=False, allow_blank=True)
    version_app = serializers.CharField(max_length=30, required=False, allow_blank=True)
