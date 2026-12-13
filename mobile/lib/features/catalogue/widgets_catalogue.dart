import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../data/local/base_locale.dart';

/// Ligne produit commune au catalogue et à la caisse : nom, prix, stock.
class TuileProduit extends StatelessWidget {
  const TuileProduit({
    super.key,
    required this.produit,
    this.unite,
    this.onTap,
    this.trailing,
  });

  final Produit produit;
  final Unite? unite;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final alerte = produit.stock <= produit.seuilMinimum || produit.stock < 0;
    final libelleUnite = unite?.libelle.toLowerCase() ?? '';
    return ListTile(
      key: ValueKey('produit-${produit.id}'),
      onTap: onTap,
      title: Text(produit.nom, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        produit.stock < 0
            ? 'Stock négatif : ${formaterQuantite(produit.stock)} $libelleUnite — à vérifier'
            : 'Stock : ${formaterQuantite(produit.stock)} $libelleUnite',
        style: alerte ? TextStyle(color: theme.colorScheme.error) : null,
      ),
      trailing:
          trailing ??
          Text(
            formaterFcfa(produit.prixVente),
            style: theme.textTheme.titleMedium,
          ),
    );
  }
}

/// Champ de recherche avec effacement.
class ChampRecherche extends StatelessWidget {
  const ChampRecherche({
    super.key,
    required this.controleur,
    required this.onChanged,
    this.autofocus = false,
    this.indication = 'Nom ou code-barres',
  });

  final TextEditingController controleur;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  final String indication;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: TextField(
        key: const ValueKey('recherche'),
        controller: controleur,
        autofocus: autofocus,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: indication,
          border: const OutlineInputBorder(),
          suffixIcon: controleur.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Effacer',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    controleur.clear();
                    onChanged('');
                  },
                ),
        ),
      ),
    );
  }
}
