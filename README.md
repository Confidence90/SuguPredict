# SuguPredict

Gestion des ventes, des stocks et des dettes clients pour les petits commerces au Mali, utilisable hors
connexion, avec prévision de réapprovisionnement à venir.

- Application mobile Android (Flutter), hors ligne d'abord — à venir
- Console web (React) pour les rapports et l'administration — à venir
- API Django REST, PostgreSQL — `backend/`

## Démarrer l'API en local

Avec Docker :

```bash
docker compose up --build
# Documentation interactive : http://localhost:8000/api/v1/docs/
```

Sans Docker (Python 3.13 et PostgreSQL 16) :

```bash
cd backend
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements-dev.txt
cp .env.example .env            # adapter DATABASE_URL si besoin
python manage.py migrate
python manage.py runserver
```

Tests et qualité :

```bash
cd backend
pytest
ruff check . && ruff format --check .
```

## Documentation

- [Dossier de conception du MVP](docs/conception/README.md)
- [Décisions d'architecture](docs/adr/)
- [Exploitation : déploiement, sauvegardes, journaux](docs/exploitation.md)

## Avancement

| Sprint | Contenu | État |
| --- | --- | --- |
| 0 | Conception | Dossier rédigé, à valider |
| 1 | Socle technique (SP-01 à SP-05), comptes et rôles (SP-10 à SP-13) | Backend livré ; écrans mobile et web à faire |
