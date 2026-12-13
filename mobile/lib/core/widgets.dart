import 'package:material_ui/material_ui.dart';

import 'erreurs.dart';

/// Affiche le message d'une erreur sous forme de bandeau en bas de l'écran.
void afficherErreur(BuildContext context, Object erreur) {
  final message = switch (erreur) {
    ErreurApi(:final message, :final champs) when champs.isNotEmpty =>
      '$message ${_premierDetail(champs.values.first)}',
    ErreurApi(:final message) => message,
    _ => 'Une erreur inattendue est survenue.',
  };
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String _premierDetail(Object? valeur) => switch (valeur) {
  List(isNotEmpty: true) => _premierDetail(valeur.first),
  Map(isNotEmpty: true) => _premierDetail(valeur.values.first),
  String() => valeur,
  _ => '',
};

void afficherErreurTexte(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Gros bouton principal qui affiche un indicateur pendant l'opération.
class BoutonPrincipal extends StatelessWidget {
  const BoutonPrincipal({
    super.key,
    required this.libelle,
    this.enCours = false,
    required this.onPressed,
  });

  final String libelle;
  final bool enCours;

  /// Null : bouton grisé.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: enCours ? null : onPressed,
      child: enCours
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : Text(libelle),
    );
  }
}

/// Mise en page des formulaires : marges, défilement, largeur limitée sur tablette.
class PageFormulaire extends StatelessWidget {
  const PageFormulaire({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final enfant in children) ...[
                  enfant,
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? validerObligatoire(
  String? valeur, [
  String message = 'Champ obligatoire.',
]) => (valeur == null || valeur.trim().isEmpty) ? message : null;

String? validerMotDePasse(String? valeur) {
  if (valeur == null || valeur.length < 8) return 'Au moins 8 caractères.';
  if (RegExp(r'^\d+$').hasMatch(valeur)) return 'Pas uniquement des chiffres.';
  return null;
}
