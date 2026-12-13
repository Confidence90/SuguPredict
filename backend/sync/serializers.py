from rest_framework import serializers

MAX_OPERATIONS = 50


class OperationSerializer(serializers.Serializer):
    op_id = serializers.UUIDField()
    type = serializers.CharField(max_length=40)
    occurred_at = serializers.DateTimeField()
    membre_id = serializers.UUIDField()
    payload = serializers.DictField()


class PushSerializer(serializers.Serializer):
    appareil_id = serializers.UUIDField()
    operations = OperationSerializer(many=True, allow_empty=False, max_length=MAX_OPERATIONS)


class ResultatOperationSerializer(serializers.Serializer):
    op_id = serializers.UUIDField()
    statut = serializers.ChoiceField(choices=["appliquee", "doublon", "rejetee"])
    statut_initial = serializers.CharField(required=False)
    motif = serializers.CharField(required=False)
    detail = serializers.JSONField(required=False)
    resultat = serializers.JSONField(required=False)


class PushReponseSerializer(serializers.Serializer):
    resultats = ResultatOperationSerializer(many=True)
    seq_serveur = serializers.IntegerField()
    heure_serveur = serializers.DateTimeField()


class PullParametresSerializer(serializers.Serializer):
    depuis = serializers.IntegerField(min_value=0, default=0)
    limite = serializers.IntegerField(min_value=1, max_value=500, default=500)


class ChangementSerializer(serializers.Serializer):
    seq = serializers.IntegerField()
    entite = serializers.CharField()
    id = serializers.UUIDField()
    operation = serializers.CharField()
    version = serializers.IntegerField()
    donnees = serializers.DictField()


class PullReponseSerializer(serializers.Serializer):
    changements = ChangementSerializer(many=True)
    seq_max = serializers.IntegerField()
    encore = serializers.BooleanField()
    heure_serveur = serializers.DateTimeField()
