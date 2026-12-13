from django.db import connection
from drf_spectacular.utils import extend_schema, inline_serializer
from rest_framework import serializers
from rest_framework.decorators import api_view, authentication_classes, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response


@extend_schema(
    responses=inline_serializer("Sante", {"statut": serializers.CharField()}),
    summary="État du service (sonde de supervision)",
)
@api_view(["GET"])
@authentication_classes([])
@permission_classes([AllowAny])
def sante(request):
    with connection.cursor() as curseur:
        curseur.execute("SELECT 1")
    return Response({"statut": "ok"})
