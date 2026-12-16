"""Le cache Redis de docker-compose (CACHE_URL=rediscache://…) doit pouvoir se charger.

Les autres tests tournent avec le cache en mémoire : sans ce test, l'absence du paquet
`redis` ne se voyait qu'au premier appel limité (connexion) avec Docker.
"""

from django.core.cache.backends.redis import RedisCache


def test_client_redis_disponible():
    cache = RedisCache("redis://localhost:6379/0", {})
    # Crée le client (import du paquet redis) sans se connecter au serveur.
    assert cache._cache is not None
