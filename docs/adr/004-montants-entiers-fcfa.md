# ADR-004 — Montants en entiers FCFA, quantités en décimal

Date : 13/12/2026 · Statut : proposé

## Contexte
Le franc CFA (XOF) n'a pas de centimes en usage. Les nombres à virgule flottante produisent des erreurs
d'arrondi sur les totaux. Certains produits se vendent au kg ou au litre.

## Décision
- Montants : entiers (`BIGINT` en base, `int` en Dart et en JSON). Les calculs intermédiaires (prix d'achat
  moyen) sont arrondis au franc le plus proche, une seule fois, au moment de l'écriture.
- Quantités : `NUMERIC(12,3)` en base, chaîne décimale en JSON (`"0.500"`), type décimal côté Dart.

## Conséquences
- Totaux exacts et rapprochements de caisse sans écart d'arrondi.
- Si une autre devise est ajoutée plus tard, il faudra introduire une unité mineure par devise.
