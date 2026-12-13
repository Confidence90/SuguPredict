import 'package:material_ui/material_ui.dart';

/// Clavier numérique à gros boutons et 4 pastilles, pour saisir un code PIN.
class ClavierPin extends StatefulWidget {
  const ClavierPin({
    super.key,
    required this.onComplet,
    this.message,
    this.erreur = false,
  });

  /// Appelé avec les 4 chiffres saisis ; le clavier se vide aussitôt.
  final ValueChanged<String> onComplet;
  final String? message;
  final bool erreur;

  @override
  State<ClavierPin> createState() => ClavierPinState();
}

class ClavierPinState extends State<ClavierPin> {
  String _saisie = '';

  void effacer() => setState(() => _saisie = '');

  void _taper(String chiffre) {
    if (_saisie.length >= 4) return;
    setState(() => _saisie += chiffre);
    if (_saisie.length == 4) {
      final pin = _saisie;
      Future.microtask(() {
        if (mounted) setState(() => _saisie = '');
        widget.onComplet(pin);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget touche(String c) => SizedBox(
      width: 80,
      height: 64,
      child: TextButton(
        key: ValueKey('touche-$c'),
        onPressed: () => _taper(c),
        child: Text(c, style: theme.textTheme.headlineMedium),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                margin: const EdgeInsets.all(8),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.primary,
                    width: 2,
                  ),
                  color: i < _saisie.length ? theme.colorScheme.primary : null,
                ),
              ),
          ],
        ),
        SizedBox(
          height: 44,
          child: Center(
            child: Text(
              widget.message ?? '',
              key: const ValueKey('message-pin'),
              textAlign: TextAlign.center,
              style: widget.erreur
                  ? TextStyle(color: theme.colorScheme.error)
                  : null,
            ),
          ),
        ),
        for (final rangee in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (final c in rangee) touche(c)],
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 80),
            touche('0'),
            SizedBox(
              width: 80,
              height: 64,
              child: IconButton(
                tooltip: 'Effacer',
                onPressed: _saisie.isEmpty
                    ? null
                    : () => setState(
                        () =>
                            _saisie = _saisie.substring(0, _saisie.length - 1),
                      ),
                icon: const Icon(Icons.backspace_outlined),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
