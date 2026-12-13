import 'package:material_ui/material_ui.dart';

Future<bool> confirmer(
  BuildContext context, {
  required String titre,
  required String message,
  required String action,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(titre),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Demande un texte court ; renvoie null si la personne annule.
Future<String?> demanderTexte(
  BuildContext context, {
  required String titre,
  required String libelle,
  String initial = '',
  TextInputType clavier = TextInputType.text,
  String? Function(String)? valider,
}) {
  final controleur = TextEditingController(text: initial);
  String? erreur;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        void valider0() {
          final v = controleur.text;
          final e = valider?.call(v);
          if (e != null) {
            setState(() => erreur = e);
            return;
          }
          Navigator.pop(context, v);
        }

        return AlertDialog(
          title: Text(titre),
          content: TextField(
            key: const ValueKey('dialogue-texte'),
            controller: controleur,
            autofocus: true,
            keyboardType: clavier,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: libelle, errorText: erreur),
            onSubmitted: (_) => valider0(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('dialogue-valider'),
              onPressed: valider0,
              child: const Text('Valider'),
            ),
          ],
        );
      },
    ),
  );
  // Pas de dispose() à la fermeture : la boîte de dialogue s'anime encore et lit le
  // contrôleur ; il est libéré avec elle par le ramasse-miettes.
}
