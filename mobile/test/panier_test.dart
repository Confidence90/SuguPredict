import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/state/panier.dart';

Produit produit(String id, int prix) => Produit(
  id: id,
  nom: id,
  nomRecherche: id,
  uniteId: 'u',
  codeBarres: '',
  prixVente: prix,
  prixAchatMoyen: 0,
  seuilMinimum: 0,
  stock: 0,
  archive: false,
);

void main() {
  test('SP-30 : ajout, cumul, quantité, retrait, total', () {
    final c = ProviderContainer.test();
    final n = c.read(panierProvider.notifier);
    n.ajouter(produit('lait', 600), decimale: false);
    n.ajouter(produit('lait', 600), decimale: false);
    n.ajouter(produit('riz', 475), decimale: true, quantite: 1500);
    var p = c.read(panierProvider);
    expect(p.nombreArticles, 2);
    expect(p.lignes.first.quantite, 2000);
    expect(p.total, 1200 + 713);

    n.changerQuantite('lait', 5000);
    expect(c.read(panierProvider).total, 3000 + 713);
    n.changerQuantite('lait', 0);
    p = c.read(panierProvider);
    expect(p.lignes.map((l) => l.produitId), ['riz']);
    n.retirer('riz');
    expect(c.read(panierProvider).estVide, isTrue);
  });
}
