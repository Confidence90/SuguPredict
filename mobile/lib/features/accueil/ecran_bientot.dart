import 'package:material_ui/material_ui.dart';

import 'modules.dart';

/// Module prévu dans un prochain sprint du backlog.
class EcranBientot extends StatelessWidget {
  const EcranBientot({super.key, required this.module});

  final String module;

  @override
  Widget build(BuildContext context) {
    final m = moduleParCle(module);
    return Scaffold(
      appBar: AppBar(title: Text(m?.titre ?? 'Bientôt')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            m?.sprint != null
                ? 'Ce module arrive au sprint ${m!.sprint}.'
                : 'Ce module arrive bientôt.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
    );
  }
}
