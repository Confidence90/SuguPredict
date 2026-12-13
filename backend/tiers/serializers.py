from rest_framework import serializers

from catalogue.serializers import ReferentielSerializer
from comptes.serializers import ChampTelephone

from .models import Client, Fournisseur


class ClientSerializer(ReferentielSerializer):
    telephone = ChampTelephone(required=False, allow_blank=True)
    plafond_credit = serializers.IntegerField(
        min_value=0, max_value=100_000_000, required=False, allow_null=True
    )
    version_base = serializers.IntegerField(required=False, write_only=True)

    class Meta:
        model = Client
        fields = [
            "id",
            "nom",
            "telephone",
            "plafond_credit",
            "solde_du",
            "dette_depuis",
            "archive",
            "version",
            "version_base",
        ]
        read_only_fields = ["solde_du", "dette_depuis"]


class FournisseurSerializer(ReferentielSerializer):
    telephone = ChampTelephone(required=False, allow_blank=True)
    delai_livraison_jours = serializers.IntegerField(
        min_value=0, max_value=365, required=False, allow_null=True
    )
    version_base = serializers.IntegerField(required=False, write_only=True)

    class Meta:
        model = Fournisseur
        fields = [
            "id",
            "nom",
            "telephone",
            "delai_livraison_jours",
            "archive",
            "version",
            "version_base",
        ]
