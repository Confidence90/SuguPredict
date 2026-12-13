# ADR-003 — Le stock est un journal de mouvements

Date : 13/12/2026 · Statut : proposé

## Contexte
Plusieurs téléphones d'une même boutique vendent et reçoivent de la marchandise hors ligne. Si chacun
envoyait « la quantité est maintenant 12 », le dernier arrivé écraserait les autres.

## Décision
Le stock n'est jamais écrit directement. Chaque événement crée un `MouvementStock` signé (vente −2,
réception +24, ajustement −1, écart d'inventaire +3). La quantité est la somme des mouvements. Une table
`StockProduit` sert de cache, mise à jour dans la même transaction, et peut être recalculée.

## Conséquences
- Aucun conflit de stock entre appareils : les mouvements s'additionnent.
- Historique complet par produit sans effort supplémentaire (SP-43).
- Un stock peut devenir négatif après synchronisation ; c'est accepté et signalé (voir 04-synchronisation).
- L'inventaire crée des mouvements d'écart au lieu d'écraser la quantité.
