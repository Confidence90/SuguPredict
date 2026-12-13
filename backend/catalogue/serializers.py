from decimal import Decimal

from rest_framework import serializers

from .models import Categorie, Produit, Unite


class ChampDeLaBoutique(serializers.PrimaryKeyRelatedField):
    """Clé étrangère limitée aux objets de la boutique du jeton : une autre boutique = inconnu."""

    def get_queryset(self):
        boutique = self.context["request"].user.membre.boutique
        return self.queryset.filter(boutique=boutique)


class ReferentielSerializer(serializers.ModelSerializer):
    """Champs communs : l'`id` peut être fourni par le téléphone à la création (ADR-002)."""

    id = serializers.UUIDField(required=False)
    version = serializers.IntegerField(read_only=True)

    def validate_id(self, valeur):
        if self.instance is not None and valeur != self.instance.pk:
            raise serializers.ValidationError("L'identifiant ne se modifie pas.")
        if self.instance is None and self.Meta.model.objects.filter(pk=valeur).exists():
            raise serializers.ValidationError("Cet identifiant est déjà utilisé.")
        return valeur

    def boutique(self):
        return self.context["request"].user.membre.boutique


class CategorieSerializer(ReferentielSerializer):
    class Meta:
        model = Categorie
        fields = ["id", "nom", "ordre", "archive", "version"]

    def validate_nom(self, valeur):
        valeur = " ".join(valeur.split())
        doublons = Categorie.objects.filter(boutique=self.boutique(), nom__iexact=valeur)
        if self.instance is not None:
            doublons = doublons.exclude(pk=self.instance.pk)
        if doublons.exists():
            raise serializers.ValidationError("Une catégorie porte déjà ce nom.")
        return valeur


class UniteSerializer(ReferentielSerializer):
    class Meta:
        model = Unite
        fields = ["id", "code", "libelle", "decimale", "archive", "version"]

    def validate_code(self, valeur):
        doublons = Unite.objects.filter(boutique=self.boutique(), code=valeur)
        if self.instance is not None:
            doublons = doublons.exclude(pk=self.instance.pk)
        if doublons.exists():
            raise serializers.ValidationError("Une unité porte déjà ce code.")
        return valeur


class ProduitSerializer(ReferentielSerializer):
    categorie = ChampDeLaBoutique(queryset=Categorie.objects.all(), allow_null=True, required=False)
    unite = ChampDeLaBoutique(queryset=Unite.objects.all())
    prix_vente = serializers.IntegerField(min_value=0, max_value=100_000_000)
    prix_achat_moyen = serializers.IntegerField(min_value=0, max_value=100_000_000, required=False)
    seuil_minimum = serializers.DecimalField(
        max_digits=12, decimal_places=3, min_value=Decimal("0"), required=False
    )
    quantite_stock = serializers.DecimalField(
        source="stock.quantite", max_digits=12, decimal_places=3, read_only=True, default=Decimal(0)
    )
    stock_initial = serializers.DecimalField(
        max_digits=12,
        decimal_places=3,
        min_value=Decimal("0"),
        required=False,
        write_only=True,
        help_text="Création seulement : quantité déjà en rayon.",
    )
    version_base = serializers.IntegerField(
        required=False,
        write_only=True,
        help_text="Version connue du téléphone ; un écart est noté comme conflit dans l'audit.",
    )

    class Meta:
        model = Produit
        fields = [
            "id",
            "nom",
            "categorie",
            "unite",
            "code_barres",
            "prix_vente",
            "prix_achat_moyen",
            "seuil_minimum",
            "quantite_stock",
            "archive",
            "version",
            "stock_initial",
            "version_base",
        ]

    def validate_nom(self, valeur):
        valeur = " ".join(valeur.split())
        if not valeur:
            raise serializers.ValidationError("Le nom est obligatoire.")
        return valeur

    def validate_code_barres(self, valeur):
        valeur = valeur.strip()
        if not valeur:
            return ""
        doublons = Produit.objects.filter(boutique=self.boutique(), code_barres=valeur)
        if self.instance is not None:
            doublons = doublons.exclude(pk=self.instance.pk)
        if doublons.exists():
            raise serializers.ValidationError("Un autre produit a déjà ce code-barres.")
        return valeur

    def validate(self, attrs):
        if self.instance is not None and "stock_initial" in attrs:
            raise serializers.ValidationError(
                {"stock_initial": "Seulement à la création ; ensuite, faites un ajustement."}
            )
        unite = attrs.get("unite") or getattr(self.instance, "unite", None)
        initial = attrs.get("stock_initial")
        if unite is not None and initial is not None and not unite.decimale:
            if initial != initial.to_integral_value():
                raise serializers.ValidationError(
                    {"stock_initial": f"L'unité « {unite.libelle} » ne se fractionne pas."}
                )
        return attrs
