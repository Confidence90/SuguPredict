# Console web SuguPredict

Console du gérant et du comptable (écrans W01 à W06) et espace des administrateurs de la plateforme (A01 à A03). React 19, Vite, TypeScript, sans autre dépendance d'exécution.

| Rubrique | Permission | Story |
|---|---|---|
| Tableau de bord | `rapports.consulter` | SP-70 |
| Ventes par période, top 10 | `rapports.consulter` | SP-71 |
| Marges | `rapports.consulter` | SP-72 |
| Exports CSV / PDF | `exports.generer` | SP-73 |
| Journal d'audit | `audit.consulter` | SP-81 |
| Employés | `membres.gerer` | SP-12 |
| Plateforme : boutiques, comptes à activer, indicateurs | admin plateforme avec double authentification | SP-90 à SP-92, SP-100 |

Le menu ne montre que les rubriques permises ; le serveur refuse de toute façon les autres.

## Démarrer

```bash
npm ci
npm run dev        # http://localhost:5173, l'API locale (127.0.0.1:8000) passe par le proxy /api
npm test           # vitest
npm run build      # tsc -b puis vite build → dist/
```

## Déploiement

L'API n'autorise pas les appels d'une autre origine (pas de CORS) : servez `dist/` **sur le même domaine** que l'API, avec `/api/` renvoyé vers Django (Nginx ou Caddy). Pour une autre adresse d'API, construisez avec `VITE_API_URL=https://…/api/v1`, mais il faudra alors autoriser cette origine côté serveur.

Les jetons sont gardés dans `sessionStorage` : fermer l'onglet déconnecte.
