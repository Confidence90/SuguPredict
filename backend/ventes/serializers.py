from rest_framework import serializers

from .models import LigneVente, Reglement, Vente


class LigneVenteLectureSerializer(serializers.ModelSerializer):
    class Meta:
        model = LigneVente
        fields = ["id", "produit", "libelle", "quantite", "prix_unitaire", "total_ligne"]


class ReglementLectureSerializer(serializers.ModelSerializer):
    class Meta:
        model = Reglement
        fields = ["id", "mode", "montant", "reference"]


class VenteLectureSerializer(serializers.ModelSerializer):
    caissier = serializers.CharField(source="cree_par.utilisateur.nom_complet", read_only=True)
    client_nom = serializers.CharField(source="client.nom", read_only=True, default=None)
    lignes = LigneVenteLectureSerializer(many=True, read_only=True)
    reglements = ReglementLectureSerializer(many=True, read_only=True)

    class Meta:
        model = Vente
        fields = [
            "id",
            "numero",
            "occurred_at",
            "cree_par",
            "caissier",
            "client",
            "client_nom",
            "total_brut",
            "remise",
            "total_net",
            "montant_credit",
            "statut",
            "motif_annulation",
            "annulee_le",
            "lignes",
            "reglements",
        ]
        read_only_fields = fields


class MotifSerializer(serializers.Serializer):
    motif = serializers.CharField(max_length=255)
