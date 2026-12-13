import 'package:material_ui/material_ui.dart';

/// Thème pensé pour un Android d'entrée de gamme en pleine lumière : contrastes forts,
/// boutons d'au moins 48 dp, gros chiffres (docs/conception/06-ecrans-et-parcours.md).
ThemeData themeSugupredict() {
  const vert = Color(0xFF1B7F4B);
  final schema = ColorScheme.fromSeed(seedColor: vert);
  return ThemeData(
    colorScheme: schema,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
  );
}
