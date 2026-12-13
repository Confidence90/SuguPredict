# SuguPredict

Gestion des ventes, des stocks et des dettes clients pour les petits commerces au Mali, utilisable hors
connexion, avec prévision de réapprovisionnement à venir.

- Application mobile Android (Flutter), hors ligne d'abord — `mobile/`
- Console web (React) pour les rapports et l'administration — `admin-web/`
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

Application mobile : voir [mobile/README.md](mobile/README.md). Console web : voir
[admin-web/README.md](admin-web/README.md).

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
- [Guide de l'utilisateur](docs/guides/guide-utilisateur.md) et
  [guide de l'administrateur](docs/guides/guide-administrateur.md)

## Avancement

| Sprint | Contenu | État |
| --- | --- | --- |
| 0 | Conception | Dossier rédigé et validé |
| 0 | Décisions | Infinix Note 11 de référence, activation manuelle, pas de réutilisation d'E-Sugu, synchronisation validée |
| 1 | Socle technique (SP-01 à SP-05), comptes et rôles (SP-10 à SP-13) | Backend et application mobile livrés |
| 2 | Catalogue et première vente (SP-14, SP-15, SP-20 à SP-24, SP-30, SP-32, SP-60, SP-80, SP-82) | Backend et application mobile livrés |
| 3 | Caisse complète et ventes hors ligne (SP-31, SP-33 à SP-35, SP-40, SP-46, SP-61, SP-62) | Backend et application mobile livrés |
| 4 | Stock, inventaire, dettes, dépenses, synchronisation (SP-41 à SP-45, SP-50 à SP-52, SP-63, SP-64, SP-83) | Backend et application mobile livrés |
| 5 | Clôture de caisse, rapports et exports, journal d'audit, administration plateforme, mesure d'usage, prise en main (SP-53, SP-54, SP-65, SP-70 à SP-73, SP-81, SP-90 à SP-92, SP-100 à SP-103) | Backend, application mobile et console web livrés ; guides à relire avec deux commerçants pilotes |
| 6 | Import CSV du catalogue (SP-23), scan du code-barres à la caméra (SP-25), boutiques à relancer après 3 jours sans vente, première prévision « À commander », impression Bluetooth du reçu sur Zjiang ZJ-5802LD (SP-36) | Backend, application mobile et console web livrés ; impression à essayer sur l'imprimante réelle |
